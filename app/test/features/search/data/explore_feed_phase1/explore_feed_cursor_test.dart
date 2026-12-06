import 'dart:convert';

import 'package:dzeroth/features/search/data/explore_feed_phase1/explore_feed_cursor.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('encode and decode round-trip tokens, done flags and the offset', () {
    const cursor = ExploreFeedCursor(
      following: SourceCursor(token: 'abc=='),
      recommended: SourceCursor(done: true),
      viralOffset: 7,
    );

    final back = ExploreFeedCursor.decode(cursor.encode());

    expect(back.following.token, 'abc==');
    expect(back.following.done, isFalse);
    expect(back.recommended.token, isNull);
    expect(back.recommended.done, isTrue);
    expect(back.viralOffset, 7);
  });

  test('the start cursor round-trips as the start', () {
    final back = ExploreFeedCursor.decode(const ExploreFeedCursor().encode());

    expect(back.following.token, isNull);
    expect(back.following.done, isFalse);
    expect(back.recommended.token, isNull);
    expect(back.recommended.done, isFalse);
    expect(back.viralOffset, 0);
  });

  group('decode rejects malformed input as an invalid page_token', () {
    final malformed = {
      'empty': '',
      'not base64': 'not-base64!',
      'wrong field types': base64Url.encode(utf8.encode('{"v":"x"}')),
      'not json': base64Url.encode(utf8.encode('nope')),
      'not an object': base64Url.encode(utf8.encode('[1]')),
      'negative offset': base64Url.encode(
        utf8.encode(
          '{"f":{"t":null,"d":false},"r":{"t":null,"d":false},"v":-1}',
        ),
      ),
    };
    for (final entry in malformed.entries) {
      test(entry.key, () {
        expect(
          () => ExploreFeedCursor.decode(entry.value),
          throwsA(
            isA<SearchInvalidQueryException>().having(
              (e) => e.field,
              'field',
              'page_token',
            ),
          ),
        );
      });
    }
  });
}
