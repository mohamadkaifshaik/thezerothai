import 'package:dzeroth/shared/widgets/primitives/display/app_network_image.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/shared/widgets/post/media/post_media.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/theme_harness.dart';

/// Photo clarity: the feed shows `thumbUrl` unless it has too few pixels for
/// the frame, then `url` with the thumbnail as placeholder; images decode at
/// the physical size the frame needs.

common.MediaRef _ref(int w, int h, {String thumb = 'https://cdn/t.jpg'}) =>
    common.MediaRef(
      url: 'https://cdn/full.jpg',
      thumbUrl: thumb,
      width: w,
      height: h,
      contentType: 'image/jpeg',
    );

Future<void> _pump(
  WidgetTester tester,
  common.MediaRef ref, {
  double dpr = 1,
  double column = 306,
}) async {
  addTearDown(() => tester.takeException());
  await pumpThemed(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(devicePixelRatio: dpr),
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: column,
            child: PostMedia(media: [ref]),
          ),
        ),
      ),
    ),
    size: const Size(390, 900),
  );
}

List<String> _urls(WidgetTester tester) => [
  for (final w in tester.widgetList<CachedNetworkImage>(
    find.byType(CachedNetworkImage),
  ))
    w.imageUrl,
];

void main() {
  group('thumbEdgeFor', () {
    test('infers the thumb edge from the stored full edge', () {
      expect(PostMedia.thumbEdgeFor(300), 300);
      expect(PostMedia.thumbEdgeFor(1600), 400); // legacy
      expect(PostMedia.thumbEdgeFor(1601), 1080);
      expect(PostMedia.thumbEdgeFor(2048), 1080);
    });
  });

  group('thumbSuffices', () {
    test('a legacy 400 px thumb is too small for almost any frame', () {
      expect(PostMedia.thumbSuffices(_ref(1600, 1200), 306), isTrue);
      expect(PostMedia.thumbSuffices(_ref(1600, 1200), 612), isFalse);
    });

    test('a 1080 px thumb covers a phone column at 3x, not wider', () {
      final ref = _ref(2048, 1536);
      expect(PostMedia.thumbSuffices(ref, 306 * 3), isTrue);
      expect(PostMedia.thumbSuffices(ref, 1080), isTrue);
      expect(PostMedia.thumbSuffices(ref, 1081), isFalse);
    });

    test('portrait thumbs are narrower than 1080 across', () {
      final ref = _ref(1536, 2048); // thumb 810 x 1080
      expect(PostMedia.thumbSuffices(ref, 810), isTrue);
      expect(PostMedia.thumbSuffices(ref, 811), isFalse);
    });

    test('a tiny photo has a thumb as big as the full image', () {
      expect(PostMedia.thumbSuffices(_ref(300, 200), 900), isTrue);
    });

    test('an unknown size is not trusted', () {
      expect(PostMedia.thumbSuffices(_ref(0, 0), 10), isFalse);
    });
  });

  test('neededPixels counts the side crop of a panorama', () {
    // A panorama in a frame narrower than its own aspect is drawn wider than
    // the frame.
    expect(PostMedia.neededPixels(const Size(300, 150), 2, 2), 600);
    expect(PostMedia.neededPixels(const Size(300, 300), 2, 1), 600);
    expect(PostMedia.neededPixels(const Size(300, 375), 0.8, 1), 300);
  });

  testWidgets('a new photo at 3x keeps the thumbnail', (tester) async {
    await _pump(tester, _ref(2048, 1536), dpr: 3);
    expect(_urls(tester), ['https://cdn/t.jpg']);
    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    // Never decoded below the physical pixels of the frame.
    expect(image.memCacheWidth, greaterThanOrEqualTo(306 * 3));
  });

  testWidgets('a legacy photo at 3x loads the full file, thumb underneath', (
    tester,
  ) async {
    await _pump(tester, _ref(1600, 1200), dpr: 3);
    expect(_urls(tester).first, 'https://cdn/full.jpg');
    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage).first,
    );
    expect(image.memCacheWidth, greaterThanOrEqualTo(306 * 3));
    // The placeholder is the thumbnail.
    final holder = image.placeholder!(
      tester.element(find.byType(PostMedia)),
      '',
    );
    expect(holder, isA<ColoredBox>());
    final thumb = (holder as ColoredBox).child;
    expect(thumb, isA<AppNetworkImage>());
    expect((thumb! as AppNetworkImage).url, 'https://cdn/t.jpg');
  });

  testWidgets(
    'a narrow feed row fetches each original once and keeps a thumbnail fallback',
    (tester) async {
      final refs = List.generate(
        16,
        (i) =>
            _ref(54, 1440, thumb: 'https://cdn/thumb-$i.jpg')
              ..url = 'https://cdn/full-$i.jpg',
      );
      await pumpThemed(
        tester,
        Align(
          alignment: Alignment.topLeft,
          child: MediaQuery(
            data: const MediaQueryData(devicePixelRatio: 2.75),
            child: SizedBox(width: 320, child: PostMedia(media: refs)),
          ),
        ),
      );
      final images = tester.widgetList<CachedNetworkImage>(
        find.byType(CachedNetworkImage),
      );
      final context = tester.element(find.byType(PostMedia));
      expect(images.map((image) => image.imageUrl), refs.map((ref) => ref.url));
      for (final (i, image) in images.indexed) {
        final loading =
            image.placeholder!(context, image.imageUrl) as ColoredBox;
        expect(loading.child, isNull);
        final error = image.errorWidget!(
          context,
          image.imageUrl,
          Exception(),
        ) as ColoredBox;
        expect((error.child! as AppNetworkImage).url, refs[i].thumbUrl);
      }
    },
  );

  testWidgets('a panorama decodes at the width its crop needs', (tester) async {
    // 4:1 stored, the frame is 3:1 at most: the image is drawn 4/3 wider
    // than the frame.
    await _pump(tester, _ref(4000, 1000), dpr: 2);
    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage).first,
    );
    expect(image.memCacheWidth, greaterThanOrEqualTo(306 * 2 * 4 / 3));
  });

  testWidgets('the detail view decodes a panorama at its crop width too', (
    tester,
  ) async {
    addTearDown(() => tester.takeException());
    await pumpThemed(
      tester,
      Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(devicePixelRatio: 2),
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 306,
              child: PostMedia(media: [_ref(4000, 1000)], useFullImage: true),
            ),
          ),
        ),
      ),
      size: const Size(390, 900),
    );
    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage).first,
    );
    expect(image.imageUrl, 'https://cdn/full.jpg');
    expect(image.memCacheWidth, greaterThanOrEqualTo(306 * 2 * 4 / 3));
  });

  testWidgets('a ref with no thumbnail never loads the full image', (
    tester,
  ) async {
    await _pump(tester, _ref(1600, 1200, thumb: ''), dpr: 3);
    expect(find.byType(CachedNetworkImage), findsNothing);
  });
}
