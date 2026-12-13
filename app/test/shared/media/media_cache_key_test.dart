import 'package:dzeroth/shared/media/media_cache_key.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('stableMediaCacheKey', () {
    test('strips signed query params from immutable serving URLs', () {
      const base =
          'https://storage.googleapis.com/dzeroth-prod-media/m/1234567890123456789-0123456789abcdef0123456789abcdef_t.webp';
      const signed1 =
          '$base?X-Goog-Algorithm=GOOG4-RSA-SHA256&X-Goog-Date=20261201T150000Z&X-Goog-Signature=aaa';
      const signed2 =
          '$base?X-Goog-Algorithm=GOOG4-RSA-SHA256&X-Goog-Date=20261201T153000Z&X-Goog-Signature=bbb';

      expect(stableMediaCacheKey(signed1), base);
      expect(stableMediaCacheKey(signed2), base);
      expect(stableMediaCacheKey(base), base);
    });

    test('supports legacy snowflake-only serving paths and extensions', () {
      const url =
          'https://storage.googleapis.com/test-media/m/1234567890123456789.jpg?X-Goog-Signature=xyz#frag';
      expect(
        stableMediaCacheKey(url),
        'https://storage.googleapis.com/test-media/m/1234567890123456789.jpg',
      );
    });

    test('keys only the extensions the server publishes (M-18)', () {
      const base =
          'https://storage.googleapis.com/test-media/m/1234567890123456789';
      for (final ext in ['jpg', 'webp', 'gif', 'mp4']) {
        expect(stableMediaCacheKey('$base.$ext?sig=1'), '$base.$ext');
      }
      for (final ext in ['png', 'jpeg']) {
        expect(stableMediaCacheKey('$base.$ext?sig=1'), isNull);
      }
    });

    test('returns null for non-serving or invalid URLs', () {
      expect(stableMediaCacheKey(''), isNull);
      expect(stableMediaCacheKey('not-a-url'), isNull);
      expect(stableMediaCacheKey('https://example.com/avatar.jpg?v=2'), isNull);
      expect(
        stableMediaCacheKey(
          'https://storage.googleapis.com/test-media/u/uid/1234567890123456789.jpg?sig=1',
        ),
        isNull,
      );
    });
  });
}
