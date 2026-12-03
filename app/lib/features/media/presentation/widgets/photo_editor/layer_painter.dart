import 'dart:collection';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../domain/edit_layer.dart';
import '../../../domain/photo_edit.dart';

/// The decoded images of [PhotoLayer.bytes] and [CollageLayer.images], keyed
/// by identity (see [decodeLayerImages]).
typedef LayerImages = Map<Uint8List, ui.Image>;

/// The cells across the mosaic's short side (Blur and the blur redaction).
const double _mosaicCells = 48;

Iterable<Uint8List> _bytesOf(List<EditLayer> layers) sync* {
  for (final layer in layers) {
    switch (layer) {
      case PhotoLayer(:final bytes):
        yield bytes;
      case CollageLayer(:final images):
        yield* images;
      default:
    }
  }
}

/// The images [layers] embed, decoded. Entries of [reuse] still referenced
/// are kept as they are; the others are disposed once every decode has
/// succeeded. On failure the images decoded here are disposed and [reuse] is
/// left untouched. The caller owns the returned images.
Future<LayerImages> decodeLayerImages(
  List<EditLayer> layers, {
  LayerImages? reuse,
}) async {
  final LayerImages out = LinkedHashMap.identity();
  final decoded = <ui.Image>[];
  try {
    for (final bytes in _bytesOf(layers)) {
      if (out.containsKey(bytes)) continue;
      final kept = reuse?[bytes];
      if (kept != null) {
        out[bytes] = kept;
        continue;
      }
      final codec = await ui.instantiateImageCodec(bytes);
      try {
        final image = (await codec.getNextFrame()).image;
        decoded.add(image);
        out[bytes] = image;
      } finally {
        codec.dispose();
      }
    }
  } catch (_) {
    for (final image in decoded) {
      image.dispose();
    }
    rethrow;
  }
  if (reuse != null) {
    final inUse = out.values.toSet();
    for (final image in reuse.values) {
      if (!inUse.contains(image)) image.dispose();
    }
  }
  return out;
}

/// The rotated, filtered photo and any [CollageLayer] of [edit], scaled so the
/// short side is 48 px. [LayerPainter] draws it back blocky under Blur.
Future<ui.Image> mosaicOf(
  ui.Image photo,
  PhotoEdit edit,
  LayerImages images,
) async {
  final painter = LayerPainter(photo: photo, edit: edit, images: images);
  final size = painter.size;
  final scale = _mosaicCells / size.shortestSide;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(scale);
  painter._paintBase(canvas, size);
  final picture = recorder.endRecording();
  try {
    return await picture.toImage(
      math.max(1, (size.width * scale).round()),
      math.max(1, (size.height * scale).round()),
    );
  } finally {
    picture.dispose();
  }
}

const _white = Color(0xffffffff);
const _black = Color(0xff000000);

/// The text and pill colours of [t] in its [TextLook].
({Color text, Color? background}) resolveTextLook(TextLayer t) {
  final color = Color(t.color);
  final isWhite = t.color == 0xffffffff;
  return switch (t.look) {
    TextLook.filled => (text: _white, background: isWhite ? _black : color),
    TextLook.plain => (text: color, background: null),
    TextLook.inverse =>
      isWhite
          ? (text: _white, background: _black)
          : (text: color, background: _white),
  };
}

/// The style of [t] on a photo whose shorter side is [shortSide].
TextStyle textStyleFor(TextLayer t, double shortSide) {
  final (family, weight, fallback) = switch (t.font) {
    TextFont.basic => ('Inter', FontWeight.w600, null),
    TextFont.strong => ('Inter', FontWeight.w800, null),
    // Bundled (Courier Prime, Abril Fatface): CanvasKit on the web resolves
    // no generic or system families.
    TextFont.typewriter => (
      'EditorTypewriter',
      null,
      const ['monospace', 'Courier', 'Menlo'],
    ),
    // Abril Fatface has a single weight; a heavier one would be faked.
    TextFont.poster => (
      'EditorPoster',
      FontWeight.w400,
      const ['serif', 'Georgia', 'Times New Roman'],
    ),
  };
  return TextStyle(
    color: resolveTextLook(t).text,
    fontSize: t.size * shortSide * t.scale,
    fontFamily: family,
    fontFamilyFallback: fallback,
    fontWeight: weight,
    fontStyle: t.font == TextFont.strong ? FontStyle.italic : null,
  );
}

/// [t]'s text laid out as [LayerPainter] draws it on a photo of [size]:
/// centred, wrapped at 0.9 of the width, as wide as its longest line. The
/// caller disposes it.
TextPainter layoutTextLayer(TextLayer t, Size size) => TextPainter(
  text: TextSpan(text: t.text, style: textStyleFor(t, size.shortestSide)),
  textDirection: TextDirection.ltr,
  textAlign: TextAlign.center,
  textWidthBasis: TextWidthBasis.longestLine,
)..layout(maxWidth: 0.9 * size.width);

/// The pill around laid-out text [text] of [fontSize]: also a text's bounds
/// when it has no pill.
Size textPillSize(Size text, double fontSize) =>
    Size(text.width + 0.6 * fontSize, text.height + 0.3 * fontSize);

/// Draws [photo] as [edit] shows it (rotated and filtered, uncropped) with its
/// layers over it. [paint] fits any size; [paintLayers] draws the layers only,
/// as [flattenLayers] stores them.
class LayerPainter extends CustomPainter {
  LayerPainter({
    required this.photo,
    required this.edit,
    required this.images,
    this.mosaic,
    this.paintPhoto = true,
    this.hidden,
  });

  final ui.Image photo;
  final PhotoEdit edit;
  final LayerImages images;

  /// From [mosaicOf]; without it Blur strokes and blur boxes are not drawn.
  final ui.Image? mosaic;
  final bool paintPhoto;

  /// A layer not drawn (the one being edited). Matched by identity, so pass
  /// the instance that is in `edit.layers`.
  final EditLayer? hidden;

  /// The rotated photo's size, at which [flattenLayers] stores the layers.
  Size get size => edit.quarterTurns.isOdd
      ? Size(photo.height.toDouble(), photo.width.toDouble())
      : Size(photo.width.toDouble(), photo.height.toDouble());

  Paint get _photoPaint => Paint()
    ..filterQuality = FilterQuality.medium
    ..colorFilter = ColorFilter.matrix(
      edit.filter.matrix(edit.enhance, intensity: edit.filterIntensity),
    );

  /// [image] turned [turns] quarters clockwise and stretched over [dest].
  void _image(
    Canvas canvas,
    ui.Image image,
    Rect dest,
    int turns,
    Paint paint,
  ) {
    canvas.save();
    canvas.translate(dest.center.dx, dest.center.dy);
    canvas.rotate(turns * math.pi / 2);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Rect.fromCenter(
        center: Offset.zero,
        width: turns.isOdd ? dest.height : dest.width,
        height: turns.isOdd ? dest.width : dest.height,
      ),
      paint,
    );
    canvas.restore();
  }

  Iterable<EditLayer> get _visible =>
      edit.layers.where((l) => !identical(l, hidden));

  @override
  void paint(Canvas canvas, Size size) {
    // Lay out at the photo's own size, so text wraps here as in the PNG.
    final own = this.size;
    canvas.save();
    canvas.scale(size.width / own.width, size.height / own.height);
    if (paintPhoto) {
      canvas.drawColor(AppColors.onPhotoBackground, BlendMode.src);
      _image(canvas, photo, Offset.zero & own, edit.quarterTurns, _photoPaint);
    }
    paintLayers(canvas, own);
    canvas.restore();
  }

  /// What [mosaicOf] pixelates: the photo, then any collage.
  void _paintBase(Canvas canvas, Size size) {
    _image(canvas, photo, Offset.zero & size, edit.quarterTurns, _photoPaint);
    for (final layer in _visible) {
      if (layer is CollageLayer) _collage(canvas, size, layer);
    }
  }

  /// The layers alone, over a transparent [size] canvas.
  void paintLayers(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final shortSide = size.shortestSide;
    final layers = _visible.toList();
    Offset at(LayerPoint p) => Offset(p.x * size.width, p.y * size.height);
    canvas.save();
    canvas.clipRect(bounds);

    for (final layer in layers.whereType<CollageLayer>()) {
      _collage(canvas, size, layer);
    }

    final mosaic = this.mosaic;
    final blurred = layers.where(
      (l) =>
          l is PixelateStroke ||
          (l is RedactBox && edit.redactStyle == RedactStyle.blur),
    );
    if (mosaic != null && blurred.isNotEmpty) {
      canvas.saveLayer(bounds, Paint());
      final mask = Paint()..color = _white;
      for (final layer in blurred) {
        switch (layer) {
          case PixelateStroke(:final points, :final width):
            _stroke(canvas, points.map(at).toList(), width * shortSide, mask);
          case RedactBox():
            canvas.drawRect(_boxRect(layer, size), mask);
          default:
        }
      }
      _image(
        canvas,
        mosaic,
        bounds,
        0,
        Paint()
          ..blendMode = BlendMode.srcIn
          ..filterQuality = FilterQuality.none,
      );
      canvas.restore();
    }

    if (edit.redactStyle == RedactStyle.box) {
      final box = Paint()..color = _black;
      for (final layer in layers.whereType<RedactBox>()) {
        canvas.drawRect(_boxRect(layer, size), box);
      }
    }

    final strokes = layers.whereType<StrokeLayer>().toList();
    if (strokes.isNotEmpty) {
      canvas.saveLayer(bounds, Paint());
      for (final s in strokes) {
        final paint = Paint()..color = Color(s.color);
        if (s.erase) paint.blendMode = BlendMode.clear;
        _stroke(canvas, s.points.map(at).toList(), s.width * shortSide, paint);
      }
      canvas.restore();
    }

    for (final layer in layers.whereType<PhotoLayer>()) {
      final image = images[layer.bytes];
      if (image == null) continue;
      final fitted = _photoSize(layer, image, shortSide);
      canvas.save();
      canvas.translate(layer.x * size.width, layer.y * size.height);
      canvas.rotate(layer.angle);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Rect.fromCenter(
          center: Offset.zero,
          width: fitted.width,
          height: fitted.height,
        ),
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
    }

    for (final layer in layers.whereType<TextLayer>()) {
      _text(canvas, size, layer);
    }
    canvas.restore();
  }

  /// The size of [layer]'s image, its long edge [PhotoLayer.size] of
  /// [shortSide].
  static Size _photoSize(PhotoLayer layer, ui.Image image, double shortSide) =>
      applyBoxFit(
        BoxFit.contain,
        Size(image.width.toDouble(), image.height.toDouble()),
        Size.square(layer.size * shortSide),
      ).destination;

  /// The unrotated size, at [size], of an item that can be moved on the
  /// photo: a [TextLayer]'s pill or a [PhotoLayer]'s image. Null for other
  /// layers, and for a photo whose image is not decoded yet.
  Size? itemSize(EditLayer layer) {
    final own = size;
    switch (layer) {
      case TextLayer():
        final painter = layoutTextLayer(layer, own);
        try {
          return textPillSize(
            painter.size,
            textStyleFor(layer, own.shortestSide).fontSize!,
          );
        } finally {
          painter.dispose();
        }
      case PhotoLayer(:final bytes):
        final image = images[bytes];
        return image == null
            ? null
            : _photoSize(layer, image, own.shortestSide);
      default:
        return null;
    }
  }

  /// The topmost text or photo layer drawn over [point] (pixels of [size]),
  /// or null. Texts are drawn over photos, later layers over earlier ones.
  EditLayer? itemAt(Offset point) {
    final own = size;
    final layers = _visible.toList();
    for (final layer in [
      ...layers.whereType<TextLayer>().toList().reversed,
      ...layers.whereType<PhotoLayer>().toList().reversed,
    ]) {
      final box = itemSize(layer);
      if (box == null) continue;
      final (x, y, angle) = switch (layer) {
        TextLayer(:final x, :final y, :final angle) => (x, y, angle),
        PhotoLayer(:final x, :final y, :final angle) => (x, y, angle),
        _ => (0.0, 0.0, 0.0),
      };
      // Into the layer's own frame: centred on it and turned back.
      final d = point - Offset(x * own.width, y * own.height);
      final (c, s) = (math.cos(-angle), math.sin(-angle));
      final local = Offset(d.dx * c - d.dy * s, d.dx * s + d.dy * c);
      if (local.dx.abs() <= box.width / 2 && local.dy.abs() <= box.height / 2) {
        return layer;
      }
    }
    return null;
  }

  Rect _boxRect(RedactBox b, Size size) => Rect.fromLTRB(
    b.left * size.width,
    b.top * size.height,
    b.right * size.width,
    b.bottom * size.height,
  );

  /// A round-capped stroke through [points]; a dot for a single point.
  void _stroke(Canvas canvas, List<Offset> points, double width, Paint paint) {
    if (points.isEmpty) return;
    if (points.length == 1) {
      canvas.drawCircle(points.first, width / 2, paint);
      return;
    }
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final p in points.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _text(Canvas canvas, Size size, TextLayer t) {
    final fontSize = textStyleFor(t, size.shortestSide).fontSize!;
    final painter = layoutTextLayer(t, size);
    try {
      canvas.save();
      canvas.translate(t.x * size.width, t.y * size.height);
      canvas.rotate(t.angle);
      final background = resolveTextLook(t).background;
      if (background != null) {
        final pill = textPillSize(painter.size, fontSize);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(
              center: Offset.zero,
              width: pill.width,
              height: pill.height,
            ),
            Radius.circular(0.25 * fontSize),
          ),
          Paint()..color = background,
        );
      }
      painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
      canvas.restore();
    } finally {
      painter.dispose();
    }
  }

  /// Opaque over [size]: the photo in cell 1, [CollageLayer.images] in the
  /// others, each covering its cell, with [CollageLayer.dividerColor] gutters.
  void _collage(Canvas canvas, Size size, CollageLayer collage) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = Color(collage.dividerColor),
    );
    final cells = _collageCells(collage.layout, size);
    for (final (index, cell) in cells.indexed) {
      final ui.Image image;
      final int turns;
      final Paint paint;
      if (index == 0) {
        (image, turns, paint) = (photo, edit.quarterTurns, _photoPaint);
      } else {
        final added = index - 1 < collage.images.length
            ? images[collage.images[index - 1]]
            : null;
        if (added == null) continue;
        (image, turns, paint) = (
          added,
          0,
          Paint()..filterQuality = FilterQuality.medium,
        );
      }
      final upright = Size(image.width.toDouble(), image.height.toDouble());
      final turned = turns.isOdd ? upright.flipped : upright;
      final cover = math.max(
        cell.width / turned.width,
        cell.height / turned.height,
      );
      canvas.save();
      canvas.clipRect(cell);
      _image(
        canvas,
        image,
        Rect.fromCenter(
          center: cell.center,
          width: turned.width * cover,
          height: turned.height * cover,
        ),
        turns,
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(LayerPainter oldDelegate) =>
      !identical(oldDelegate.photo, photo) ||
      oldDelegate.edit != edit ||
      !identical(oldDelegate.images, images) ||
      !identical(oldDelegate.mosaic, mosaic) ||
      oldDelegate.paintPhoto != paintPhoto ||
      !identical(oldDelegate.hidden, hidden);
}

/// The cells of [layout] over [size], separated by gutters of 0.009 of the
/// shorter side.
List<Rect> _collageCells(CollageLayout layout, Size size) {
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

/// [edit]'s layers as a transparent PNG at [LayerPainter.size] (the uncropped,
/// rotated photo), or null when there are none.
Future<PhotoMarkup?> flattenLayers(
  ui.Image photo,
  PhotoEdit edit,
  LayerImages images,
) async {
  if (edit.layers.isEmpty) return null;
  final needsMosaic = edit.layers.any(
    (l) =>
        l is PixelateStroke ||
        (l is RedactBox && edit.redactStyle == RedactStyle.blur),
  );
  ui.Image? mosaic;
  ui.Picture? picture;
  ui.Image? flat;
  try {
    if (needsMosaic) mosaic = await mosaicOf(photo, edit, images);
    final painter = LayerPainter(
      photo: photo,
      edit: edit,
      images: images,
      mosaic: mosaic,
    );
    final size = painter.size;
    final recorder = ui.PictureRecorder();
    painter.paintLayers(Canvas(recorder), size);
    picture = recorder.endRecording();
    flat = await picture.toImage(size.width.round(), size.height.round());
    final data = await flat.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('PNG encoding failed');
    return (png: data.buffer.asUint8List(), quarterTurns: edit.quarterTurns);
  } finally {
    mosaic?.dispose();
    picture?.dispose();
    flat?.dispose();
  }
}
