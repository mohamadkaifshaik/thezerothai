import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/collage_geometry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// A 4:3 canvas, as the 80 x 60 test photo.
const _size = Size(80, 60);

/// Three added images, 2:1, 1:2 and square.
final _a = Uint8List(1);
final _b = Uint8List(1);
final _c = Uint8List(1);
final _sizes = {
  _a: const Size(100, 50),
  _b: const Size(50, 100),
  _c: const Size(64, 64),
};
Size? _sizeOf(Uint8List image) =>
    _sizes.entries.where((e) => identical(e.key, image)).firstOrNull?.value;

/// The images [layout] holds, from the start of a, b, c.
List<Uint8List> _imagesFor(CollageLayout layout) =>
    [_a, _b, _c].take(layout.cells - 1).toList();

CollageLayer _collage(CollageLayout layout) =>
    CollageLayer(layout: layout, images: _imagesFor(layout));

/// [layers] in a collage of [from] (none when null) moved to [to], holding
/// its share of a, b, c.
List<EditLayer> _pin(
  List<EditLayer> layers,
  CollageLayout? from,
  CollageLayout to,
) => pinLayersToCollage(
  layers,
  size: _size,
  from: from == null ? null : _collage(from),
  to: to,
  images: _imagesFor(to),
  imageSize: _sizeOf,
);

/// Added image [index] (0 for a) covering its cell in [layout].
CollageFit _imageFit(CollageLayout layout, int index) => CollageFit.cover(
  collageCells(layout, _size)[index + 1],
  _sizeOf(_imagesFor(CollageLayout.grid)[index])!,
  _size,
);

void main() {
  Matcher near(double v) => moreOrLessEquals(v, epsilon: 1e-6);

  void expectBox(EditLayer actual, RedactBox expected) {
    final box = actual as RedactBox;
    expect(box.left, near(expected.left));
    expect(box.top, near(expected.top));
    expect(box.right, near(expected.right));
    expect(box.bottom, near(expected.bottom));
  }

  /// [box] (fractions of a picture) where [fit] draws it.
  RedactBox drawn(CollageFit fit, RedactBox box) {
    final a = fit.toCanvas((x: box.left, y: box.top));
    final b = fit.toCanvas((x: box.right, y: box.bottom));
    return RedactBox(a.x, a.y, b.x, b.y);
  }

  /// [box] (canvas fractions) on the picture [fit] draws.
  RedactBox onImage(CollageFit fit, RedactBox box) {
    final a = fit.toImage((x: box.left, y: box.top));
    final b = fit.toImage((x: box.right, y: box.bottom));
    return RedactBox(a.x, a.y, b.x, b.y);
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
      final back = fit.toImage(p);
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

    test('an added 100 x 50 image covers cell 2 of side by side', () {
      // Worked by hand: cell 2 is (80 - g) / 2 wide, 60 high, from x
      // (80 + g) / 2; 60 / 50 is the larger ratio, so the image is drawn
      // 120 x 60 about the cell's centre.
      const g = 0.009 * 60;
      const w = (80 - g) / 2;
      const left = (80 + g) / 2;
      final fit = CollageFit.cover(
        collageCells(CollageLayout.sideBySide, _size)[1],
        const Size(100, 50),
        _size,
      );
      expect(fit.scale, near(60 / 50));
      expect(fit.centre.dx, near((left + w / 2) / 80));
      expect(fit.centre.dy, near(0.5));
      final p = fit.toCanvas((x: 0.25, y: 0.75));
      expect(p.x, near((left + w / 2 - 60 + 0.25 * 120) / 80));
      expect(p.y, near(0.75));
    });
  });

  group('pinLayersToCollage', () {
    test('a box on the photo moves with it into cell 1, whole', () {
      final fit = CollageFit.of(CollageLayout.sideBySide, _size);
      const centre = RedactBox(0.45, 0.45, 0.55, 0.55);
      final out = _pin(const [centre], null, CollageLayout.sideBySide);
      expectBox(out.single, drawn(fit, centre));
      final box = out.single as RedactBox;
      expect(
        fit.cell.contains(
          Offset((box.left + box.right) / 2, (box.top + box.bottom) / 2),
        ),
        isTrue,
      );

      // Half over the cut-away left edge: never trimmed to the cell.
      const edge = RedactBox(0.2, 0.4, 0.3, 0.6);
      final out2 = _pin(const [edge], null, CollageLayout.sideBySide);
      expectBox(out2.single, drawn(fit, edge));
      expect((out2.single as RedactBox).left, lessThan(fit.cell.left));
    });

    test('a box only on the cut-away part is kept, and comes back', () {
      const hidden = RedactBox(0.02, 0.4, 0.1, 0.6);
      final side = _pin(const [hidden], null, CollageLayout.sideBySide);
      expectBox(
        side.single,
        drawn(CollageFit.of(CollageLayout.sideBySide, _size), hidden),
      );
      final stacked = _pin(
        side,
        CollageLayout.sideBySide,
        CollageLayout.stacked,
      );
      final back = _pin(
        stacked,
        CollageLayout.stacked,
        CollageLayout.sideBySide,
      );
      expectBox(back.single, side.single as RedactBox);
    });

    test('strokes, texts and photos move; widths and sizes scale', () {
      final fit = CollageFit.of(CollageLayout.grid, _size);
      final k = fit.scale;
      expect(k, lessThan(0.6));
      final bytes = Uint8List(1);
      final out = _pin(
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
        null,
        CollageLayout.grid,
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

    test('photo layers: layout changes go back through it, never drift', () {
      const original = [RedactBox(0.45, 0.42, 0.55, 0.58)];
      final side = _pin(original, null, CollageLayout.sideBySide);
      final stacked = _pin(
        side,
        CollageLayout.sideBySide,
        CollageLayout.stacked,
      );
      expectBox(
        stacked.single,
        _pin(original, null, CollageLayout.stacked).single as RedactBox,
      );
      var layers = stacked;
      var from = CollageLayout.stacked;
      for (final to in [
        CollageLayout.grid,
        CollageLayout.threeColumns,
        CollageLayout.tallBesideTwo,
        CollageLayout.sideBySide,
      ]) {
        layers = _pin(layers, from, to);
        from = to;
      }
      expectBox(layers.single, side.single as RedactBox);
    });

    test('a box on an added image follows it into its new cell', () {
      // Over the middle of image a in cell 2 of side by side.
      final sideFit = _imageFit(CollageLayout.sideBySide, 0);
      const onA = RedactBox(0.4, 0.4, 0.6, 0.6);
      final box = drawn(sideFit, onA);
      final stacked = _pin(
        [box],
        CollageLayout.sideBySide,
        CollageLayout.stacked,
      );
      final stackedFit = _imageFit(CollageLayout.stacked, 0);
      expectBox(stacked.single, drawn(stackedFit, onA));
      expectBox(onImage(stackedFit, stacked.single as RedactBox), onA);
      expect(
        stackedFit.cell.contains(
          Offset(
            ((stacked.single as RedactBox).left +
                    (stacked.single as RedactBox).right) /
                2,
            ((stacked.single as RedactBox).top +
                    (stacked.single as RedactBox).bottom) /
                2,
          ),
        ),
        isTrue,
      );
      // A → B → A gives back where A had it.
      final back = _pin(
        stacked,
        CollageLayout.stacked,
        CollageLayout.sideBySide,
      );
      expectBox(back.single, box);
    });

    test('a stroke on an added image scales with that image', () {
      final gridFit = _imageFit(CollageLayout.grid, 1);
      final threeFit = _imageFit(CollageLayout.threeColumns, 1);
      final points = [
        gridFit.toCanvas((x: 0.3, y: 0.5)),
        gridFit.toCanvas((x: 0.7, y: 0.5)),
      ];
      final out = _pin(
        [PixelateStroke(points: points, width: 0.05)],
        CollageLayout.grid,
        CollageLayout.threeColumns,
      );
      final stroke = out.single as PixelateStroke;
      final p = threeFit.toCanvas((x: 0.3, y: 0.5));
      expect(stroke.points.first.x, near(p.x));
      expect(stroke.points.first.y, near(p.y));
      expect(stroke.width, near(0.05 * threeFit.scale / gridFit.scale));
    });

    test('a layout without room for an image drops the layers on it', () {
      final grid = collageCells(CollageLayout.grid, _size);
      RedactBox boxIn(Rect cell) {
        final c = Offset(
          cell.center.dx / _size.width,
          cell.center.dy / _size.height,
        );
        return RedactBox(c.dx - 0.02, c.dy - 0.02, c.dx + 0.02, c.dy + 0.02);
      }

      final onPhoto = boxIn(grid[0]);
      final onA = boxIn(grid[1]);
      final onB = boxIn(grid[2]);
      final onC = boxIn(grid[3]);
      final out = _pin(
        [onPhoto, onA, onB, onC],
        CollageLayout.grid,
        CollageLayout.sideBySide,
      );
      expect(out, hasLength(2));
      final photo = CollageFit.of(CollageLayout.grid, _size);
      expectBox(
        out[0],
        drawn(
          CollageFit.of(CollageLayout.sideBySide, _size),
          onImage(photo, onPhoto),
        ),
      );
      expectBox(
        out[1],
        drawn(
          _imageFit(CollageLayout.sideBySide, 0),
          onImage(_imageFit(CollageLayout.grid, 0), onA),
        ),
      );
    });

    test('a decorative layer in a gutter goes with the nearest cell', () {
      final cells = collageCells(CollageLayout.sideBySide, _size);
      // Just right of the gutter's middle: nearer cell 2 (image a).
      final gutterMiddle = (cells[0].right + cells[1].left) / 2 / _size.width;
      final text = TextLayer('hi', x: gutterMiddle + 0.001, y: 0.5);
      final out = _pin([text], CollageLayout.sideBySide, CollageLayout.stacked);
      final at = _imageFit(CollageLayout.stacked, 0).toCanvas(
        _imageFit(CollageLayout.sideBySide, 0).toImage((x: text.x, y: text.y)),
      );
      final moved = out.single as TextLayer;
      expect(moved.x, near(at.x));
      expect(moved.y, near(at.y));
      expect(moved.cell, 1);
    });

    test('a box drawn only over a gutter hid nothing and goes', () {
      final cells = collageCells(CollageLayout.sideBySide, _size);
      final l = cells[0].right / _size.width;
      final r = cells[1].left / _size.width;
      final box = RedactBox(l, 0.4, r, 0.6);
      expect(
        _pin([box], CollageLayout.sideBySide, CollageLayout.stacked),
        isEmpty,
      );
    });

    test(
      'a box across a cell border is cut per cell; both sides stay hidden',
      () {
        // Drawn after side by side, over the photo and image a.
        const box = RedactBox(0.45, 0.4, 0.75, 0.6);
        final cells = collageCells(CollageLayout.sideBySide, _size);
        RedactBox part(Rect cell) {
          final r = Rect.fromLTRB(
            box.left * _size.width,
            box.top * _size.height,
            box.right * _size.width,
            box.bottom * _size.height,
          ).intersect(cell);
          return RedactBox(
            r.left / _size.width,
            r.top / _size.height,
            r.right / _size.width,
            r.bottom / _size.height,
          );
        }

        final out = _pin(
          const [box],
          CollageLayout.sideBySide,
          CollageLayout.stacked,
        );
        expect(out, hasLength(2));
        expect([for (final l in out) l.cell], [0, 1]);
        // The photo strip it covered (x 0.45 to cell 1's edge) is still
        // covered, on the photo, in stacked.
        final photoSide = CollageFit.of(CollageLayout.sideBySide, _size);
        final photoStacked = CollageFit.of(CollageLayout.stacked, _size);
        expectBox(
          onImage(photoStacked, out[0] as RedactBox),
          onImage(photoSide, part(cells[0])),
        );
        expect(
          onImage(photoSide, part(cells[0])).left,
          near(photoSide.toImage((x: 0.45, y: 0)).x),
        );
        // And so is the part of image a it covered.
        expectBox(
          onImage(_imageFit(CollageLayout.stacked, 0), out[1] as RedactBox),
          onImage(_imageFit(CollageLayout.sideBySide, 0), part(cells[1])),
        );
        // Recorded cells: a second change neither splits nor drops them.
        final grid = _pin(out, CollageLayout.stacked, CollageLayout.grid);
        expect([for (final l in grid) l.cell], [0, 1]);
      },
    );

    test('a box inside one cell is not split', () {
      const box = RedactBox(0.1, 0.4, 0.2, 0.6);
      final out = _pin(
        const [box],
        CollageLayout.sideBySide,
        CollageLayout.stacked,
      );
      expect(out.single.cell, 0);
      expectBox(
        out.single,
        drawn(
          CollageFit.of(CollageLayout.stacked, _size),
          onImage(CollageFit.of(CollageLayout.sideBySide, _size), box),
        ),
      );
    });

    test('a pixelate stroke across a border is copied onto both cells', () {
      const stroke = PixelateStroke(
        points: [(x: 0.45, y: 0.5), (x: 0.55, y: 0.5)],
        width: 0.02,
      );
      final out = _pin(
        const [stroke],
        CollageLayout.sideBySide,
        CollageLayout.stacked,
      );
      expect([for (final l in out) l.cell], [0, 1]);
      final photo = out[0] as PixelateStroke;
      final at = CollageFit.of(CollageLayout.stacked, _size).toCanvas(
        CollageFit.of(
          CollageLayout.sideBySide,
          _size,
        ).toImage(stroke.points[0]),
      );
      expect(photo.points[0].x, near(at.x));
      expect(photo.points[0].y, near(at.y));
      final onA = out[1] as PixelateStroke;
      final atA = _imageFit(CollageLayout.stacked, 0).toCanvas(
        _imageFit(CollageLayout.sideBySide, 0).toImage(stroke.points[0]),
      );
      expect(onA.points[0].x, near(atA.x));
      expect(onA.points[0].y, near(atA.y));
      // The copies carry their cells: the next change keeps exactly two.
      final again = _pin(out, CollageLayout.stacked, CollageLayout.grid);
      expect([for (final l in again) l.cell], [0, 1]);
    });

    test('a layer on an image of unknown size is dropped, never moved', () {
      final box = drawn(
        _imageFit(CollageLayout.sideBySide, 0),
        const RedactBox(0.4, 0.4, 0.6, 0.6),
      );
      final out = pinLayersToCollage(
        [box],
        size: _size,
        from: _collage(CollageLayout.sideBySide),
        to: CollageLayout.stacked,
        images: _imagesFor(CollageLayout.stacked),
        imageSize: (_) => null,
      );
      expect(out, isEmpty);
    });

    test('the same layout and images leave the layers as they are', () {
      const box = RedactBox(0.1, 0.1, 0.2, 0.2);
      final out = _pin(const [box], CollageLayout.grid, CollageLayout.grid);
      expect(identical(out.single, box), isTrue);
    });

    test('a photo box in cell 1\'s cut-away part stays on the photo', () {
      // On the photo before any collage; side by side draws it at the
      // canvas centre, inside cell 2's rect (over image a).
      const box = RedactBox(0.8, 0.4, 0.95, 0.6);
      final side = _pin(const [box], null, CollageLayout.sideBySide);
      final centreX =
          ((side.single as RedactBox).left + (side.single as RedactBox).right) /
          2 *
          _size.width;
      expect(
        collageCells(CollageLayout.sideBySide, _size)[1].left,
        lessThan(centreX),
      );
      expect(side.single.cell, 0);

      final stacked = _pin(
        side,
        CollageLayout.sideBySide,
        CollageLayout.stacked,
      );
      final direct = _pin(const [box], null, CollageLayout.stacked);
      expectBox(stacked.single, direct.single as RedactBox);
      expect(stacked.single.cell, 0);
      // Still over photo x 0.8..0.95, y 0.4..0.6 (stacked shows it all).
      expectBox(
        onImage(
          CollageFit.of(CollageLayout.stacked, _size),
          stacked.single as RedactBox,
        ),
        box,
      );
    });

    test('an explicit cell wins over where the anchor lies', () {
      final photoSide = CollageFit.of(CollageLayout.sideBySide, _size);
      // Centred at x 0.7, inside cell 2's rect, but on the photo.
      const box = RedactBox(0.65, 0.4, 0.75, 0.6, cell: 0);
      final out = _pin(
        const [box],
        CollageLayout.sideBySide,
        CollageLayout.grid,
      );
      expectBox(
        out.single,
        drawn(
          CollageFit.of(CollageLayout.grid, _size),
          onImage(photoSide, box),
        ),
      );
      expect(out.single.cell, 0);

      // The same box with no cell was drawn after the collage, on image a.
      const unowned = RedactBox(0.65, 0.4, 0.75, 0.6);
      final onA = _pin(
        const [unowned],
        CollageLayout.sideBySide,
        CollageLayout.grid,
      );
      expectBox(
        onA.single,
        drawn(
          _imageFit(CollageLayout.grid, 0),
          onImage(_imageFit(CollageLayout.sideBySide, 0), unowned),
        ),
      );
      expect(onA.single.cell, 1);
    });

    test('every layer comes out with its resolved cell', () {
      const stroke = StrokeLayer(
        points: [(x: 0.2, y: 0.5)],
        color: 0xffffffff,
        width: 0.01,
      );
      const pixels = PixelateStroke(points: [(x: 0.8, y: 0.5)], width: 0.02);
      const text = TextLayer('hi', x: 0.2, y: 0.5);
      final photo = PhotoLayer(Uint8List(1), x: 0.8, y: 0.5);
      final first = _pin(
        [stroke, pixels, text, photo],
        null,
        CollageLayout.sideBySide,
      );
      expect([for (final l in first) l.cell], [0, 0, 0, 0]);
      final again = _pin(
        [stroke, pixels, text, photo],
        CollageLayout.sideBySide,
        CollageLayout.stacked,
      );
      expect([for (final l in again) l.cell], [0, 1, 0, 1]);
    });

    test('a cell past the earlier collage\'s images is dropped', () {
      const box = RedactBox(0.1, 0.1, 0.2, 0.2, cell: 3);
      final out = _pin(
        const [box],
        CollageLayout.sideBySide,
        CollageLayout.grid,
      );
      expect(out, isEmpty);
    });
  });
}
