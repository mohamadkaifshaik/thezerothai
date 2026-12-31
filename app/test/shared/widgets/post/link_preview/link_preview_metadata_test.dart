import 'package:dzeroth/shared/widgets/post/link_preview/link_preview_metadata.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseHtmlMetadata', () {
    test('prefers og:title and og:description over title and description', () {
      const html = '''
        <html><head>
          <title>Fallback Title</title>
          <meta name="description" content="Fallback desc">
          <meta property="og:title" content="OG Title">
          <meta property="og:description" content="OG Description">
        </head><body><h1>Ignored</h1></body></html>
      ''';
      final meta = parseHtmlMetadata(html);
      expect(meta, isNotNull);
      expect(meta!.title, 'OG Title');
      expect(meta.description, 'OG Description');
    });

    test('handles reversed attributes, single quotes, and unquoted values', () {
      const html = '''
        <HTML><HEAD>
          <META content='Reversed &amp; Quoted' property="OG:TITLE" />
          <meta content="Desc with &#x20B9;99 &#39;quote&#39;" name=description>
        </HEAD></HTML>
      ''';
      final meta = parseHtmlMetadata(html);
      expect(meta, isNotNull);
      expect(meta!.title, 'Reversed & Quoted');
      expect(meta.description, "Desc with ₹99 'quote'");
    });

    test(
      'decodes named, decimal, and hex entities and normalizes whitespace',
      () {
        const html = '''
        <head>
          <title>
            Hello &lt;World&gt; &mdash; &quot;Test&quot; &nbsp; &#65;
          </title>
        </head>
      ''';
        final meta = parseHtmlMetadata(html);
        expect(meta, isNotNull);
        expect(meta!.title, 'Hello <World> — "Test" A');
        expect(meta.description, isEmpty);
      },
    );

    test('ignores commented-out tags and body content', () {
      const html = '''
        <html><head>
          <!-- <meta property="og:title" content="Commented"> -->
          <title>Real Title</title>
        </head><body>
          <meta property="og:title" content="Body Spoof">
        </body></html>
      ''';
      final meta = parseHtmlMetadata(html);
      expect(meta, isNotNull);
      expect(meta!.title, 'Real Title');
    });

    test('handles malformed/missing head tags gracefully', () {
      const html =
          '<title>No Head Tag</title><meta name="description" content="Works"><body>hi';
      final meta = parseHtmlMetadata(html);
      expect(meta, isNotNull);
      expect(meta!.title, 'No Head Tag');
      expect(meta.description, 'Works');
      expect(
        parseHtmlMetadata('<html><body>No metadata</body></html>'),
        isNull,
      );
    });

    test('truncates title to 200 runes and description to 280 runes', () {
      final longTitle = 'a' * 250;
      final longDesc = 'b' * 350;
      final html =
          '<head><title>$longTitle</title><meta name="description" content="$longDesc"></head>';
      final meta = parseHtmlMetadata(html);
      expect(meta!.title.runes.length, 200);
      expect(meta.description.runes.length, 280);
    });
  });

  // A preview loads by itself when its post comes into view, so what the other
  // site sends must not keep the phone busy: each of these took 4 to 39 s.
  group('a page made to be slow is read at once', () {
    String page(String part) =>
        (part * (96 * 1024 ~/ part.length + 1)).substring(0, 96 * 1024);
    for (final (name, markup) in [
      ('meta tags that never end', page('<meta ')),
      ('meta tags in open quotes', page('<meta "')),
      ('one endless attribute name', '<meta ${page('a')}>'),
      ('many long attribute names', page('<meta ${'a' * 4000}>')),
      ('comments that never end', page('<!--')),
      ('titles that never end', page('<title>')),
      ('heads that never end', page('<head>')),
      ('entities that never end', '<title>${page('&a')}</title>'),
    ]) {
      test(name, () {
        final watch = Stopwatch()..start();
        parseHtmlMetadata(markup);
        expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
      });
    }
  });

  test('a tag after one that never ends is still read', () {
    expect(
      parseHtmlMetadata(
        '<head><meta name="x" ${'y' * 20000} '
        '<meta property="og:title" content="A > B"></head>',
      )?.title,
      'A > B',
    );
  });
}
