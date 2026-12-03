import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../domain/edit_layer.dart';

/// The cells of [layout] over [size], separated by gutters of 0.009 of the
/// shorter side.
List<Rect> collageCells(CollageLayout layout, Size size) {
  final gutter = 0.009 * size.shortestSide;
  List<Rect> split(Rect r, int n, {required bool across}) {
    final along = ((across ? r.width : r.height) - gutter * (n - 1)) / n;
    return [
      for (var i = 0; i < n; i++)
        across
            ? Rect.fromLTWH(
                r.left + i * (along + gutter),
                r.top,
                along,
                r.height,
              )
            : Rect.fromLTWH(
                r.left,
                r.top + i * (along + gutter),
                r.width,
                along,
              ),
    ];
  }

  final all = Offset.zero & size;
  return switch (layout) {
    CollageLayout.sideBySide => split(all, 2, across: true),
    CollageLayout.stacked => split(all, 2, across: false),
    CollageLayout.tallBesideTwo => () {
      final halves = split(all, 2, across: true);
      return [halves[0], ...split(halves[1], 2, across: false)];
    }(),
    CollageLayout.threeColumns => split(all, 3, across: true),
    CollageLayout.grid => [
      for (final row in split(all, 2, across: false))
        ...split(row, 2, across: true),
    ],
  };
}

/// Where an [image]-sized picture is drawn to cover [cell]: centred on it
/// and scaled to fill it (the overflow is clipped by the cell).
Rect coverRect(Rect cell, Size image) {
  final cover = math.max(cell.width / image.width, cell.height / image.height);
  return Rect.fromCenter(
    center: cell.center,
    width: image.width * cover,
    height: image.height * cover,
  );
}

/// How a picture sits in one collage cell, drawn by [coverRect]: a point of
/// the picture (fractions of it) and the canvas fraction it is drawn at.
@immutable
class CollageFit {
  const CollageFit._(this._drawn, this.cell, this.scale);

  /// An [image]-sized picture covering [cell] (canvas pixels) on a [canvas].
  factory CollageFit.cover(Rect cell, Size image, Size canvas) {
    final drawn = coverRect(cell, image);
    Rect fractions(Rect r) => Rect.fromLTRB(
      r.left / canvas.width,
      r.top / canvas.height,
      r.right / canvas.width,
      r.bottom / canvas.height,
    );
    return CollageFit._(
      fractions(drawn),
      fractions(cell),
      drawn.width / image.width,
    );
  }

  /// The edited photo (the canvas's own [size]) in cell 1 of [layout].
  factory CollageFit.of(CollageLayout layout, Size size) =>
      CollageFit.cover(collageCells(layout, size).first, size, size);

  /// The whole picture as drawn, in canvas fractions (it overflows [cell]).
  final Rect _drawn;

  /// The cell, in canvas fractions.
  final Rect cell;

  /// Canvas pixels per picture pixel: lengths drawn on the picture scale by
  /// it.
  final double scale;

  /// The centre of the picture as drawn, in canvas fractions.
  Offset get centre => _drawn.center;

  LayerPoint toCanvas(LayerPoint p) => (
    x: _drawn.left + p.x * _drawn.width,
    y: _drawn.top + p.y * _drawn.height,
  );

  LayerPoint toImage(LayerPoint q) => (
    x: (q.x - _drawn.left) / _drawn.width,
    y: (q.y - _drawn.top) / _drawn.height,
  );
}

/// [layers] (any [CollageLayer] left out) moved so each stays on the same
/// picture content when the collage becomes [to] with [images] in cells
/// 2..n (null for an empty cell).
///
/// Which picture a layer is on is recorded in its [EditLayer.cell], and
/// only here: 0 for the photo, k for the k-th image of [from]. Without
/// [from] (no collage yet) everything is on the photo: it goes into cell 1
/// with cell 0. With [from], a layer's own cell wins over where it lies,
/// since a layer on the photo can lie in another cell's rect (on the part
/// of the photo cell 1's cover crop cuts away). A layer with no cell was
/// made, or moved by hand, while [from] showed, over what its cells showed:
/// a [RedactBox] is cut into its part over each cell of [from] (a part only
/// over a gutter hid nothing and goes), and a [PixelateStroke] is copied
/// onto each cell its painted bounds overlap, so a redaction across a cell
/// border keeps hiding both sides. A stroke, text or photo (decorative)
/// belongs to the cell its anchor is in, or the nearest one (the centroid
/// of a stroke's points, a text's or photo's centre).
///
/// A layer on the photo follows it into the new cell 1; one on an added
/// image follows that image (by identity in [images]) into its new cell.
/// It is dropped with its image when [to] has no room for it, when the
/// image is no longer in [images], when its cell is past [from]'s images,
/// or when [imageSize] does not know the image's size; it is never moved
/// as if it were on the photo. Every layer it moves carries its cell.
///
/// Each move goes old cell → picture → new cell, so changing layouts never
/// drifts. The same layout with the same images returns the layers
/// untouched (the same instances, a null cell included: it can still be
/// inferred, as nothing moved). Points and centres move; widths and
/// sizes (fractions of the shorter side) scale with the picture. A
/// [TextLayer]'s `size` scales and its `scale` (the user's pinch) is kept.
/// A layer with a recorded cell is never cut: a [RedactBox] or a stroke may
/// spill over a neighbouring cell, but it stays on the picture it hides, so
/// a layout that shows more of that picture still finds every redaction
/// whole. Only a [RedactBox] with no cell is split, once, into its part
/// over each cell (above); each part then records its cell. A text or photo
/// that the user moves, pinches or turns loses its cell, and is placed
/// again by where it lies.
List<EditLayer> pinLayersToCollage(
  List<EditLayer> layers, {
  required Size size,
  CollageLayer? from,
  required CollageLayout to,
  List<Uint8List?> images = const [],
  Size? Function(Uint8List image)? imageSize,
}) {
  final kept = layers.where((l) => l is! CollageLayer).toList();
  final newCells = collageCells(to, size);
  if (from == null) {
    final into = CollageFit.cover(newCells.first, size, size);
    return [
      for (final l in kept) _moved(l, into.toCanvas, into.scale).withCell(0),
    ];
  }
  if (from.layout == to && _same(from.images, images)) return kept;
  final oldCells = collageCells(from.layout, size);
  // The fits of each old cell's picture, there and in the new layout.
  final fits = <int, (CollageFit, CollageFit)?>{};
  (CollageFit, CollageFit)? fitsOf(int cell) => fits.putIfAbsent(cell, () {
    if (cell == 0) {
      return (
        CollageFit.cover(oldCells.first, size, size),
        CollageFit.cover(newCells.first, size, size),
      );
    }
    if (cell < 0 || cell > from.images.length || cell >= oldCells.length) {
      return null;
    }
    final image = from.images[cell - 1];
    final at = images.indexWhere((i) => identical(i, image));
    final pixels = imageSize?.call(image);
    if (at < 0 || at + 1 >= newCells.length || pixels == null) return null;
    return (
      CollageFit.cover(oldCells[cell], pixels, size),
      CollageFit.cover(newCells[at + 1], pixels, size),
    );
  });
  return [
    for (final layer in kept)
      for (final (piece, cell) in _owned(layer, oldCells, size))
        if (fitsOf(cell) case (final old, final into))
          _moved(
            _moved(piece, old.toImage, 1 / old.scale),
            into.toCanvas,
            into.scale,
          ).withCell(cell),
  ];
}

/// [layer], or its pieces, each with the cell of the old pixel [cells] it
/// is on. A recorded cell wins and is never split. A [layer] with none was
/// drawn while only the cells' visible content showed, so it is placed by
/// what it covered there:
/// - a [RedactBox] is cut into its part over each cell (parts only over a
///   gutter or off every cell hid nothing and go);
/// - a [PixelateStroke] is copied onto every cell its painted bounds
///   overlap (covering too much is safe; the copies carry their cells, so
///   they never multiply later);
/// - anything else (decorative) goes with its anchor's cell.
Iterable<(EditLayer, int)> _owned(
  EditLayer layer,
  List<Rect> cells,
  Size size,
) sync* {
  if (layer.cell case final cell?) {
    yield (layer, cell);
    return;
  }
  switch (layer) {
    case RedactBox(:final left, :final top, :final right, :final bottom):
      final box = Rect.fromLTRB(
        math.min(left, right) * size.width,
        math.min(top, bottom) * size.height,
        math.max(left, right) * size.width,
        math.max(top, bottom) * size.height,
      );
      for (final (i, cell) in cells.indexed) {
        if (!box.overlaps(cell)) continue;
        if (cell.left <= box.left &&
            cell.top <= box.top &&
            box.right <= cell.right &&
            box.bottom <= cell.bottom) {
          yield (layer, i);
          continue;
        }
        final part = box.intersect(cell);
        yield (
          RedactBox(
            part.left / size.width,
            part.top / size.height,
            part.right / size.width,
            part.bottom / size.height,
          ),
          i,
        );
      }
    case PixelateStroke(:final points, :final width) when points.isNotEmpty:
      var bounds = Rect.fromPoints(
        Offset(points.first.x * size.width, points.first.y * size.height),
        Offset(points.first.x * size.width, points.first.y * size.height),
      );
      for (final p in points) {
        bounds = bounds.expandToInclude(
          Rect.fromLTWH(p.x * size.width, p.y * size.height, 0, 0),
        );
      }
      bounds = bounds.inflate(width * size.shortestSide / 2);
      for (final (i, cell) in cells.indexed) {
        if (bounds.overlaps(cell)) yield (layer, i);
      }
    default:
      yield (layer, _cellOf(layer, cells, size));
  }
}

bool _same(List<Uint8List> a, List<Uint8List?> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!identical(a[i], b[i])) return false;
  }
  return true;
}

/// The index of the cell (pixel [cells] on a [size] canvas) that [layer]'s
/// anchor is in, or the nearest one when it is in a gutter or off the
/// canvas.
int _cellOf(EditLayer layer, List<Rect> cells, Size size) {
  final LayerPoint anchor = switch (layer) {
    RedactBox(:final left, :final top, :final right, :final bottom) => (
      x: (left + right) / 2,
      y: (top + bottom) / 2,
    ),
    StrokeLayer(:final points) ||
    PixelateStroke(:final points) => _centroid(points),
    TextLayer(:final x, :final y) ||
    PhotoLayer(:final x, :final y) => (x: x, y: y),
    CollageLayer() => (x: 0.5, y: 0.5),
  };
  final point = Offset(anchor.x * size.width, anchor.y * size.height);
  var best = 0;
  var nearest = double.infinity;
  for (final (i, cell) in cells.indexed) {
    final dx = math.max(
      0.0,
      math.max(cell.left - point.dx, point.dx - cell.right),
    );
    final dy = math.max(
      0.0,
      math.max(cell.top - point.dy, point.dy - cell.bottom),
    );
    final distance = dx * dx + dy * dy;
    if (distance < nearest) {
      nearest = distance;
      best = i;
    }
  }
  return best;
}

LayerPoint _centroid(List<LayerPoint> points) {
  if (points.isEmpty) return (x: 0.5, y: 0.5);
  var x = 0.0;
  var y = 0.0;
  for (final p in points) {
    x += p.x;
    y += p.y;
  }
  return (x: x / points.length, y: y / points.length);
}

/// [layer] with every point through [at] and every length times [k].
EditLayer _moved(
  EditLayer layer,
  LayerPoint Function(LayerPoint) at,
  double k,
) {
  List<LayerPoint> all(List<LayerPoint> points) =>
      List.unmodifiable(points.map(at));
  switch (layer) {
    case RedactBox(:final left, :final top, :final right, :final bottom):
      final a = at((x: left, y: top));
      final b = at((x: right, y: bottom));
      return RedactBox(a.x, a.y, b.x, b.y);
    case StrokeLayer s:
      return StrokeLayer(
        points: all(s.points),
        color: s.color,
        width: s.width * k,
        erase: s.erase,
      );
    case PixelateStroke s:
      return PixelateStroke(points: all(s.points), width: s.width * k);
    case TextLayer t:
      final p = at((x: t.x, y: t.y));
      return t.copyWith(x: p.x, y: p.y, size: t.size * k);
    case PhotoLayer l:
      final p = at((x: l.x, y: l.y));
      return l.copyWith(x: p.x, y: p.y, size: l.size * k);
    // Left out by [pinLayersToCollage]; a collage fills the canvas anyway.
    case CollageLayer():
      return layer;
  }
}
