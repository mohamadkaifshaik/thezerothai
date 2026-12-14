import 'dart:convert';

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

final _headBlockRe = RegExp(
  r'<head\b[^>]*>([\s\S]*?)</head\s*>',
  caseSensitive: false,
);
final _bodyStartRe = RegExp(r'<body\b', caseSensitive: false);
final _commentRe = RegExp(r'<!--[\s\S]*?-->');
final _titleRe = RegExp(
  r'<title\b[^>]*>([\s\S]*?)</title\s*>',
  caseSensitive: false,
);
final _metaTagRe = RegExp(
  r'''<meta\b((?:"[^"]*"|'[^']*'|[^>"'])*)>''',
  caseSensitive: false,
);
final _attrRe = RegExp(
  r'''([a-zA-Z_:][-a-zA-Z0-9_:.]*)\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+))''',
);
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
  String scope;
  final headMatch = _headBlockRe.firstMatch(markup);
  if (headMatch != null) {
    scope = headMatch.group(1)!;
  } else {
    final bodyMatch = _bodyStartRe.firstMatch(markup);
    scope = bodyMatch != null ? markup.substring(0, bodyMatch.start) : markup;
  }
  scope = scope.replaceAll(_commentRe, '');

  String? ogTitle;
  String? ogDescription;
  String? metaDescription;

  for (final tag in _metaTagRe.allMatches(scope)) {
    final attrsRaw = tag.group(1) ?? '';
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
    final t = _titleRe.firstMatch(scope)?.group(1);
    if (t != null) title = _normalize(t, 200);
  }
  final description = ogDescription ?? metaDescription ?? '';
  return title.isEmpty && description.isEmpty
      ? null
      : (title: title, description: description);
}
