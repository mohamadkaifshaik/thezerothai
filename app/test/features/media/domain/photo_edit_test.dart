import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/image_preflight.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/domain/photo_look.dart';
import 'package:dzeroth/features/media/domain/raster_image_processor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../../../support/fakes/raster_fakes.dart';

/// Left half red, right half blue.
Uint8List _redBlue(int w, int h) {
  final image = img.Image(width: w, height: h);
  img.fill(image, color: img.ColorRgb8(0, 0, 255));
  img.fillRect(
    image,
    x1: 0,
    y1: 0,
    x2: w ~/ 2 - 1,
    y2: h - 1,
    color: img.ColorRgb8(255, 0, 0),
  );
  return Uint8List.fromList(img.encodePng(image));
}

bool _isRed(img.Pixel p) => p.r > 200 && p.b < 60;
bool _isBlue(img.Pixel p) => p.b > 200 && p.r < 60;

void _expectInside(CropFractions b) {
  expect(b.left, inInclusiveRange(0.0, 1.0));
  expect(b.top, inInclusiveRange(0.0, 1.0));
  expect(b.right, inInclusiveRange(0.0, 1.0));
  expect(b.bottom, inInclusiveRange(0.0, 1.0));
  expect(b.right - b.left, greaterThanOrEqualTo(kMinCropSide - 1e-9));
  expect(b.bottom - b.top, greaterThanOrEqualTo(kMinCropSide - 1e-9));
}

void main() {
  group('crop maths', () {
    test('rotatedSize swaps on odd turns', () {
      expect(rotatedSize(40, 20, 0), (width: 40, height: 20));
      expect(rotatedSize(40, 20, 1), (width: 20, height: 40));
      expect(rotatedSize(40, 20, 2), (width: 40, height: 20));
      expect(rotatedSize(40, 20, 3), (width: 20, height: 40));
    });

    test('editCropRect is integer, non-empty and inside the photo', () {
      expect(editCropRect(PhotoEdit.none, 40, 20), (
        x: 0,
        y: 0,
        width: 40,
        height: 20,
      ));
      const e = PhotoEdit(left: 0.25, top: 0.5, right: 0.75, bottom: 1);
      expect(editCropRect(e, 40, 20), (x: 10, y: 10, width: 20, height: 10));
      const sliver = PhotoEdit(left: 0.999, top: 0.999, right: 1, bottom: 1);
      final r = editCropRect(sliver, 10, 10);
      expect(r.width, greaterThanOrEqualTo(1));
      expect(r.height, greaterThanOrEqualTo(1));
      expect(r.x + r.width, lessThanOrEqualTo(10));
      expect(r.y + r.height, lessThanOrEqualTo(10));
    });

    test('the presets are Original, Wide and Square', () {
      expect(CropPreset.values.map((p) => p.label), [
        'Original',
        'Wide',
        'Square',
      ]);
    });

    test('presets: the biggest centred box of that shape', () {
      // A 4:3 landscape photo.
      const aspect = 4 / 3;
      final square = fitPreset(CropPreset.square.ratio, aspect);
      expect(square.right - square.left, closeTo(0.75, 1e-9));
      expect(square.bottom - square.top, 1);
      expect(square.left, closeTo(0.125, 1e-9));

      final wide = fitPreset(CropPreset.wide.ratio, aspect);
      expect(wide.right - wide.left, 1);
      expect((wide.bottom - wide.top) * 3 / 4, closeTo(9 / 16 * 1, 1e-9));
      // The pixel shape is the asked one: (w * 4) / (h * 3) = 16 / 9.
      expect(
        (wide.right - wide.left) * 4 / ((wide.bottom - wide.top) * 3),
        closeTo(16 / 9, 1e-9),
      );

      expect(fitPreset(CropPreset.original.ratio, aspect), kFullCrop);
    });

    test('a preset keeps the box near where it was', () {
      const left = (left: 0.0, top: 0.0, right: 0.2, bottom: 0.2);
      final box = fitPreset(1, 1, around: left);
      _expectInside(box);
      expect(box.left, 0);
    });

    test('moveCrop and zoomCrop never leave the photo', () {
      const box = (left: 0.2, top: 0.2, right: 0.6, bottom: 0.6);
      _expectInside(moveCrop(box, -5, 5));
      expect(moveCrop(box, -5, 0).left, 0);
      for (final f in [0.01, 0.5, 2.0, 50.0]) {
        _expectInside(zoomCrop(box, f));
      }
      final tiny = zoomCrop(box, 0.0001);
      expect(tiny.right - tiny.left, closeTo(kMinCropSide, 1e-9));
    });

    test('dragHandle: free and ratio-locked, extreme drags stay inside', () {
      const box = (left: 0.2, top: 0.2, right: 0.8, bottom: 0.8);
      for (final handle in CropHandle.values) {
        for (final d in [-3.0, -0.3, 0.0, 0.3, 3.0]) {
          for (final e in [-3.0, 0.0, 3.0]) {
            _expectInside(dragHandle(box, handle, d, e));
            _expectInside(
              dragHandle(box, handle, d, e, ratio: 16 / 9, photoAspect: 4 / 3),
            );
          }
        }
      }
      // Free: only the dragged corner moves.
      final free = dragHandle(box, CropHandle.bottomRight, -0.1, 0.1);
      expect(free.left, 0.2);
      expect(free.top, 0.2);
      expect(free.right, closeTo(0.7, 1e-9));
      expect(free.bottom, closeTo(0.9, 1e-9));
      // Locked square on a square photo: the shape holds.
      final locked = dragHandle(
        box,
        CropHandle.bottomRight,
        -0.2,
        0.0,
        ratio: 1,
        photoAspect: 1,
      );
      expect(
        locked.right - locked.left,
        closeTo(locked.bottom - locked.top, 1e-9),
      );
    });

    test('dragEdge moves only the dragged edge', () {
      final b = dragEdge(kFullCrop, CropEdge.left, 0.2);
      expect(b.left, 0.2);
      expect(b.right, closeTo(1, 1e-9));
      expect(b.top, closeTo(0, 1e-9));
      expect(b.bottom, closeTo(1, 1e-9));
      final t = dragEdge(kFullCrop, CropEdge.bottom, -0.3);
      expect(t.bottom, closeTo(0.7, 1e-9));
      expect((t.left, t.top), (0.0, 0.0));
      expect(t.right, closeTo(1, 1e-9));
    });

    test('dragEdge past the opposite edge stops kMinCropSide from it', () {
      const box = (left: 0.2, top: 0.2, right: 0.8, bottom: 0.8);
      final l = dragEdge(box, CropEdge.left, 5);
      expect(l.left, closeTo(0.8 - kMinCropSide, 1e-9));
      expect(l.right, closeTo(0.8, 1e-9));
      final r = dragEdge(box, CropEdge.right, -5);
      expect(r.right, closeTo(0.2 + kMinCropSide, 1e-9));
      final t = dragEdge(box, CropEdge.top, 5);
      expect(t.top, closeTo(0.8 - kMinCropSide, 1e-9));
      final b = dragEdge(box, CropEdge.bottom, -5);
      expect(b.bottom, closeTo(0.2 + kMinCropSide, 1e-9));
    });

    test('dragEdge with a ratio keeps the shape, centred across', () {
      final b = dragEdge(
        kFullCrop,
        CropEdge.right,
        -0.4,
        ratio: 1,
        photoAspect: 1,
      );
      expect(b.left, 0);
      expect(b.right - b.left, closeTo(0.6, 1e-9));
      expect(b.bottom - b.top, closeTo(0.6, 1e-9));
      expect(b.top, closeTo(0.2, 1e-9));
      expect(b.bottom, closeTo(0.8, 1e-9));
    });

    test('dragEdge: extreme drags stay inside, the ratio holds', () {
      const boxes = [
        (left: 0.2, top: 0.2, right: 0.8, bottom: 0.8),
        (left: 0.0, top: 0.0, right: 0.3, bottom: 0.3),
        (left: 0.6, top: 0.7, right: 1.0, bottom: 1.0),
      ];
      for (final box in boxes) {
        for (final edge in CropEdge.values) {
          for (final d in [-3.0, -0.3, 0.0, 0.3, 3.0]) {
            _expectInside(dragEdge(box, edge, d));
            final locked = dragEdge(
              box,
              edge,
              d,
              ratio: 16 / 9,
              photoAspect: 4 / 3,
            );
            _expectInside(locked);
            expect(
              (locked.right - locked.left) *
                  4 /
                  ((locked.bottom - locked.top) * 3),
              closeTo(16 / 9, 1e-9),
              reason: '$box $edge $d',
            );
          }
        }
      }
    });

    test('rotatedLeft() turns anticlockwise and starts the crop over', () {
      expect(const PhotoEdit(quarterTurns: 0).rotatedLeft().quarterTurns, 3);
      var e = const PhotoEdit(quarterTurns: 1, left: 0.1, right: 0.9);
      final next = e.rotatedLeft();
      expect(next.quarterTurns, 0);
      expect(next.hasCrop, isFalse);
      e = PhotoEdit.none;
      for (var i = 0; i < 4; i++) {
        e = e.rotatedLeft();
      }
      expect(e.quarterTurns, 0);
      expect(PhotoEdit.none.isIdentity, isTrue);
      expect(const PhotoEdit(quarterTurns: 1).isIdentity, isFalse);
    });

    test('rotatedLeft() carries stickers to the turned photo', () {
      final e = PhotoEdit.none.withLook(
        stickers: [
          (shape: StickerShape.star, x: 0.9, y: 0.1, size: 0.2, angle: 0),
        ],
      );
      final s = e.rotatedLeft().stickers.single;
      expect(s.x, closeTo(0.1, 1e-9));
      expect(s.y, closeTo(0.1, 1e-9));
      expect(s.angle, closeTo(-math.pi / 2, 1e-9));
      expect(s.size, 0.2);
    });

    test('rotatedLeft() maps layers and keeps style and intensity', () {
      final e = PhotoEdit.none.withLook(
        layers: const [TextLayer('a', x: 0.9, y: 0.1)],
        redactStyle: RedactStyle.box,
        filterIntensity: 0.5,
      );
      final next = e.rotatedLeft();
      final t = next.layers.single as TextLayer;
      expect(t.x, closeTo(0.1, 1e-9));
      expect(t.y, closeTo(0.1, 1e-9));
      expect(t.angle, closeTo(-math.pi / 2, 1e-9));
      expect(next.redactStyle, RedactStyle.box);
      expect(next.filterIntensity, 0.5);
    });
  });

  test('rotatedLeft() under a collage is a no-op returning this', () {
    final e = PhotoEdit(
      quarterTurns: 1,
      layers: [
        const RedactBox(0.4, 0.4, 0.6, 0.6, cell: 0),
        CollageLayer(layout: CollageLayout.grid, images: [Uint8List(1)]),
      ],
    );
    expect(identical(e.rotatedLeft(), e), isTrue);
  });

  group('layers, redact style and filter intensity', () {
    test('defaults', () {
      expect(PhotoEdit.none.layers, isEmpty);
      expect(PhotoEdit.none.redactStyle, RedactStyle.blur);
      expect(PhotoEdit.none.filterIntensity, 1);
    });

    test('take part in equality and hashCode', () {
      expect(const PhotoEdit(filterIntensity: 0.5), isNot(PhotoEdit.none));
      expect(
        const PhotoEdit(redactStyle: RedactStyle.box),
        isNot(PhotoEdit.none),
      );
      expect(const PhotoEdit(layers: [TextLayer('a')]), isNot(PhotoEdit.none));
      const a = PhotoEdit(
        layers: [TextLayer('a')],
        redactStyle: RedactStyle.box,
        filterIntensity: 0.5,
      );
      const b = PhotoEdit(
        layers: [TextLayer('a')],
        redactStyle: RedactStyle.box,
        filterIntensity: 0.5,
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });

    test('withLook keeps them when not passed', () {
      final e = PhotoEdit.none.withLook(
        layers: const [TextLayer('a')],
        redactStyle: RedactStyle.box,
        filterIntensity: 0.25,
      );
      final kept = e.withLook(filter: PhotoFilter.warm, box: kFullCrop);
      expect(kept.layers, const [TextLayer('a')]);
      expect(kept.redactStyle, RedactStyle.box);
      expect(kept.filterIntensity, 0.25);
      expect(
        () => kept.layers.add(const TextLayer('b')),
        throwsUnsupportedError,
      );
    });

    test('withLook clamps the intensity to 0..1 and makes NaN 1', () {
      expect(PhotoEdit.none.withLook(filterIntensity: 2).filterIntensity, 1);
      expect(PhotoEdit.none.withLook(filterIntensity: -1).filterIntensity, 0);
      final nan = PhotoEdit.none.withLook(filterIntensity: double.nan);
      expect(nan.filterIntensity, 1);
      expect(nan, PhotoEdit.none);
    });

    test('layers do not change what is processed', () {
      const e = PhotoEdit(layers: [TextLayer('a')]);
      expect(e.hasLook, isFalse);
      expect(e.isIdentity, isTrue);
    });
  });

  group('package:image path (isolate processor core)', () {
    test('the filter handles 16-bit RGB photo inputs', () {
      final image = img.Image(width: 48, height: 32, format: img.Format.uint16);
      for (final pixel in image) {
        pixel.setRgb(32768, 32768, 32768);
      }
      final output = processImageSync(
        img.encodePng(image),
        ImagePurpose.post,
        edit: const PhotoEdit(filter: PhotoFilter.bw),
      );
      final gray = img.decodeJpg(output.fullBytes)!.getPixel(24, 16);
      expect(gray.r, closeTo(128, 4));
      expect(gray.b, closeTo(128, 4));
    });

    test('the filter intensity reaches the exported pixels', () {
      img.Pixel redAt(double intensity) => img
          .decodeJpg(
            processImageSync(
              _redBlue(40, 20),
              ImagePurpose.post,
              edit: PhotoEdit(
                filter: PhotoFilter.bw,
                filterIntensity: intensity,
              ),
            ).fullBytes,
          )!
          .getPixel(5, 10);
      expect(_isRed(redAt(0)), isTrue);
      final gray = redAt(1);
      expect(gray.r, closeTo(gray.b, 3));
    });

    test('the filter, sticker and markup reach the exported pixels', () {
      final layer = img.Image(width: 100, height: 60, numChannels: 4);
      img.fillRect(
        layer,
        x1: 7,
        y1: 7,
        x2: 26,
        y2: 27,
        color: img.ColorRgba8(0, 0, 0, 255),
      );
      final edit = PhotoEdit.none.withLook(
        filter: PhotoFilter.bw,
        stickers: [
          (shape: StickerShape.star, x: 0.75, y: 0.5, size: 0.5, angle: 0),
        ],
        markup: (png: img.encodePng(layer), quarterTurns: 0),
      );
      final output = processImageSync(
        _redBlue(100, 60),
        ImagePurpose.post,
        edit: edit.rotatedLeft(),
      );
      for (final bytes in [output.fullBytes, output.thumbBytes]) {
        final image = img.decodeJpg(bytes)!;
        expect((image.width, image.height), (60, 100));
        final redacted = image.getPixel(16, 82);
        expect(redacted.r, lessThan(10));
        final filtered = image.getPixel(45, 60);
        expect(filtered.r, closeTo(filtered.b, 3));
        final sticker = image.getPixel(30, 25);
        expect(sticker.r, greaterThan(220));
        expect(sticker.b, lessThan(120));
      }
    });

    test('rotate 90 turns clockwise and declares the rotated size', () {
      final out = processImageSync(
        _redBlue(40, 20),
        ImagePurpose.post,
        edit: const PhotoEdit(quarterTurns: 1),
      );
      expect((out.width, out.height), (20, 40));
      expect(jpegDims(out.fullBytes), (width: 20, height: 40));
      final decoded = img.decodeJpg(out.fullBytes)!;
      // Left half (red) goes to the top.
      expect(_isRed(decoded.getPixel(10, 5)), isTrue);
      expect(_isBlue(decoded.getPixel(10, 35)), isTrue);
    });

    test('crop is taken from the rotated photo; dims match the JPEG', () {
      // Rotated photo is 20 x 40 (red top half); keep its lower half.
      final out = processImageSync(
        _redBlue(40, 20),
        ImagePurpose.post,
        edit: const PhotoEdit(quarterTurns: 1, top: 0.5),
      );
      expect((out.width, out.height), (20, 20));
      expect(jpegDims(out.fullBytes), (width: 20, height: 20));
      expect(jpegDims(out.thumbBytes), (width: 20, height: 20));
      expect(_isBlue(img.decodeJpg(out.fullBytes)!.getPixel(10, 10)), isTrue);
    });

    test('presets crop to the asked shape on the encoded JPEG', () {
      for (final preset in CropPreset.values) {
        const w = 120, h = 90;
        final box = fitPreset(preset.ratio, w / h);
        final out = processImageSync(
          _redBlue(w, h),
          ImagePurpose.post,
          edit: const PhotoEdit().withBox(box),
        );
        final dims = jpegDims(out.fullBytes)!;
        expect((out.width, out.height), (dims.width, dims.height));
        final ratio = preset.ratio ?? w / h;
        expect(
          out.width / out.height,
          closeTo(ratio, 0.03),
          reason: preset.label,
        );
      }
    });

    test('an identity edit equals no edit; avatars ignore the edit', () {
      final src = _redBlue(40, 20);
      final a = processImageSync(src, ImagePurpose.post);
      final b = processImageSync(src, ImagePurpose.post, edit: PhotoEdit.none);
      expect(b.fullBytes, a.fullBytes);
      final avatar = processImageSync(
        src,
        ImagePurpose.avatar,
        edit: const PhotoEdit(quarterTurns: 1, left: 0.5),
      );
      expect((avatar.width, avatar.height), (20, 20));
    });
  });

  group('web worker path (RasterImageProcessor)', () {
    final input = fakeJpeg(4000, 3000, padding: 64);

    test(
      'crop is in the rotated frame, turns go to the worker, dims match',
      () async {
        final codec = FakeRasterCodec();
        const edit = PhotoEdit(quarterTurns: 1, top: 0.25, bottom: 0.75);
        final out = await RasterImageProcessor(codec)
            .process(input, ImagePurpose.post, edit: edit);
        // Rotated photo is 3000 x 4000; the crop is 3000 x 2000.
        expect(codec.encodes.first.crop, (
          x: 0,
          y: 1000,
          width: 3000,
          height: 2000,
        ));
        expect(codec.turns, everyElement(1));
        expect((out.width, out.height), (2048, 1365));
        // The processor itself checks the SOF of every JPEG; so does this.
        expect(jpegDims(out.fullBytes), (width: 2048, height: 1365));
        expect(jpegDims(out.thumbBytes), (width: 1080, height: 720));
        expect(codec.rgbaCalls.single, (width: 32, height: 21));
      },
    );

    test('no edit keeps the whole photo with no turns', () async {
      final codec = FakeRasterCodec();
      await RasterImageProcessor(codec).process(input, ImagePurpose.post);
      expect(codec.encodes.first.crop, (x: 0, y: 0, width: 4000, height: 3000));
      expect(codec.turns, everyElement(0));
    });

    test('both paths pick the same crop pixels for the same edit', () {
      const edit = PhotoEdit(quarterTurns: 3, left: 0.1, top: 0.2, right: 0.9);
      final rotated = rotatedSize(40, 20, edit.quarterTurns);
      final rect = editCropRect(edit, rotated.width, rotated.height);
      final out = processImageSync(
        _redBlue(40, 20),
        ImagePurpose.post,
        edit: edit,
      );
      expect((out.width, out.height), (rect.width, rect.height));
    });
  });
}
