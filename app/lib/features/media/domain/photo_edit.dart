import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'edit_layer.dart';
import 'image_size_plan.dart';
import 'photo_look.dart';

typedef PhotoMarkup = ({Uint8List png, int quarterTurns});

/// What the user did to a photo in the editor, applied to the SOURCE before it
/// is processed, so the server receives (and verifies, B14) real pixels.
///
/// The order is fixed: the EXIF orientation is baked in, the photo is rotated
/// by [quarterTurns] clockwise, then the crop is taken from the ROTATED photo
/// (so what the user saw is what is kept). The crop is stored as fractions of
/// the rotated photo ([left] < [right], [top] < [bottom], all in 0..1), so it
/// does not depend on the size the editor happened to decode.
@immutable
class PhotoEdit {
  const PhotoEdit({
    this.quarterTurns = 0,
    this.left = 0,
    this.top = 0,
    this.right = 1,
    this.bottom = 1,
    this.filter = PhotoFilter.none,
    this.enhance = false,
    this.stickers = const [],
    this.markup,
    this.layers = const [],
    this.redactStyle = RedactStyle.blur,
    this.filterIntensity = 1,
  }) : assert(quarterTurns >= 0 && quarterTurns < 4);

  static const PhotoEdit none = PhotoEdit();

  /// Clockwise quarter turns, 0..3.
  final int quarterTurns;
  final double left;
  final double top;
  final double right;
  final double bottom;
  final PhotoFilter filter;
  final bool enhance;
  final List<PhotoSticker> stickers;
  final PhotoMarkup? markup;

  /// What the editor keeps editable. The processors never read these; on Next
  /// they are flattened into [markup].
  final List<EditLayer> layers;

  /// How the [RedactBox] layers are drawn.
  final RedactStyle redactStyle;

  /// How strongly [filter] applies, 0..1 (see [PhotoFilter.matrix]).
  /// [withLook] keeps it in range and makes NaN 1.
  final double filterIntensity;

  int get markupRotation => (quarterTurns - (markup?.quarterTurns ?? 0)) % 4;

  bool get hasLook =>
      filter != PhotoFilter.none ||
      enhance ||
      stickers.isNotEmpty ||
      markup != null;

  bool get hasCrop => left > 0 || top > 0 || right < 1 || bottom < 1;

  /// True when processing with this edit equals processing without one.
  bool get isIdentity => quarterTurns == 0 && !hasCrop && !hasLook;

  CropFractions get box => (left: left, top: top, right: right, bottom: bottom);

  PhotoEdit withBox(CropFractions b) => withLook(box: b);

  PhotoEdit withLook({
    PhotoFilter? filter,
    bool? enhance,
    List<PhotoSticker>? stickers,
    PhotoMarkup? markup,
    bool clearMarkup = false,
    CropFractions? box,
    List<EditLayer>? layers,
    RedactStyle? redactStyle,
    double? filterIntensity,
  }) => PhotoEdit(
    quarterTurns: quarterTurns,
    left: (box ?? this.box).left,
    top: (box ?? this.box).top,
    right: (box ?? this.box).right,
    bottom: (box ?? this.box).bottom,
    filter: filter ?? this.filter,
    enhance: enhance ?? this.enhance,
    stickers: stickers == null ? this.stickers : List.unmodifiable(stickers),
    markup: clearMarkup ? null : markup ?? this.markup,
    layers: layers == null ? this.layers : List.unmodifiable(layers),
    redactStyle: redactStyle ?? this.redactStyle,
    filterIntensity: filterIntensity == null
        ? this.filterIntensity
        : _normalIntensity(filterIntensity),
  );

  static double _normalIntensity(double v) => v.isNaN ? 1 : v.clamp(0.0, 1.0);

  /// One anticlockwise turn (X's rotate button); the crop starts over (it was
  /// drawn on the previous orientation). Stickers and layers move with the
  /// photo.
  ///
  /// With a [CollageLayer] in [layers] this is a no-op and returns `this`:
  /// the layers are then laid out by collage cell, and turning them over the
  /// whole canvas while the cells are laid out again would move every
  /// redaction off what it hides. Crop mode disables Rotate in that case.
  PhotoEdit rotatedLeft() => layers.any((l) => l is CollageLayer)
      ? this
      : PhotoEdit(
          quarterTurns: (quarterTurns + 3) % 4,
          filter: filter,
          enhance: enhance,
          markup: markup,
          redactStyle: redactStyle,
          filterIntensity: filterIntensity,
          layers: List.unmodifiable([for (final l in layers) l.rotatedLeft()]),
          stickers: List.unmodifiable([
            for (final s in stickers)
              (
                shape: s.shape,
                x: s.y,
                y: 1 - s.x,
                size: s.size,
                angle: s.angle - math.pi / 2,
              ),
          ]),
        );

  @override
  bool operator ==(Object other) =>
      other is PhotoEdit &&
      other.quarterTurns == quarterTurns &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom &&
      other.filter == filter &&
      other.enhance == enhance &&
      other.markup == markup &&
      other.redactStyle == redactStyle &&
      other.filterIntensity == filterIntensity &&
      listEquals(other.stickers, stickers) &&
      listEquals(other.layers, layers);

  @override
  int get hashCode => Object.hash(
    quarterTurns,
    left,
    top,
    right,
    bottom,
    filter,
    enhance,
    markup,
    Object.hashAll(stickers),
    redactStyle,
    filterIntensity,
    Object.hashAll(layers),
  );
}

/// The size of a [width] x [height] photo after [quarterTurns] turns.
({int width, int height}) rotatedSize(
  int width,
  int height,
  int quarterTurns,
) => quarterTurns.isOdd
    ? (width: height, height: width)
    : (width: width, height: height);

/// The pixel crop of [edit] on a photo whose ROTATED size is [width] x
/// [height]: integers, at least 1 x 1, always inside the photo. Both
/// processing paths use this one function, so they keep the same pixels and
/// declare the same size.
CropRect editCropRect(PhotoEdit edit, int width, int height) {
  final x = (edit.left * width).round().clamp(0, width - 1);
  final y = (edit.top * height).round().clamp(0, height - 1);
  final x2 = (edit.right * width).round().clamp(x + 1, width);
  final y2 = (edit.bottom * height).round().clamp(y + 1, height);
  return (x: x, y: y, width: x2 - x, height: y2 - y);
}

/// The aspect choices of the editor, as X offers them.
enum CropPreset {
  original('Original', null),
  wide('Wide', 16 / 9),
  square('Square', 1);

  const CropPreset(this.label, this.ratio);
  final String label;

  /// Width / height; null keeps the photo's own shape.
  final double? ratio;
}

/// A crop box in fractions of the (rotated) photo.
typedef CropFractions = ({
  double left,
  double top,
  double right,
  double bottom,
});

const CropFractions kFullCrop = (left: 0, top: 0, right: 1, bottom: 1);

/// The smallest crop side, as a fraction of the photo.
const double kMinCropSide = 0.1;

/// [box] forced inside the photo with sides of at least [kMinCropSide].
CropFractions normalizeCrop(CropFractions box) {
  var w = (box.right - box.left).clamp(kMinCropSide, 1.0);
  var h = (box.bottom - box.top).clamp(kMinCropSide, 1.0);
  final left = box.left.clamp(0.0, 1 - w);
  final top = box.top.clamp(0.0, 1 - h);
  return (left: left, top: top, right: left + w, bottom: top + h);
}

/// The biggest box of [ratio] (width / height in PIXELS) that fits a photo of
/// [photoAspect] (its width / height), centred on [around]. A null ratio is
/// the whole photo.
CropFractions fitPreset(
  double? ratio,
  double photoAspect, {
  CropFractions around = kFullCrop,
}) {
  if (ratio == null) return kFullCrop;
  // In fractions: (w * photoAspect) / h = ratio.
  var w = 1.0;
  var h = photoAspect / ratio;
  if (h > 1) {
    h = 1;
    w = ratio / photoAspect;
  }
  final cx = (around.left + around.right) / 2;
  final cy = (around.top + around.bottom) / 2;
  final left = (cx - w / 2).clamp(0.0, 1 - w);
  final top = (cy - h / 2).clamp(0.0, 1 - h);
  return (left: left, top: top, right: left + w, bottom: top + h);
}

/// [box] moved by ([dx], [dy]) fractions, kept inside the photo.
CropFractions moveCrop(CropFractions box, double dx, double dy) {
  final w = box.right - box.left;
  final h = box.bottom - box.top;
  final left = (box.left + dx).clamp(0.0, 1 - w);
  final top = (box.top + dy).clamp(0.0, 1 - h);
  return (left: left, top: top, right: left + w, bottom: top + h);
}

/// [box] scaled by [factor] about its centre (a pinch or a Larger / Smaller
/// action): the shape is kept, the box stays inside the photo and at least
/// [kMinCropSide] on each side.
CropFractions zoomCrop(CropFractions box, double factor) {
  final w = box.right - box.left;
  final h = box.bottom - box.top;
  final cx = (box.left + box.right) / 2;
  final cy = (box.top + box.bottom) / 2;
  final maxByEdge = math.min(
    2 * math.min(cx, 1 - cx) / w,
    2 * math.min(cy, 1 - cy) / h,
  );
  final minByMin = math.max(kMinCropSide / w, kMinCropSide / h);
  final f = factor.clamp(minByMin, math.max(minByMin, maxByEdge));
  return normalizeCrop((
    left: cx - w * f / 2,
    top: cy - h * f / 2,
    right: cx + w * f / 2,
    bottom: cy + h * f / 2,
  ));
}

/// Which corner a handle drags.
enum CropHandle { topLeft, topRight, bottomLeft, bottomRight }

/// [box] with [handle] dragged by ([dx], [dy]) fractions. The opposite corner
/// stays put. With [ratio] (the box's pixel width / height) the shape is kept;
/// without it the corner moves freely. The result stays inside the photo and
/// at least [kMinCropSide] on each side.
CropFractions dragHandle(
  CropFractions box,
  CropHandle handle,
  double dx,
  double dy, {
  double? ratio,
  double photoAspect = 1,
}) {
  final movesLeft =
      handle == CropHandle.topLeft || handle == CropHandle.bottomLeft;
  final movesTop =
      handle == CropHandle.topLeft || handle == CropHandle.topRight;
  final fixedX = movesLeft ? box.right : box.left;
  final fixedY = movesTop ? box.bottom : box.top;
  final x = ((movesLeft ? box.left : box.right) + dx).clamp(0.0, 1.0);
  final y = ((movesTop ? box.top : box.bottom) + dy).clamp(0.0, 1.0);
  final maxW = movesLeft ? fixedX : 1 - fixedX;
  final maxH = movesTop ? fixedY : 1 - fixedY;
  var w = (movesLeft ? fixedX - x : x - fixedX).clamp(0.0, maxW);
  var h = (movesTop ? fixedY - y : y - fixedY).clamp(0.0, maxH);
  if (ratio != null) {
    // Fractions: w * photoAspect / h = ratio. Follow the larger move.
    if (dx.abs() * photoAspect >= dy.abs()) {
      h = w * photoAspect / ratio;
    } else {
      w = h * ratio / photoAspect;
    }
    final scale = math.min(1.0, math.min(maxW / w, maxH / h));
    if (scale.isFinite) {
      w *= scale;
      h *= scale;
    }
  }
  // Too small to keep (or no room beside the fixed corner): hold the minimum.
  w = math.max(w, math.min(kMinCropSide, maxW));
  h = math.max(h, math.min(kMinCropSide, maxH));
  final left = movesLeft ? fixedX - w : fixedX;
  final top = movesTop ? fixedY - h : fixedY;
  return normalizeCrop((
    left: left,
    top: top,
    right: left + w,
    bottom: top + h,
  ));
}

/// Which side of the crop box an edge handle drags.
enum CropEdge { left, top, right, bottom }

/// [box] with [edge] dragged by [delta] fractions along its axis; the
/// opposite edge stays put and the side stops [kMinCropSide] from it.
///
/// Without [ratio] only that edge moves. With [ratio] (the box's pixel width /
/// height on a photo of [photoAspect]) the perpendicular side follows to keep
/// the shape, growing or shrinking about the box's centre and shifted to stay
/// inside the photo; where it cannot fit, the dragged side is held back.
CropFractions dragEdge(
  CropFractions box,
  CropEdge edge,
  double delta, {
  double? ratio,
  double photoAspect = 1,
}) {
  final horizontal = edge == CropEdge.left || edge == CropEdge.right;
  final movesStart = edge == CropEdge.left || edge == CropEdge.top;
  final start = horizontal ? box.left : box.top;
  final end = horizontal ? box.right : box.bottom;
  // The dragged edge, never closer than kMinCropSide to the fixed one.
  final double moved = movesStart
      ? (start + delta).clamp(0.0, math.max(0.0, end - kMinCropSide))
      : (end + delta).clamp(math.min(1.0, start + kMinCropSide), 1.0);
  if (ratio == null) {
    return horizontal
        ? (
            left: movesStart ? moved : box.left,
            top: box.top,
            right: movesStart ? box.right : moved,
            bottom: box.bottom,
          )
        : (
            left: box.left,
            top: movesStart ? moved : box.top,
            right: box.right,
            bottom: movesStart ? box.bottom : moved,
          );
  }
  // Fractions: w * photoAspect / h = ratio, so across = along * k.
  final k = horizontal ? photoAspect / ratio : ratio / photoAspect;
  final maxAlong = movesStart ? end : 1 - start;
  final lo = math.max(kMinCropSide, kMinCropSide / k);
  final hi = math.min(maxAlong, 1 / k);
  final double along = (movesStart ? end - moved : moved - start).clamp(
    lo,
    math.max(lo, hi),
  );
  final across = along * k;
  final centre = horizontal
      ? (box.top + box.bottom) / 2
      : (box.left + box.right) / 2;
  final double acrossStart = (centre - across / 2).clamp(
    0.0,
    math.max(0.0, 1 - across),
  );
  final alongStart = movesStart ? end - along : start;
  return normalizeCrop(
    horizontal
        ? (
            left: alongStart,
            top: acrossStart,
            right: alongStart + along,
            bottom: acrossStart + across,
          )
        : (
            left: acrossStart,
            top: alongStart,
            right: acrossStart + across,
            bottom: alongStart + along,
          ),
  );
}
