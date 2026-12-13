import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:html/parser.dart' as html;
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
    return compute(_parseHtmlMetadata, markup);
  }
  return null;
}

LinkPreviewMetadata? _parseHtmlMetadata(String markup) {
  final head = html.parse(markup).head;
  String read(String selector, int limit) {
    final element = head?.querySelector(selector);
    final value = (element?.attributes['content'] ?? element?.text ?? '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return String.fromCharCodes(value.runes.take(limit));
  }

  final socialTitle = read('meta[property="og:title"]', 200);
  final title = socialTitle.isEmpty ? read('title', 200) : socialTitle;
  final socialDescription = read('meta[property="og:description"]', 280);
  final description = socialDescription.isEmpty
      ? read('meta[name="description"]', 280)
      : socialDescription;
  return title.isEmpty && description.isEmpty
      ? null
      : (title: title, description: description);
}
