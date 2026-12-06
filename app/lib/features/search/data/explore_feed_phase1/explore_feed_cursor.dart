import 'dart:convert';

import '../search_repository.dart' show SearchInvalidQueryException;

/// Where one paged source stands: the token for its next page, and whether it
/// has run dry. The start is no token, not done.
class SourceCursor {
  const SourceCursor({this.token, this.done = false});

  final String? token;
  final bool done;

  Map<String, Object?> _toJson() => {'t': token, 'd': done};

  static SourceCursor _fromJson(Object? json) {
    if (json is! Map) throw const FormatException('source cursor');
    final token = json['t'];
    final done = json['d'];
    if ((token != null && token is! String) || done is! bool) {
      throw const FormatException('source cursor');
    }
    return SourceCursor(token: token as String?, done: done);
  }
}

/// The position of the whole Explore feed: one cursor for each paged source
/// and an offset into the viral list. It travels as the page token of
/// [ExploreFeedPage], so it is opaque to callers.
class ExploreFeedCursor {
  const ExploreFeedCursor({
    this.following = const SourceCursor(),
    this.recommended = const SourceCursor(),
    this.viralOffset = 0,
  });

  final SourceCursor following;
  final SourceCursor recommended;
  final int viralOffset;

  String encode() {
    final json = jsonEncode({
      'f': following._toJson(),
      'r': recommended._toJson(),
      'v': viralOffset,
    });
    return base64Url.encode(utf8.encode(json)).replaceAll('=', '');
  }

  /// Throws [SearchInvalidQueryException] (`field == 'page_token'`) for any
  /// token [encode] could not have produced.
  static ExploreFeedCursor decode(String token) {
    try {
      final json = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(token))),
      );
      if (json is! Map) throw const FormatException('cursor');
      final viralOffset = json['v'];
      if (viralOffset is! int || viralOffset < 0) {
        throw const FormatException('cursor');
      }
      return ExploreFeedCursor(
        following: SourceCursor._fromJson(json['f']),
        recommended: SourceCursor._fromJson(json['r']),
        viralOffset: viralOffset,
      );
    } on FormatException {
      throw const SearchInvalidQueryException(field: 'page_token');
    }
  }
}
