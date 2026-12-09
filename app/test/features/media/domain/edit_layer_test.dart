import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/image_preflight.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../../../support/fakes/raster_fakes.dart';

void main() {
  group('TextLayer', () {
    test('equal by value; any changed field makes it unequal', () {
      const a = TextLayer('hi');
      expect(a, const TextLayer('hi'));
      expect(a.hashCode, const TextLayer('hi').hashCode);
      final changed = <TextLayer>[
        a.copyWith(text: 'ho'),
        a.copyWith(font: TextFont.poster),
        a.copyWith(color: 0xff000000),
        a.copyWith(look: TextLook.inverse),
        a.copyWith(size: 0.1),
        a.copyWith(x: 0.4),
        a.copyWith(y: 0.4),
        a.copyWith(scale: 2),
        a.copyWith(angle: 1),
        a.copyWith(cell: 0),
      ];
      for (final c in changed) {
        expect(c, isNot(a));
      }
      expect(a.copyWith(), a);
    });

    test('defaults', () {
      const t = TextLayer('hi');
      expect(t.font, TextFont.basic);
      expect(t.color, 0xffffffff);
      expect(t.look, TextLook.filled);
      expect(t.size, 0.08);
      expect((t.x, t.y, t.scale, t.angle), (0.5, 0.5, 1.0, 0.0));
    });
  });

  test('TextLook cycles filled -> plain -> inverse -> filled', () {
    expect(TextLook.filled.next, TextLook.plain);
    expect(TextLook.plain.next, TextLook.inverse);
    expect(TextLook.filled.next.next.next, TextLook.filled);
  });

  test('TextFont labels', () {
    expect(TextFont.values.map((f) => f.label), [
      'Basic',
      'Strong',
      'Typewriter',
      'Poster',
    ]);
  });

  test('CollageLayout cells', () {
    expect(CollageLayout.values.map((l) => l.cells), [2, 2, 3, 3, 4]);
  });

  test('kEditorPalette has the 11 named colours in order', () {
    expect(kEditorPalette.map((c) => c.name), [
      'White',
      'Black',
      'Red',
      'Orange',
      'Yellow',
      'Green',
      'Neon green',
      'Teal',
      'Blue',
      'Purple',
      'Magenta',
    ]);
    expect(kEditorPalette.first.argb, 0xffffffff);
    expect(kEditorPalette.last.argb, 0xffff2d95);
  });

  group('rotatedLeft', () {
    test(
      'a text layer on PhotoEdit maps (x, y) -> (y, 1 - x), angle - pi/2',
      () {
        final t =
            const PhotoEdit(layers: [TextLayer('a', x: 0.9, y: 0.1)])
                    .rotatedLeft()
                    .layers
                    .single
                as TextLayer;
        expect(t.x, closeTo(0.1, 1e-9));
        expect(t.y, closeTo(0.1, 1e-9));
        expect(t.angle, closeTo(-math.pi / 2, 1e-9));
        expect(t.text, 'a');
      },
    );

    test('a redact box maps its corners and re-normalises', () {
      expect(
        const RedactBox(0.6, 0.0, 1.0, 0.2).rotatedLeft(),
        const RedactBox(0.0, 0.0, 0.2, 0.4),
      );
    });

    test('strokes map every point and keep width', () {
      const s = StrokeLayer(
        points: [(x: 0.2, y: 0.3), (x: 0.5, y: 0.5)],
        color: 0xffff3b30,
        width: 0.02,
        erase: true,
      );
      expect(
        s.rotatedLeft(),
        const StrokeLayer(
          points: [(x: 0.3, y: 0.8), (x: 0.5, y: 0.5)],
          color: 0xffff3b30,
          width: 0.02,
          erase: true,
        ),
      );
      const p = PixelateStroke(points: [(x: 0.25, y: 0.5)], width: 0.1);
      expect(
        p.rotatedLeft(),
        const PixelateStroke(points: [(x: 0.5, y: 0.75)], width: 0.1),
      );
    });

    test('a photo layer moves and turns; a collage is unchanged', () {
      final bytes = Uint8List(4);
      final p = PhotoLayer(bytes, x: 0.75, y: 0.25).rotatedLeft();
      expect((p.x, p.y), (0.25, 0.25));
      expect(p.angle, closeTo(-math.pi / 2, 1e-9));
      expect(identical(p.bytes, bytes), isTrue);
      final c = CollageLayer(layout: CollageLayout.grid, images: [bytes]);
      expect(identical(c.rotatedLeft(), c), isTrue);
    });
  });

  group('cell', () {
    final bytes = Uint8List(4);
    final layers = <EditLayer>[
      const TextLayer('hi'),
      const StrokeLayer(points: [(x: 0.2, y: 0.3)], color: 1, width: 0.1),
      const PixelateStroke(points: [(x: 0.2, y: 0.3)], width: 0.1),
      const RedactBox(0.1, 0.2, 0.3, 0.4),
      PhotoLayer(bytes),
    ];

    test('defaults to null; layers differing only in it are unequal', () {
      for (final l in layers) {
        expect(l.cell, isNull);
        final pinned = l.withCell(1);
        expect(pinned.cell, 1);
        expect(pinned, isNot(l));
        expect(pinned, l.withCell(1));
        expect(pinned.hashCode, l.withCell(1).hashCode);
        expect(pinned.withCell(null), l);
      }
    });

    test('kept by copyWith and rotatedLeft', () {
      expect(const TextLayer('hi', cell: 2).copyWith(x: 0.1).cell, 2);
      expect(PhotoLayer(bytes, cell: 2).copyWith(x: 0.1).cell, 2);
      for (final l in layers) {
        expect(l.withCell(2).rotatedLeft().cell, 2);
      }
      final c = CollageLayer(layout: CollageLayout.grid, images: [bytes]);
      expect(c.cell, isNull);
      expect(identical(c.withCell(1), c), isTrue);
    });
  });

  group('equality of other layers', () {
    test('strokes compare points by value', () {
      StrokeLayer s(double x) =>
          StrokeLayer(points: [(x: x, y: 0)], color: 1, width: 0.1);
      expect(s(0.1), s(0.1));
      expect(s(0.1).hashCode, s(0.1).hashCode);
      expect(s(0.1), isNot(s(0.2)));
    });

    test('byte lists compare by identity', () {
      final a = Uint8List.fromList([1, 2]);
      final b = Uint8List.fromList([1, 2]);
      expect(PhotoLayer(a), PhotoLayer(a));
      expect(PhotoLayer(a).hashCode, PhotoLayer(a).hashCode);
      expect(PhotoLayer(a), isNot(PhotoLayer(b)));
      expect(PhotoLayer(a).copyWith(size: 0.5), isNot(PhotoLayer(a)));
      CollageLayer c(List<Uint8List> images) =>
          CollageLayer(layout: CollageLayout.stacked, images: images);
      expect(c([a]), c([a]));
      expect(c([a]).hashCode, c([a]).hashCode);
      expect(c([a]), isNot(c([b])));
      expect(c([a]), isNot(c([a, a])));
    });
  });

  group('shrinkEmbeddedImage', () {
    test('caps the long edge at 1024 px and encodes a JPEG', () async {
      final png = Uint8List.fromList(
        img.encodePng(img.Image(width: 3000, height: 1500)),
      );
      final out = await shrinkEmbeddedImage(png);
      expect(out.sublist(0, 2), [0xFF, 0xD8]);
      final decoded = img.decodeImage(out)!;
      expect((decoded.width, decoded.height), (1024, 512));
    });

    test(
      'keeps transparency as a PNG; an opaque RGBA image is a JPEG',
      () async {
        final logo = img.Image(width: 40, height: 20, numChannels: 4)
          ..clear(img.ColorRgba8(255, 0, 0, 255))
          ..setPixelRgba(0, 0, 0, 0, 0, 0);
        final out = await shrinkEmbeddedImage(
          Uint8List.fromList(img.encodePng(logo)),
        );
        expect(out.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
        final decoded = img.decodePng(out)!;
        expect(decoded.getPixel(0, 0).a, 0);
        expect(decoded.getPixel(1, 0).a, 255);

        final opaque = img.Image(width: 40, height: 20, numChannels: 4)
          ..clear(img.ColorRgba8(255, 0, 0, 255));
        final jpeg = await shrinkEmbeddedImage(
          Uint8List.fromList(img.encodePng(opaque)),
        );
        expect(jpeg.sublist(0, 2), [0xFF, 0xD8]);
      },
    );

    test(
      'throws UnsupportedImageException for bytes that do not decode',
      () async {
        await expectLater(
          shrinkEmbeddedImage(Uint8List.fromList([1, 2, 3, 4])),
          throwsA(isA<UnsupportedImageException>()),
        );
      },
    );

    test('refuses a header over 50 MP before any decode', () async {
      // A header only: decoding it would fail differently.
      await expectLater(
        shrinkEmbeddedImage(fakeJpeg(12000, 9000)),
        throwsA(same(tooLargeSource)),
      );
      await expectLater(
        shrinkEmbeddedImage(webpVp8x(10000, 10000)),
        throwsA(same(tooLargeSource)),
      );
    });
  });

  // The web path: `compute` has no isolate there, so the engine's codec
  // shrinks the image (off the Dart thread) and it is stored as a PNG.
  group('shrinkEmbeddedImageOnWeb', () {
    testWidgets('caps the long edge at 1024 px and encodes a PNG', (
      tester,
    ) async {
      final out = await tester.runAsync(
        () => shrinkEmbeddedImageOnWeb(
          Uint8List.fromList(
            img.encodePng(img.Image(width: 3000, height: 1500)),
          ),
        ),
      );
      expect(out!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
      final decoded = img.decodePng(out)!;
      expect((decoded.width, decoded.height), (1024, 512));
    });

    testWidgets('a tall image is capped on its height; a small one is kept', (
      tester,
    ) async {
      final tall = await tester.runAsync(
        () => shrinkEmbeddedImageOnWeb(
          Uint8List.fromList(
            img.encodePng(img.Image(width: 500, height: 2000)),
          ),
        ),
      );
      final tallPng = img.decodePng(tall!)!;
      expect((tallPng.width, tallPng.height), (256, 1024));
      final small = await tester.runAsync(
        () => shrinkEmbeddedImageOnWeb(
          Uint8List.fromList(img.encodePng(img.Image(width: 40, height: 20))),
        ),
      );
      final smallPng = img.decodePng(small!)!;
      expect((smallPng.width, smallPng.height), (40, 20));
    });

    testWidgets('refuses an oversized header and bytes that do not decode', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await expectLater(
          shrinkEmbeddedImageOnWeb(fakeJpeg(12000, 9000)),
          throwsA(same(tooLargeSource)),
        );
        await expectLater(
          shrinkEmbeddedImageOnWeb(Uint8List.fromList([1, 2, 3, 4])),
          throwsA(isA<UnsupportedImageException>()),
        );
      });
    });
  });
}
