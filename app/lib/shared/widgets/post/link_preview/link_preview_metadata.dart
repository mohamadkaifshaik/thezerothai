import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute, visibleForTesting;
import 'package:http/http.dart' as http;

import 'link_preview_client.dart'
    if (dart.library.io) 'link_preview_client_io.dart';

typedef LinkPreviewMetadata = ({String title, String description});

final _cache = <Uri, (DateTime, Future<LinkPreviewMetadata?>)>{};
const _requestTimeout = Duration(seconds: 5);
const _maxBytes = 96 * 1024;

Future<LinkPreviewMetadata?> fetchLinkPreview(Uri uri) {
  final key = uri.removeFragment();
  final now = DateTime.now();
  final hit = _cache.remove(key);
  if (hit != null && now.difference(hit.$1) < const Duration(minutes: 10)) {
    _cache[key] = hit;
    return hit.$2;
  }
  if (_cache.length >= 128) _cache.remove(_cache.keys.first);
  final future = _fetch(key);
  _cache[key] = (now, future);
  return future;
}

Future<LinkPreviewMetadata?> _fetch(Uri uri) async {
  if (!_isPublicWebUrl(uri)) return null;
  final client = linkPreviewClient();
  if (client == null) return null;
  try {
    return await _readPreview(client, uri).timeout(_requestTimeout);
  } on Exception {
    return null;
  } finally {
    client.close();
  }
}

bool _isPublicWebUrl(Uri uri) {
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
  return (uri.scheme == 'https' || uri.scheme == 'http') &&
      (!uri.hasPort || uri.port == (uri.scheme == 'https' ? 443 : 80)) &&
      !uri.authority.contains('@') &&
      RegExp(r'^[a-z0-9.-]+\.[a-z][a-z0-9-]*$').hasMatch(host) &&
      !host.endsWith('.localhost') &&
      !host.endsWith('.local') &&
      !host.endsWith('.internal') &&
      !host.endsWith('.home.arpa');
}

Future<LinkPreviewMetadata?> _readPreview(http.Client client, Uri uri) async {
  for (var redirect = 0; redirect <= 3; redirect++) {
    final response = await client.send(
      http.Request('GET', uri)
        ..followRedirects = false
        ..headers['Accept'] = 'text/html, application/xhtml+xml',
    );
    if (response.statusCode >= 300 && response.statusCode < 400) {
      final location = response.headers['location'];
      await response.stream.listen((_) {}).cancel();
      if (location == null) return null;
      final next = uri.resolve(location);
      if (!_isPublicWebUrl(next) ||
          (uri.scheme == 'https' && next.scheme != 'https')) {
        return null;
      }
      uri = next;
      continue;
    }
    final contentType = response.headers['content-type'] ?? '';
    if (response.statusCode != 200 ||
        !(contentType.startsWith('text/html') ||
            contentType.startsWith('application/xhtml+xml'))) {
      await response.stream.listen((_) {}).cancel();
      return null;
    }

    final bytes = <int>[];
    await for (final chunk in response.stream) {
      bytes.addAll(chunk.take(_maxBytes - bytes.length));
      if (bytes.length >= _maxBytes) break;
    }
    final charset = RegExp(
      r'charset\s*=\s*([^;\s]+)',
      caseSensitive: false,
    ).firstMatch(contentType)?.group(1)?.replaceAll('"', '');
    final encoding = charset == null ? null : Encoding.getByName(charset);
    String markup;
    if (encoding == null || encoding == utf8) {
      markup = utf8.decode(bytes, allowMalformed: true);
    } else {
      try {
        markup = encoding.decode(bytes);
      } on FormatException {
        markup = utf8.decode(bytes, allowMalformed: true);
      }
    }
    return compute(parseHtmlMetadata, markup);
  }
  return null;
}

// The page is whatever the other site sent. A pattern that runs from an opening
// tag to its end reads on to the end of the text from every tag that has none,
// so 96 KB of "<meta" took half a minute. These find single tags; what is
// between them is looked up once.
final _headOpenRe = RegExp(r'<head\b', caseSensitive: false);
final _headCloseRe = RegExp(r'</head\s*>', caseSensitive: false);
final _bodyStartRe = RegExp(r'<body\b', caseSensitive: false);
final _titleOpenRe = RegExp(r'<title\b', caseSensitive: false);
final _titleCloseRe = RegExp(r'</title\s*>', caseSensitive: false);
final _metaOpenRe = RegExp(r'<meta\b', caseSensitive: false);
final _attrRe = RegExp(
  r'''([a-zA-Z_:][-a-zA-Z0-9_:.]{0,31})\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+))''',
);

/// A longer tag is passed over (an inline image, never a title), and a page
/// has far fewer than this many.
const _maxMetaTag = 8 * 1024;
const _maxMetaTags = 256;

/// What is between the first [open] tag and the first [close] after it, or
/// null when either is missing.
String? _between(String text, RegExp open, RegExp close) {
  final tag = open.firstMatch(text);
  final start = tag == null ? -1 : text.indexOf('>', tag.end);
  if (start < 0) return null;
  final rest = text.substring(start + 1);
  final end = close.firstMatch(rest);
  return end == null ? null : rest.substring(0, end.start);
}

String _withoutComments(String text) {
  final out = StringBuffer();
  var at = 0;
  while (true) {
    final open = text.indexOf('<!--', at);
    final end = open < 0 ? -1 : text.indexOf('-->', open + 4);
    if (end < 0) return (out..write(text.substring(at))).toString();
    out.write(text.substring(at, open));
    at = end + 3;
  }
}

/// The inside of each meta tag; a ">" in a quoted value does not end it.
Iterable<String> _metaTags(String text) sync* {
  var end = 0;
  for (final open in _metaOpenRe.allMatches(text).take(_maxMetaTags)) {
    if (open.start < end) continue;
    final limit = math.min(text.length, open.end + _maxMetaTag);
    var quote = 0;
    for (var i = open.end; i < limit; i++) {
      final c = text.codeUnitAt(i);
      if (quote != 0) {
        if (c == quote) quote = 0;
      } else if (c == 0x22 || c == 0x27) {
        quote = c;
      } else if (c == 0x3E) {
        yield text.substring(open.end, i);
        end = i + 1;
        break;
      }
    }
  }
}

final _entityRe = RegExp(r'&(?:#x([0-9a-fA-F]+)|#([0-9]+)|([a-zA-Z]+));');

String _decodeEntities(String input) => input.replaceAllMapped(_entityRe, (m) {
  if (m.group(1) case final hex?) {
    final cp = int.tryParse(hex, radix: 16);
    if (cp != null && cp > 0 && cp <= 0x10FFFF) {
      return String.fromCharCode(cp);
    }
  } else if (m.group(2) case final dec?) {
    final cp = int.tryParse(dec);
    if (cp != null && cp > 0 && cp <= 0x10FFFF) {
      return String.fromCharCode(cp);
    }
  } else {
    return switch (m.group(3)?.toLowerCase()) {
      'amp' => '&',
      'lt' => '<',
      'gt' => '>',
      'quot' => '"',
      'apos' => "'",
      'nbsp' => ' ',
      'mdash' => '\u2014',
      'ndash' => '\u2013',
      'hellip' => '\u2026',
      'lsquo' => '\u2018',
      'rsquo' => '\u2019',
      'ldquo' => '\u201C',
      'rdquo' => '\u201D',
      _ => m.group(0)!,
    };
  }
  return m.group(0)!;
});

String _normalize(String raw, int limit) {
  final value = _decodeEntities(raw).replaceAll(RegExp(r'\s+'), ' ').trim();
  return String.fromCharCodes(value.runes.take(limit));
}

/// Lightweight `<head>` scanner extracting `og:title`, `<title>`,
/// `og:description`, and `meta[name="description"]` without pulling in a full
/// HTML5 DOM parser (`package:html`).
@visibleForTesting
LinkPreviewMetadata? parseHtmlMetadata(String markup) {
  var scope = _between(markup, _headOpenRe, _headCloseRe);
  if (scope == null) {
    final body = _bodyStartRe.firstMatch(markup);
    scope = body == null ? markup : markup.substring(0, body.start);
  }
  scope = _withoutComments(scope);

  String? ogTitle;
  String? ogDescription;
  String? metaDescription;

  for (final attrsRaw in _metaTags(scope)) {
    String? property;
    String? name;
    String? content;
    for (final a in _attrRe.allMatches(attrsRaw)) {
      final k = a.group(1)!.toLowerCase();
      final v = a.group(2) ?? a.group(3) ?? a.group(4) ?? '';
      if (k == 'property') {
        property = v.trim().toLowerCase();
      } else if (k == 'name') {
        name = v.trim().toLowerCase();
      } else if (k == 'content') {
        content = v;
      }
    }
    if (content == null) continue;
    if (property == 'og:title' && ogTitle == null) {
      final n = _normalize(content, 200);
      if (n.isNotEmpty) ogTitle = n;
    } else if (property == 'og:description' && ogDescription == null) {
      final n = _normalize(content, 280);
      if (n.isNotEmpty) ogDescription = n;
    } else if (name == 'description' && metaDescription == null) {
      final n = _normalize(content, 280);
      if (n.isNotEmpty) metaDescription = n;
    }
  }

  String title = ogTitle ?? '';
  if (title.isEmpty) {
    final t = _between(scope, _titleOpenRe, _titleCloseRe);
    if (t != null) title = _normalize(t, 200);
  }
  final description = ogDescription ?? metaDescription ?? '';
  return title.isEmpty && description.isEmpty
      ? null
      : (title: title, description: description);
}
