import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/layer_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

/// The painter that draws the editable layers and flattens them into the
/// transparent markup PNG.
void main() {
  Future<ui.Image> decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  /// A [width] x [height] photo; with [gradient], red rises left to right.
  Future<ui.Image> photoOf(int width, int height, {bool gradient = false}) {
    final image = img.Image(width: width, height: height);
    for (final p in image) {
      if (gradient) {
        p.setRgb(p.x * 255 ~/ (width - 1), 40, 200 - p.x * 200 ~/ (width - 1));
      } else {
        p.setRgb(30, 120, 60);
      }
    }
    return decode(Uint8List.fromList(img.encodePng(image)));
  }

  /// [edit] flattened over [photo], decoded; null when nothing is painted.
  Future<img.Image?> flatten(
    ui.Image photo,
    PhotoEdit edit, {
    LayerImages? images,
  }) async {
    final markup = await flattenLayers(
      photo,
      edit,
      images ?? LayerImages.identity(),
    );
    return markup == null ? null : img.decodePng(markup.png);
  }

  testWidgets('no layers flatten to null', (tester) async {
    await tester.runAsync(() async {
      final photo = await photoOf(100, 50);
      expect(await flatten(photo, PhotoEdit.none), isNull);
      photo.dispose();
    });
  });

  testWidgets('a black box is opaque black and the rest transparent', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final photo = await photoOf(100, 50);
      final png = (await flatten(
        photo,
        const PhotoEdit(
          layers: [RedactBox(0.1, 0.1, 0.5, 0.5)],
          redactStyle: RedactStyle.box,
        ),
      ))!;
      photo.dispose();
      expect((png.width, png.height), (100, 50));
      final inside = png.getPixel(30, 15);
      expect([inside.r, inside.g, inside.b, inside.a], [0, 0, 0, 255]);
      expect(png.getPixel(80, 40).a, 0);
    });
  });

  testWidgets('a blur box is a coarse mosaic: each cell is one colour', (
    tester,
  ) async {
    await tester.runAsync(() async {
      // 480 x 240: the mosaic is 96 x 48, so every cell is exactly 5 px.
      final photo = await photoOf(480, 240, gradient: true);
      final png = (await flatten(
        photo,
        const PhotoEdit(layers: [RedactBox(0.1, 0.1, 0.5, 0.5)]),
      ))!;
      photo.dispose();
      expect((png.width, png.height), (480, 240));
      final colours = <int>{};
      // The box is x 48..240, y 24..120; these cells lie fully inside it.
      for (var cx = 10; cx < 48; cx++) {
        for (var cy = 5; cy < 24; cy++) {
          final first = png.getPixel(cx * 5 + 1, cy * 5 + 1);
          expect(first.a, 255);
          for (var dx = 1; dx <= 3; dx++) {
            for (var dy = 1; dy <= 3; dy++) {
              final p = png.getPixel(cx * 5 + dx, cy * 5 + dy);
              expect(
                [p.r, p.g, p.b, p.a],
                [first.r, first.g, first.b, first.a],
                reason: 'cell ($cx, $cy) at +($dx, $dy)',
              );
            }
          }
          colours.add(first.r.toInt());
        }
      }
      // Not trivially uniform: the gradient shows across the cells.
      expect(colours.length, greaterThan(10));
      expect(png.getPixel(400, 200).a, 0);
    });
  });

  testWidgets('a pixelate stroke is a mosaic under the stroke only', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final photo = await photoOf(480, 240, gradient: true);
      final png = (await flatten(
        photo,
        const PhotoEdit(
          layers: [
            PixelateStroke(
              points: [(x: 0.1, y: 0.5), (x: 0.9, y: 0.5)],
              width: 0.2,
            ),
          ],
        ),
      ))!;
      photo.dispose();
      expect(png.getPixel(240, 120).a, 255);
      expect(png.getPixel(240, 10).a, 0);
    });
  });

  testWidgets('an eraser stroke clears the drawing under it', (tester) async {
    await tester.runAsync(() async {
      final photo = await photoOf(200, 100);
      const points = [(x: 0.1, y: 0.5), (x: 0.9, y: 0.5)];
      const red = StrokeLayer(points: points, color: 0xffff3b30, width: 0.1);
      final drawn = (await flatten(photo, const PhotoEdit(layers: [red])))!;
      final erased = (await flatten(
        photo,
        const PhotoEdit(
          layers: [
            red,
            StrokeLayer(
              points: points,
              color: 0xffffffff,
              width: 0.2,
              erase: true,
            ),
          ],
        ),
      ))!;
      photo.dispose();
      for (final x in [30, 100, 170]) {
        final p = drawn.getPixel(x, 50);
        expect([p.r, p.g, p.b, p.a], [255, 59, 48, 255], reason: 'x $x');
        expect(erased.getPixel(x, 50).a, 0, reason: 'x $x');
      }
    });
  });

  testWidgets('white filled text sits on a black pill', (tester) async {
    await tester.runAsync(() async {
      final photo = await photoOf(400, 200);
      const text = TextLayer('Hello', size: 0.1);
      final png = (await flatten(photo, const PhotoEdit(layers: [text])))!;
      photo.dispose();
      final style = textStyleFor(text, 200);
      final painter = TextPainter(
        text: TextSpan(text: text.text, style: style),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
      )..layout(maxWidth: 0.9 * 400);
      final fontSize = style.fontSize!;
      final left = 200 - painter.width / 2 - 0.3 * fontSize;
      painter.dispose();
      // Inside the horizontal padding, at the vertical centre.
      final p = png.getPixel((left + 2).round(), 100);
      expect([p.r, p.g, p.b, p.a], [0, 0, 0, 255]);
      // Just outside the pill.
      expect(png.getPixel((left - 3).round(), 100).a, 0);
    });
  });

  testWidgets('a wrapped pill hugs the longest line', (tester) async {
    await tester.runAsync(() async {
      final photo = await photoOf(400, 200);
      // Too long for 0.9 of the width: it wraps into two 15-glyph lines.
      final word = 'W' * 15;
      final text = TextLayer('$word $word', size: 0.1);
      final png = (await flatten(photo, PhotoEdit(layers: [text])))!;
      photo.dispose();
      // Ahem glyphs are 20 px: the lines are 300 px wide, so the pill spans
      // 44..356 rather than 0.9 of the width (14..386).
      final p = png.getPixel(47, 100);
      expect([p.r, p.g, p.b, p.a], [0, 0, 0, 255]);
      expect(png.getPixel(30, 100).a, 0);
      expect(png.getPixel(370, 100).a, 0);
    });
  });

  testWidgets('item bounds follow the painted text and photo layers', (
    tester,
  ) async {
    final photo = (await tester.runAsync(() => photoOf(400, 200)))!;
    const text = TextLayer('Hi', size: 0.1, x: 0.25, y: 0.5);
    final added = Uint8List(1);
    final overlay = PhotoLayer(added, x: 0.75, y: 0.5, size: 0.5);
    final painter = LayerPainter(
      photo: photo,
      edit: PhotoEdit(
        layers: [
          const StrokeLayer(
            points: [(x: 0.5, y: 0.5)],
            color: 0xffffffff,
            width: 0.5,
          ),
          overlay,
          text,
        ],
      ),
      images: LayerImages.identity()..[added] = photo,
    );
    final box = painter.itemSize(text)!;
    // Ahem glyphs: 2 x 20 px wide, one line, plus the pill's padding.
    expect(box.width, moreOrLessEquals(40 + 12, epsilon: 0.5));
    expect(box.height, moreOrLessEquals(20 + 6, epsilon: 0.5));
    expect(painter.itemAt(const Offset(100, 100)), same(text));
    expect(painter.itemAt(const Offset(100 + 30, 100)), isNull);
    // The added photo (2:1, long edge 100 px) is centred at (300, 100).
    expect(painter.itemAt(const Offset(340, 80)), same(overlay));
    expect(painter.itemAt(const Offset(300, 130)), isNull);
    // Strokes are not items.
    expect(painter.itemAt(const Offset(200, 100)), isNull);
    photo.dispose();
  });

  for (final (width, height) in [(1000, 100), (100, 1000)]) {
    testWidgets('text on a $width x $height photo stays inside it', (
      tester,
    ) async {
      await tester.runAsync(() async {
        final photo = await photoOf(width, height);
        final png = (await flatten(
          photo,
          const PhotoEdit(layers: [TextLayer('Hello')]),
        ))!;
        photo.dispose();
        expect((png.width, png.height), (width, height));
        expect(png.getPixel(width ~/ 2, height ~/ 2).a, greaterThan(0));
      });
    });
  }

  testWidgets('emoji and multi-line text flatten', (tester) async {
    await tester.runAsync(() async {
      final photo = await photoOf(300, 200);
      final png = (await flatten(
        photo,
        const PhotoEdit(
          layers: [TextLayer('Hi 😀\nthere', look: TextLook.plain)],
        ),
      ))!;
      photo.dispose();
      expect(png.getPixel(150, 100).a, greaterThan(0));
    });
  });

  testWidgets('a turned photo flattens at its turned size', (tester) async {
    await tester.runAsync(() async {
      final photo = await photoOf(100, 50);
      final edit = const PhotoEdit(
        layers: [RedactBox(0.1, 0.1, 0.5, 0.5)],
        redactStyle: RedactStyle.box,
      ).rotatedLeft();
      final markup = (await flattenLayers(
        photo,
        edit,
        LayerImages.identity(),
      ))!;
      photo.dispose();
      final png = img.decodePng(markup.png)!;
      expect((png.width, png.height), (50, 100));
      expect(markup.quarterTurns, 3);
      // (0.1..0.5, 0.1..0.5) turned left is (0.1..0.5, 0.5..0.9).
      expect(png.getPixel(15, 70).a, 255);
      expect(png.getPixel(15, 30).a, 0);
    });
  });

  testWidgets('a collage is opaque with the photo in cell 1', (tester) async {
    await tester.runAsync(() async {
      final photo = await photoOf(1000, 500);
      final blue = Uint8List.fromList(
        img.encodePng(
          img.fill(
            img.Image(width: 40, height: 40),
            color: img.ColorRgb8(0, 0, 255),
          ),
        ),
      );
      final collage = CollageLayer(
        layout: CollageLayout.sideBySide,
        dividerColor: 0xffff0000,
        images: [blue],
      );
      final images = await decodeLayerImages([collage]);
      final png = (await flatten(
        photo,
        PhotoEdit(layers: [collage]),
        images: images,
      ))!;
      photo.dispose();
      for (final image in images.values) {
        image.dispose();
      }
      List<num> rgba(int x, int y) {
        final p = png.getPixel(x, y);
        return [p.r, p.g, p.b, p.a];
      }

      expect(rgba(250, 250), [30, 120, 60, 255]); // the photo
      expect(rgba(750, 250), [0, 0, 255, 255]); // the added image
      expect(rgba(500, 250), [255, 0, 0, 255]); // the 4.5 px gutter
    });
  });

  testWidgets('decoded images are reused and stale ones disposed', (
    tester,
  ) async {
    await tester.runAsync(() async {
      Uint8List jpeg() =>
          Uint8List.fromList(img.encodePng(img.Image(width: 8, height: 8)));
      final kept = jpeg();
      final dropped = jpeg();
      final first = await decodeLayerImages([
        PhotoLayer(kept),
        CollageLayer(layout: CollageLayout.sideBySide, images: [dropped]),
      ]);
      expect(first.length, 2);
      final keptImage = first[kept]!;
      final droppedImage = first[dropped]!;
      final second = await decodeLayerImages([
        PhotoLayer(kept),
        PhotoLayer(kept, x: 0.2),
      ], reuse: first);
      expect(second.length, 1);
      expect(identical(second[kept], keptImage), isTrue);
      expect(keptImage.debugDisposed, isFalse);
      expect(droppedImage.debugDisposed, isTrue);
      // Keyed by identity: equal bytes in another list are another entry.
      expect(second[Uint8List.fromList(kept)], isNull);
      keptImage.dispose();
    });
  });

  test('text looks', () {
    ({Color text, Color? background}) look(int color, TextLook l) =>
        resolveTextLook(TextLayer('a', color: color, look: l));
    const white = Color(0xffffffff);
    const black = Color(0xff000000);
    const red = Color(0xffff3b30);
    expect(look(0xffff3b30, TextLook.filled), (text: white, background: red));
    expect(look(0xffffffff, TextLook.filled), (text: white, background: black));
    expect(look(0xffff3b30, TextLook.plain), (text: red, background: null));
    expect(look(0xffff3b30, TextLook.inverse), (text: red, background: white));
    expect(look(0xffffffff, TextLook.inverse), (
      text: white,
      background: black,
    ));
  });

  test('text styles follow the font mapping and size', () {
    TextStyle style(TextFont f) =>
        textStyleFor(TextLayer('a', font: f, size: 0.1, scale: 2), 300);
    expect(style(TextFont.basic).fontSize, closeTo(60, 1e-9));
    expect(style(TextFont.basic).fontFamily, 'Inter');
    expect(style(TextFont.basic).fontWeight, FontWeight.w600);
    expect(style(TextFont.strong).fontWeight, FontWeight.w800);
    expect(style(TextFont.strong).fontStyle, FontStyle.italic);
    // Bundled fonts: CanvasKit (web) resolves no generic families.
    expect(style(TextFont.typewriter).fontFamily, 'EditorTypewriter');
    expect(style(TextFont.typewriter).fontFamilyFallback, [
      'monospace',
      'Courier',
      'Menlo',
    ]);
    expect(style(TextFont.poster).fontFamily, 'EditorPoster');
    // Abril Fatface has one weight; asking for more would fake a bold.
    expect(style(TextFont.poster).fontWeight, FontWeight.w400);
    expect(style(TextFont.poster).fontFamilyFallback, [
      'serif',
      'Georgia',
      'Times New Roman',
    ]);
  });
}
