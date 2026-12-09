import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart'
    show kGifContentType, kVideoContentType;
import 'package:dzeroth/features/posts/presentation/media_viewer/photo_thumb_strip.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

/// The viewer's row of thumbnails: 40 dp images in 48 dp tap boxes, the
/// current one centred and at full opacity.
void main() {
  List<common.MediaRef> media() => [
    for (var i = 0; i < 5; i++)
      common.MediaRef(
        url: 'https://example.com/p$i.jpg',
        thumbUrl: 'https://example.com/t$i.jpg',
      ),
  ];

  Finder thumb(int i) => find.byKey(ValueKey('photo-thumb-$i'));

  Future<void> pumpStrip(
    WidgetTester tester, {
    required int current,
    List<common.MediaRef>? items,
    ValueChanged<int>? onSelect,
    bool reduceMotion = false,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(disableAnimations: reduceMotion),
            child: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: PhotoThumbStrip(
                  media: items ?? media(),
                  current: current,
                  onSelect: onSelect ?? (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets(
    'one 40 dp thumbnail per item, the current at full opacity, the others '
    'dimmed',
    (tester) async {
      await pumpStrip(tester, current: 1);
      final clips = find.descendant(
        of: find.byType(PhotoThumbStrip),
        matching: find.byType(ClipRRect),
      );
      expect(clips, findsNWidgets(5));
      for (final element in clips.evaluate()) {
        expect(
          tester.getSize(find.byWidget(element.widget)),
          const Size(40, 40),
        );
      }
      for (var i = 0; i < 5; i++) {
        final opacity = tester.widget<Opacity>(
          find.ancestor(
            of: find.descendant(of: thumb(i), matching: find.byType(ClipRRect)),
            matching: find.byType(Opacity),
          ),
        );
        expect(opacity.opacity, i == 1 ? 1.0 : 0.5, reason: 'thumb $i');
      }
      expect(tester.getSize(find.byType(PhotoThumbStrip)).height, 48);
    },
  );

  testWidgets('the current thumbnail is centred, also the first and last', (
    tester,
  ) async {
    await pumpStrip(tester, current: 0);
    expect(tester.getCenter(thumb(0)).dx, 195);

    // A new strip opens at its own current.
    await tester.pumpWidget(const SizedBox());
    await pumpStrip(tester, current: 4);
    expect(tester.getCenter(thumb(4)).dx, 195);

    // Changing current scrolls there.
    await pumpStrip(tester, current: 2);
    await tester.pumpAndSettle();
    expect(tester.getCenter(thumb(2)).dx, 195);
  });

  testWidgets('a change of current animates the strip', (tester) async {
    await pumpStrip(tester, current: 0);
    await pumpStrip(tester, current: 3);
    await tester.pump(const Duration(milliseconds: 50));
    // On its way: neither where it started nor where it ends.
    final midway = tester.getCenter(thumb(3)).dx;
    expect(midway, lessThan(195 + 3 * 48));
    expect(midway, greaterThan(195));
    await tester.pumpAndSettle();
    expect(tester.getCenter(thumb(3)).dx, 195);
  });

  testWidgets('reduced motion jumps', (tester) async {
    await pumpStrip(tester, current: 0, reduceMotion: true);
    await pumpStrip(tester, current: 3, reduceMotion: true);
    await tester.pump();
    expect(tester.getCenter(thumb(3)).dx, 195);
  });

  testWidgets('a tap selects that item', (tester) async {
    final selected = <int>[];
    await pumpStrip(tester, current: 0, onSelect: selected.add);
    await tester.tap(thumb(3));
    expect(selected, [3]);
  });

  testWidgets('each 48 dp box routes taps to its own item, up to its edges', (
    tester,
  ) async {
    final selected = <int>[];
    await pumpStrip(tester, current: 2, onSelect: selected.add);
    for (var i = 0; i < 5; i++) {
      final box = tester.getRect(thumb(i));
      expect(box.size, const Size(48, 48));
      // Neighbouring boxes touch and do not overlap.
      if (i > 0) expect(box.left, tester.getRect(thumb(i - 1)).right);
      final c = box.center;
      for (final point in [
        c,
        c.translate(-23, 0),
        c.translate(23, 0),
        c.translate(0, -23),
        c.translate(0, 23),
        c.translate(-23, -23),
        c.translate(23, 23),
      ]) {
        selected.clear();
        await tester.tapAt(point);
        expect(selected, [i], reason: 'thumb $i at $point');
      }
    }
  });

  testWidgets('labels: Photo N of M, the current one selected', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpStrip(tester, current: 1);
    expect(
      tester.getSemantics(thumb(1)),
      matchesSemantics(
        label: 'Photo 2 of 5',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(thumb(0)),
      matchesSemantics(
        label: 'Photo 1 of 5',
        isButton: true,
        hasSelectedState: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  testWidgets('uses thumbUrl, falling back to url', (tester) async {
    final items = media()
      ..[2] = common.MediaRef(url: 'https://example.com/p2.jpg');
    await pumpStrip(tester, current: 0, items: items);
    final urls = tester
        .widgetList<CachedNetworkImage>(find.byType(CachedNetworkImage))
        .map((w) => w.imageUrl)
        .toList();
    expect(urls, [
      'https://example.com/t0.jpg',
      'https://example.com/t1.jpg',
      'https://example.com/p2.jpg',
      'https://example.com/t3.jpg',
      'https://example.com/t4.jpg',
    ]);
    final image = tester.widget<CachedNetworkImage>(
      find.descendant(of: thumb(0), matching: find.byType(CachedNetworkImage)),
    );
    expect(image.fit, BoxFit.cover);
  });

  testWidgets(
    'no URL, or a GIF or video without a still, draws a plain square',
    (tester) async {
      final items = media()
        ..[1] = common.MediaRef()
        ..[2] = common.MediaRef(
          url: 'https://example.com/anim.gif',
          contentType: kGifContentType,
        )
        ..[3] = common.MediaRef(
          url: 'https://example.com/clip.mp4',
          contentType: kVideoContentType,
        );
      await pumpStrip(tester, current: 0, items: items);
      for (final i in [1, 2, 3]) {
        expect(
          find.descendant(
            of: thumb(i),
            matching: find.byType(CachedNetworkImage),
          ),
          findsNothing,
          reason: 'thumb $i',
        );
        expect(
          find.descendant(of: thumb(i), matching: find.byType(ClipRRect)),
          findsOneWidget,
        );
      }
      expect(find.byType(CachedNetworkImage), findsNWidgets(2));
    },
  );
}
