import 'dart:typed_data';

import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/domain/photo_look.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_canvas.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_session.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/layer_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import 'editor_harness.dart';

/// The editor's state: the decoded photo, layer images and mosaic, kept in
/// step with the edit, and the result on Next.
void main() {
  Uint8List png(int w, int h) =>
      Uint8List.fromList(img.encodePng(img.Image(width: w, height: h)));

  EditorSession make({PhotoEdit edit = PhotoEdit.none, String alt = ''}) =>
      EditorSession(initialEdit: edit, initialAlt: alt);

  testWidgets('load decodes the photo and the mosaic', (tester) async {
    final s = make();
    expect(s.ready, isFalse);
    await tester.runAsync(() => s.load(png(80, 60)));
    expect(s.ready, isTrue);
    expect(s.photo!.width, 80);
    expect(s.mosaic, isNotNull);
    expect(s.mosaic!.height, 48);
    s.dispose();
  });

  testWidgets('a large photo is decoded at most 1600 wide', (tester) async {
    final s = make();
    await tester.runAsync(() => s.load(png(2000, 100)));
    expect(s.photo!.width, 1600);
    s.dispose();
  });

  testWidgets('dispose evicts the decoded photo from the image cache', (
    tester,
  ) async {
    final source = png(80, 60);
    final s = make();
    await tester.runAsync(() => s.load(source));
    final key = await ResizeImage(
      MemoryImage(source),
      width: 1600,
    ).obtainKey(ImageConfiguration.empty);
    expect(imageCache.statusForKey(key).tracked, isTrue);
    s.dispose();
    expect(imageCache.statusForKey(key).tracked, isFalse);
  });

  testWidgets('changed follows the edit and the alt', (tester) async {
    final s = make(alt: 'a');
    await tester.runAsync(() => s.load(png(80, 60)));
    expect(s.changed, isFalse);
    s.setAlt('b');
    expect(s.changed, isTrue);
    s.setAlt('a');
    expect(s.changed, isFalse);
    // Layers alone count, though isIdentity ignores them.
    await tester.runAsync(
      () => s.apply(const PhotoEdit(layers: [TextLayer('x')])),
    );
    expect(s.changed, isTrue);
    s.dispose();
  });

  testWidgets('apply decodes layer images and rebuilds the mosaic on a turn', (
    tester,
  ) async {
    final s = make();
    final added = png(10, 20);
    await tester.runAsync(() async {
      await s.load(png(80, 60));
      var mosaic = s.mosaic;
      // A text is drawn over any redaction: the mosaic stays.
      await s.apply(const PhotoEdit(layers: [TextLayer('x')]));
      expect(identical(s.mosaic, mosaic), isTrue);
      // A photo overlay is under the redactions: the mosaic includes it.
      await s.apply(PhotoEdit(layers: [PhotoLayer(added)]));
      expect(s.images[added]!.height, 20);
      expect(identical(s.mosaic, mosaic), isFalse);
      mosaic = s.mosaic;
      await s.apply(PhotoEdit(layers: [PhotoLayer(added, x: 0.2)]));
      expect(identical(s.mosaic, mosaic), isFalse);
      mosaic = s.mosaic;
      await s.apply(s.edit.rotatedLeft());
      expect(s.mosaic!.width, 48);
      await s.apply(s.edit.withLook(filter: PhotoFilter.values.last));
      expect(identical(s.mosaic, mosaic), isFalse);
    });
    s.dispose();
  });

  testWidgets('overlapping applies end with the latest images', (tester) async {
    final s = make();
    final a = png(10, 10);
    final b = png(12, 12);
    final c = png(14, 14);
    await tester.runAsync(() async {
      await s.load(png(80, 60));
      final first = s.apply(PhotoEdit(layers: [PhotoLayer(a), PhotoLayer(b)]));
      final second = s.apply(PhotoEdit(layers: [PhotoLayer(c)]));
      final third = s.apply(PhotoEdit(layers: [PhotoLayer(b), PhotoLayer(c)]));
      await Future.wait([first, second, third]);
    });
    expect(s.images.keys.toSet(), {b, c});
    expect(s.images[c]!.width, 14);
    s.dispose();
  });

  testWidgets('dispose while decoding does not throw', (tester) async {
    final s = make();
    await tester.runAsync(() async {
      final load = s.load(png(80, 60));
      final apply = s.apply(PhotoEdit(layers: [PhotoLayer(png(9, 9))]));
      s.dispose();
      await Future.wait([load, apply]);
    });
    expect(tester.takeException(), isNull);
  });

  testWidgets('a source that cannot be decoded fails', (tester) async {
    final s = make();
    await tester.runAsync(() => s.load(Uint8List.fromList([1, 2, 3])));
    expect(s.ready, isFalse);
    expect(s.failed, isTrue);
    s.dispose();
  });

  testWidgets('finish: unchanged is the initial edit itself', (tester) async {
    final s = make();
    await tester.runAsync(() => s.load(png(80, 60)));
    final out = await tester.runAsync(s.finish);
    expect(identical(out, PhotoEdit.none), isTrue);
    s.dispose();
  });

  testWidgets('finish flattens the layers into markup', (tester) async {
    final s = make();
    await tester.runAsync(() => s.load(png(80, 60)));
    await tester.runAsync(
      () => s.apply(s.edit.withLook(layers: const [TextLayer('hi')])),
    );
    final flat = (await tester.runAsync(s.finish))!;
    expect(flat.markup, isNotNull);
    expect(flat.layers, const [TextLayer('hi')]);
    final markup = img.decodePng(flat.markup!.png)!;
    expect((markup.width, markup.height), (80, 60));
    s.dispose();
  });

  testWidgets('finish of a changed edit without layers clears the markup', (
    tester,
  ) async {
    final s = make(edit: PhotoEdit(markup: (png: png(4, 4), quarterTurns: 0)));
    await tester.runAsync(() => s.load(png(80, 60)));
    await tester.runAsync(() => s.apply(s.edit.rotatedLeft()));
    final out = (await tester.runAsync(s.finish))!;
    expect(out.markup, isNull);
    expect(out.quarterTurns, 3);
    s.dispose();
  });

  testWidgets('finish decodes a missing layer image once more', (tester) async {
    var calls = 0;
    Future<LayerImages> flaky(List<EditLayer> l, {LayerImages? reuse}) {
      calls++;
      // The apply's decode fails; finish's retry works.
      if (calls == 2) return Future.error(StateError('decode failed'));
      return decodeLayerImages(l, reuse: reuse);
    }

    final s = EditorSession(
      initialEdit: PhotoEdit.none,
      initialAlt: '',
      decodeImages: flaky,
    );
    final added = png(10, 10);
    await tester.runAsync(() async {
      await s.load(png(80, 60));
      await s.apply(PhotoEdit(layers: [PhotoLayer(added)]));
      expect(s.images.containsKey(added), isFalse);
      final out = await s.finish();
      expect(out.markup, isNotNull);
    });
    expect(calls, 3);
    expect(s.images.containsKey(added), isTrue);
    s.dispose();
  });

  testWidgets('finish throws when a layer image never decodes', (tester) async {
    var calls = 0;
    Future<LayerImages> failing(List<EditLayer> l, {LayerImages? reuse}) {
      calls++;
      if (l.isEmpty) return decodeLayerImages(l, reuse: reuse);
      return Future.error(StateError('decode failed'));
    }

    final s = EditorSession(
      initialEdit: PhotoEdit.none,
      initialAlt: '',
      decodeImages: failing,
    );
    Object? error;
    await tester.runAsync(() async {
      await s.load(png(80, 60));
      await s.apply(PhotoEdit(layers: [PhotoLayer(png(10, 10))]));
      try {
        await s.finish();
      } catch (e) {
        error = e;
      }
    });
    expect(error, isA<StateError>());
    expect(calls, 3);
    s.dispose();
  });

  group('EditorCanvas', () {
    testWidgets('keeps the photo shape and maps through the crop', (
      tester,
    ) async {
      final s = make(
        edit: const PhotoEdit(left: 0.5, right: 1, top: 0, bottom: 1),
      );
      addTearDown(s.dispose);
      await tester.runAsync(() => s.load(editorTestPhoto));
      late EditorViewport viewport;
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 400,
              height: 400,
              child: EditorCanvas(
                session: s,
                overlay: (_, v) {
                  viewport = v;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      );
      // The right half of an 80 x 60 photo is 40 x 60: 2:3, fit to 400 tall.
      final shown = 400 * 40 / 60;
      expect(viewport.photoRect.height, closeTo(400, 0.01));
      expect(viewport.photoRect.width, closeTo(shown * 2, 0.01));
      // The uncropped photo's left half is off to the left.
      final visibleLeft = (400 - shown) / 2;
      expect(viewport.photoRect.left, closeTo(visibleLeft - shown, 0.01));
      final p = viewport.toPhoto(Offset(visibleLeft, 200));
      expect(p.dx, closeTo(0.5, 1e-6));
      expect(p.dy, closeTo(0.5, 1e-6));
      final back = viewport.toLocal((x: 0.75, y: 0.25));
      expect(back.dx, closeTo(visibleLeft + shown / 2, 0.01));
      expect(back.dy, closeTo(100, 0.01));
      expect(viewport.shortSide, closeTo(400, 0.01));

      // Uncropped, the whole 4:3 photo fits the width.
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 400,
              height: 400,
              child: EditorCanvas(
                session: s,
                cropped: false,
                overlay: (_, v) {
                  viewport = v;
                  return const SizedBox.expand();
                },
              ),
            ),
          ),
        ),
      );
      expect(viewport.photoRect, const Rect.fromLTWH(0, 50, 400, 300));
    });
  });
}
