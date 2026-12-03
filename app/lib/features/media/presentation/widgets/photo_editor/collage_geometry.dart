import 'dart:math' as math;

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

/// How the edited photo sits in cell 1 of a collage, in fractions of the
/// canvas (the photo's own rotated size): a photo point `p` is drawn at
/// `centre + (p - 0.5) * scale`. The scale is the same on both axes, so
/// lengths that are fractions of the shorter side scale by it too.
@immutable
class CollageFit {
  const CollageFit._(this.centre, this.scale, this.cell);

  /// From the same cover math [LayerPainter] draws cell 1 with.
  factory CollageFit.of(CollageLayout layout, Size size) {
    final cell = collageCells(layout, size).first;
    final drawn = coverRect(cell, size);
    Offset fraction(Offset p) => Offset(p.dx / size.width, p.dy / size.height);
    return CollageFit._(
      fraction(drawn.center),
      drawn.width / size.width,
      Rect.fromPoints(fraction(cell.topLeft), fraction(cell.bottomRight)),
    );
  }

  final Offset centre;
  final double scale;

  /// Cell 1, in canvas fractions.
  final Rect cell;

  LayerPoint toCanvas(LayerPoint p) =>
      (x: centre.dx + (p.x - 0.5) * scale, y: centre.dy + (p.y - 0.5) * scale);

  LayerPoint toPhoto(LayerPoint q) =>
      (x: (q.x - centre.dx) / scale + 0.5, y: (q.y - centre.dy) / scale + 0.5);
}

/// [layers] (any [CollageLayer] left out) moved so they stay on the same
/// photo content when the photo goes into cell 1 of [to]: from cell 1 of
/// [from], or from the whole canvas when [from] is null. The map always
/// goes old cell → photo → new cell, so changing layouts never drifts; the
/// same layout leaves the layers exactly as they are.
///
/// Points and centres move; widths and sizes (fractions of the shorter
/// side) scale with the photo. A [TextLayer]'s `size` scales and its `scale`
/// (the user's pinch) is kept. A [RedactBox] is cut to cell 1 and dropped
/// when nothing of it shows there; strokes are kept whole.
List<EditLayer> pinLayersToCollage(
  List<EditLayer> layers, {
  required Size size,
  CollageLayout? from,
  required CollageLayout to,
}) {
  final kept = layers.where((l) => l is! CollageLayer);
  if (from == to) return kept.toList();
  final back = from == null ? null : CollageFit.of(from, size);
  final into = CollageFit.of(to, size);
  return [
    for (final layer in kept)
      ?_moved(
        back == null ? layer : _moved(layer, back.toPhoto, 1 / back.scale),
        into.toCanvas,
        into.scale,
        clip: into.cell,
      ),
  ];
}

/// [layer] with every point through [at] and every length times [k]; a
/// [RedactBox] cut to [clip], or null when nothing of it is left.
EditLayer? _moved(
  EditLayer? layer,
  LayerPoint Function(LayerPoint) at,
  double k, {
  Rect? clip,
}) {
  List<LayerPoint> all(List<LayerPoint> points) =>
      List.unmodifiable(points.map(at));
  switch (layer) {
    case null || CollageLayer():
      return null;
    case RedactBox(:final left, :final top, :final right, :final bottom):
      final a = at((x: left, y: top));
      final b = at((x: right, y: bottom));
      var box = Rect.fromLTRB(a.x, a.y, b.x, b.y);
      if (clip != null) box = box.intersect(clip);
      if (box.width <= 0 || box.height <= 0) return null;
      return RedactBox(box.left, box.top, box.right, box.bottom);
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
  }
}
