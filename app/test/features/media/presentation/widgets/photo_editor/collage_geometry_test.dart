import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/collage_geometry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A 4:3 canvas, as the 80 x 60 test photo.
const _size = Size(80, 60);

void main() {
  Matcher near(double v) => moreOrLessEquals(v, epsilon: 1e-6);

  void expectBox(EditLayer actual, RedactBox expected) {
    final box = actual as RedactBox;
    expect(box.left, near(expected.left));
    expect(box.top, near(expected.top));
    expect(box.right, near(expected.right));
    expect(box.bottom, near(expected.bottom));
  }

  group('CollageFit', () {
    test('a grid puts the photo, cover-scaled, in the top-left cell', () {
      // Worked by hand: gutter 0.009 * 60; cell 1 is (80 - g) / 2 by
      // (60 - g) / 2; the cover scale is the larger of its two ratios.
      const g = 0.009 * 60;
      const w = (80 - g) / 2;
      const h = (60 - g) / 2;
      final cover = math.max(w / 80, h / 60);
      final fit = CollageFit.of(CollageLayout.grid, _size);
      expect(fit.scale, near(cover));
      expect(fit.centre.dx, near(w / 2 / 80));
      expect(fit.centre.dy, near(h / 2 / 60));
      expect(fit.cell.right, near(w / 80));
      expect(fit.cell.bottom, near(h / 60));
      final p = fit.toCanvas((x: 0.7, y: 0.2));
      expect(p.x, near(w / 2 / 80 + 0.2 * cover));
      expect(p.y, near(h / 2 / 60 - 0.3 * cover));
      final back = fit.toPhoto(p);
      expect(back.x, near(0.7));
      expect(back.y, near(0.2));
    });

    test('side by side keeps the photo full height, its sides cut', () {
      final fit = CollageFit.of(CollageLayout.sideBySide, _size);
      // The cell is full height and half as wide: covering it takes scale 1.
      expect(fit.scale, near(1));
      expect(fit.cell.top, 0);
      expect(fit.cell.bottom, near(1));
    });
  });

  group('pinLayersToCollage', () {
    test('a box moves with the photo, whole', () {
      final fit = CollageFit.of(CollageLayout.sideBySide, _size);
      final out = pinLayersToCollage(
        const [RedactBox(0.45, 0.45, 0.55, 0.55)],
        size: _size,
        to: CollageLayout.sideBySide,
      );
      final a = fit.toCanvas((x: 0.45, y: 0.45));
      final b = fit.toCanvas((x: 0.55, y: 0.55));
      expectBox(out.single, RedactBox(a.x, a.y, b.x, b.y));
      final box = out.single as RedactBox;
      expect(
        fit.cell.contains(
          Offset((box.left + box.right) / 2, (box.top + box.bottom) / 2),
        ),
        isTrue,
      );

      // Half over the cut-away left edge: never trimmed to the cell.
      final edge = pinLayersToCollage(
        const [RedactBox(0.2, 0.4, 0.3, 0.6)],
        size: _size,
        to: CollageLayout.sideBySide,
      );
      final l = fit.toCanvas((x: 0.2, y: 0.4));
      final r = fit.toCanvas((x: 0.3, y: 0.6));
      expectBox(edge.single, RedactBox(l.x, l.y, r.x, r.y));
      expect((edge.single as RedactBox).left, lessThan(fit.cell.left));
    });

    test('a box only on the cut-away part is kept, and comes back', () {
      const hidden = RedactBox(0.02, 0.4, 0.1, 0.6);
      final side = pinLayersToCollage(
        const [hidden],
        size: _size,
        to: CollageLayout.sideBySide,
      );
      final fit = CollageFit.of(CollageLayout.sideBySide, _size);
      final a = fit.toCanvas((x: hidden.left, y: hidden.top));
      final b = fit.toCanvas((x: hidden.right, y: hidden.bottom));
      expectBox(side.single, RedactBox(a.x, a.y, b.x, b.y));
      // A → B → A returns it where A had it.
      final stacked = pinLayersToCollage(
        side,
        size: _size,
        from: CollageLayout.sideBySide,
        to: CollageLayout.stacked,
      );
      final back = pinLayersToCollage(
        stacked,
        size: _size,
        from: CollageLayout.stacked,
        to: CollageLayout.sideBySide,
      );
      expectBox(back.single, side.single as RedactBox);
    });

    test('strokes, texts and photos move; widths and sizes scale', () {
      final fit = CollageFit.of(CollageLayout.grid, _size);
      final k = fit.scale;
      expect(k, lessThan(0.6));
      final bytes = Uint8List(1);
      final out = pinLayersToCollage(
        [
          const StrokeLayer(
            points: [(x: 0.1, y: 0.1), (x: 0.9, y: 0.8)],
            color: 0xffff3b30,
            width: 0.02,
          ),
          const PixelateStroke(points: [(x: 0.5, y: 0.5)], width: 0.06),
          const TextLayer('hi', x: 0.3, y: 0.6, size: 0.08, scale: 1.5),
          PhotoLayer(bytes, x: 0.6, y: 0.4, size: 0.4),
          CollageLayer(layout: CollageLayout.stacked, images: [bytes]),
        ],
        size: _size,
        to: CollageLayout.grid,
      );
      expect(out, hasLength(4));
      final stroke = out[0] as StrokeLayer;
      final p0 = fit.toCanvas((x: 0.1, y: 0.1));
      final p1 = fit.toCanvas((x: 0.9, y: 0.8));
      expect(stroke.points[0].x, near(p0.x));
      expect(stroke.points[0].y, near(p0.y));
      expect(stroke.points[1].x, near(p1.x));
      expect(stroke.points[1].y, near(p1.y));
      expect(stroke.width, near(0.02 * k));
      expect(stroke.color, 0xffff3b30);
      expect((out[1] as PixelateStroke).width, near(0.06 * k));
      final text = out[2] as TextLayer;
      final t = fit.toCanvas((x: 0.3, y: 0.6));
      expect(text.x, near(t.x));
      expect(text.y, near(t.y));
      expect(text.size, near(0.08 * k));
      expect(text.scale, 1.5);
      final photo = out[3] as PhotoLayer;
      expect(photo.size, near(0.4 * k));
      expect(identical(photo.bytes, bytes), isTrue);
    });

    test('layout changes go back through the photo, so they never drift', () {
      const original = [RedactBox(0.45, 0.42, 0.55, 0.58)];
      List<EditLayer> pin(
        List<EditLayer> layers,
        CollageLayout? from,
        CollageLayout to,
      ) => pinLayersToCollage(layers, size: _size, from: from, to: to);

      final side = pin(original, null, CollageLayout.sideBySide);
      final stacked = pin(
        side,
        CollageLayout.sideBySide,
        CollageLayout.stacked,
      );
      expectBox(
        stacked.single,
        pin(original, null, CollageLayout.stacked).single as RedactBox,
      );
      var layers = stacked;
      var from = CollageLayout.stacked;
      for (final to in [
        CollageLayout.grid,
        CollageLayout.threeColumns,
        CollageLayout.tallBesideTwo,
        CollageLayout.sideBySide,
      ]) {
        layers = pin(layers, from, to);
        from = to;
      }
      expectBox(layers.single, side.single as RedactBox);
    });

    test('the same layout leaves the layers as they are', () {
      const box = RedactBox(0.1, 0.1, 0.2, 0.2);
      final out = pinLayersToCollage(
        const [box],
        size: _size,
        from: CollageLayout.grid,
        to: CollageLayout.grid,
      );
      expect(identical(out.single, box), isTrue);
    });
  });
}
