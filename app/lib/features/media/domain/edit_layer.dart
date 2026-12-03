import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import 'image_preflight.dart';
import 'processed_image.dart';

// The editable things drawn over a photo in the editor. They stay editable
// until Next, when they are flattened into `PhotoEdit.markup`; the processors
// never read them.
//
// All coordinates are fractions of the uncropped, rotated photo. Sizes and
// widths are fractions of its shorter side, so a quarter turn leaves them
// unchanged.

typedef LayerPoint = ({double x, double y});

/// The text styles of X's Text mode.
enum TextFont {
  basic('Basic'),
  strong('Strong'),
  typewriter('Typewriter'),
  poster('Poster');

  const TextFont(this.label);
  final String label;
}

/// How text is drawn: on a filled pill, plain, or with the colours swapped.
enum TextLook {
  filled,
  plain,
  inverse;

  /// The look after a tap on `Text style`: filled → plain → inverse → filled.
  TextLook get next => values[(index + 1) % values.length];
}

/// How a redaction is drawn: a coarse mosaic or an opaque black box.
enum RedactStyle { blur, box }

enum CollageLayout {
  sideBySide(2, 'Two photos side by side'),
  stacked(2, 'Two photos stacked'),
  tallBesideTwo(3, 'One tall photo beside two stacked photos'),
  threeColumns(3, 'Three photos side by side'),
  grid(4, 'Grid of four photos');

  const CollageLayout(this.cells, this.label);

  /// How many photos the layout holds, the edited photo included.
  final int cells;
  final String label;
}

/// The colours offered for text and brushes, in X's order.
const kEditorPalette = <({String name, int argb})>[
  (name: 'White', argb: 0xffffffff),
  (name: 'Black', argb: 0xff000000),
  (name: 'Red', argb: 0xffff3b30),
  (name: 'Orange', argb: 0xffff9500),
  (name: 'Yellow', argb: 0xffffcc00),
  (name: 'Green', argb: 0xff34c759),
  (name: 'Neon green', argb: 0xff39ff14),
  (name: 'Teal', argb: 0xff30d5c8),
  (name: 'Blue', argb: 0xff007aff),
  (name: 'Purple', argb: 0xffaf52de),
  (name: 'Magenta', argb: 0xffff2d95),
];

LayerPoint _turnLeft(LayerPoint p) => (x: p.y, y: 1 - p.x);

List<LayerPoint> _turnAllLeft(List<LayerPoint> points) =>
    List.unmodifiable(points.map(_turnLeft));

/// One editable layer. Every layer has value equality, except that image
/// bytes ([PhotoLayer.bytes], [CollageLayer.images]) compare by `identical`:
/// comparing megabytes on every rebuild would be too slow, and the editor
/// never rebuilds the same bytes into a new list.
@immutable
sealed class EditLayer {
  const EditLayer();

  /// This layer on the photo turned one quarter anticlockwise: every point
  /// `(x, y)` goes to `(y, 1 - x)` and every angle turns by `-π/2`.
  EditLayer rotatedLeft();

  /// The collage cell whose picture this layer is on: 0 for the edited photo
  /// (cell 1), k ≥ 1 for the k-th added image (cell k + 1). Null when not yet
  /// known: a layer made, or moved by hand, since the last collage. Only
  /// `pinLayersToCollage` sets it; it then wins over where the layer lies,
  /// because a layer on the photo can lie in another cell's rect (the part
  /// of the photo the cover crop cuts away).
  int? get cell => null;

  /// This layer with [cell] (null to forget it).
  EditLayer withCell(int? cell);
}

final class TextLayer extends EditLayer {
  const TextLayer(
    this.text, {
    this.font = TextFont.basic,
    this.color = 0xffffffff,
    this.look = TextLook.filled,
    this.size = 0.08,
    this.x = 0.5,
    this.y = 0.5,
    this.scale = 1,
    this.angle = 0,
    this.cell,
  });

  final String text;
  final TextFont font;
  final int color;
  final TextLook look;

  /// The font size, as a fraction of the photo's shorter side.
  final double size;

  /// The centre of the text.
  final double x;
  final double y;
  final double scale;

  /// Radians, clockwise.
  final double angle;

  @override
  final int? cell;

  /// A null [cell] keeps this one; [withCell] clears it.
  TextLayer copyWith({
    String? text,
    TextFont? font,
    int? color,
    TextLook? look,
    double? size,
    double? x,
    double? y,
    double? scale,
    double? angle,
    int? cell,
  }) => TextLayer(
    text ?? this.text,
    font: font ?? this.font,
    color: color ?? this.color,
    look: look ?? this.look,
    size: size ?? this.size,
    x: x ?? this.x,
    y: y ?? this.y,
    scale: scale ?? this.scale,
    angle: angle ?? this.angle,
    cell: cell ?? this.cell,
  );

  @override
  TextLayer withCell(int? cell) => TextLayer(
    text,
    font: font,
    color: color,
    look: look,
    size: size,
    x: x,
    y: y,
    scale: scale,
    angle: angle,
    cell: cell,
  );

  @override
  TextLayer rotatedLeft() =>
      copyWith(x: y, y: 1 - x, angle: angle - math.pi / 2);

  @override
  bool operator ==(Object other) =>
      other is TextLayer &&
      other.text == text &&
      other.font == font &&
      other.color == color &&
      other.look == look &&
      other.size == size &&
      other.x == x &&
      other.y == y &&
      other.scale == scale &&
      other.angle == angle &&
      other.cell == cell;

  @override
  int get hashCode =>
      Object.hash(text, font, color, look, size, x, y, scale, angle, cell);
}

/// A brush stroke, or an eraser stroke that clears earlier strokes.
final class StrokeLayer extends EditLayer {
  const StrokeLayer({
    required this.points,
    required this.color,
    required this.width,
    this.erase = false,
    this.cell,
  });

  final List<LayerPoint> points;
  final int color;

  /// The brush width, as a fraction of the photo's shorter side.
  final double width;
  final bool erase;

  @override
  final int? cell;

  @override
  StrokeLayer withCell(int? cell) => StrokeLayer(
    points: points,
    color: color,
    width: width,
    erase: erase,
    cell: cell,
  );

  @override
  StrokeLayer rotatedLeft() => StrokeLayer(
    points: _turnAllLeft(points),
    color: color,
    width: width,
    erase: erase,
    cell: cell,
  );

  @override
  bool operator ==(Object other) =>
      other is StrokeLayer &&
      other.color == color &&
      other.width == width &&
      other.erase == erase &&
      other.cell == cell &&
      listEquals(other.points, points);

  @override
  int get hashCode =>
      Object.hash(color, width, erase, cell, Object.hashAll(points));
}

/// A stroke of Blur mode: the photo is pixelated under it.
final class PixelateStroke extends EditLayer {
  const PixelateStroke({required this.points, required this.width, this.cell});

  final List<LayerPoint> points;

  /// The brush width, as a fraction of the photo's shorter side.
  final double width;

  @override
  final int? cell;

  @override
  PixelateStroke withCell(int? cell) =>
      PixelateStroke(points: points, width: width, cell: cell);

  @override
  PixelateStroke rotatedLeft() =>
      PixelateStroke(points: _turnAllLeft(points), width: width, cell: cell);

  @override
  bool operator ==(Object other) =>
      other is PixelateStroke &&
      other.width == width &&
      other.cell == cell &&
      listEquals(other.points, points);

  @override
  int get hashCode => Object.hash(width, cell, Object.hashAll(points));
}

/// A redacted rectangle; drawn in `PhotoEdit.redactStyle`.
final class RedactBox extends EditLayer {
  const RedactBox(this.left, this.top, this.right, this.bottom, {this.cell});

  final double left;
  final double top;
  final double right;
  final double bottom;

  @override
  final int? cell;

  @override
  RedactBox withCell(int? cell) =>
      RedactBox(left, top, right, bottom, cell: cell);

  @override
  RedactBox rotatedLeft() {
    final a = _turnLeft((x: left, y: top));
    final b = _turnLeft((x: right, y: bottom));
    return RedactBox(
      math.min(a.x, b.x),
      math.min(a.y, b.y),
      math.max(a.x, b.x),
      math.max(a.y, b.y),
      cell: cell,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RedactBox &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom &&
      other.cell == cell;

  @override
  int get hashCode => Object.hash(left, top, right, bottom, cell);
}

/// An added photo placed over the edited one. [bytes] compare by `identical`.
final class PhotoLayer extends EditLayer {
  const PhotoLayer(
    this.bytes, {
    this.x = 0.5,
    this.y = 0.5,
    this.size = 0.4,
    this.angle = 0,
    this.cell,
  });

  /// From [shrinkEmbeddedImage].
  final Uint8List bytes;

  /// The centre of the photo.
  final double x;
  final double y;

  /// The long edge, as a fraction of the edited photo's shorter side.
  final double size;

  /// Radians, clockwise.
  final double angle;

  @override
  final int? cell;

  /// A null [cell] keeps this one; [withCell] clears it.
  PhotoLayer copyWith({
    Uint8List? bytes,
    double? x,
    double? y,
    double? size,
    double? angle,
    int? cell,
  }) => PhotoLayer(
    bytes ?? this.bytes,
    x: x ?? this.x,
    y: y ?? this.y,
    size: size ?? this.size,
    angle: angle ?? this.angle,
    cell: cell ?? this.cell,
  );

  @override
  PhotoLayer withCell(int? cell) =>
      PhotoLayer(bytes, x: x, y: y, size: size, angle: angle, cell: cell);

  @override
  PhotoLayer rotatedLeft() =>
      copyWith(x: y, y: 1 - x, angle: angle - math.pi / 2);

  @override
  bool operator ==(Object other) =>
      other is PhotoLayer &&
      identical(other.bytes, bytes) &&
      other.x == x &&
      other.y == y &&
      other.size == size &&
      other.angle == angle &&
      other.cell == cell;

  @override
  int get hashCode =>
      Object.hash(identityHashCode(bytes), x, y, size, angle, cell);
}

/// The edited photo in the first cell of [layout], with [images] in the
/// others. Each image compares by `identical`.
final class CollageLayer extends EditLayer {
  const CollageLayer({
    required this.layout,
    this.dividerColor = 0xffffffff,
    required this.images,
  });

  final CollageLayout layout;
  final int dividerColor;

  /// From [shrinkEmbeddedImage], for cells 2..n (at most 3).
  final List<Uint8List> images;

  /// A collage fills the whole photo, so a turn leaves it as it is.
  @override
  CollageLayer rotatedLeft() => this;

  /// A collage is on no cell.
  @override
  CollageLayer withCell(int? cell) => this;

  @override
  bool operator ==(Object other) {
    if (other is! CollageLayer ||
        other.layout != layout ||
        other.dividerColor != dividerColor ||
        other.images.length != images.length) {
      return false;
    }
    for (var i = 0; i < images.length; i++) {
      if (!identical(other.images[i], images[i])) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    layout,
    dividerColor,
    Object.hashAll(images.map(identityHashCode)),
  );
}

/// The longest edge an embedded image (Add photo, Collage) is stored at.
const int kEmbeddedImageMaxEdge = 1024;

/// [bytes] decoded, shrunk to at most [kEmbeddedImageMaxEdge] px on the long
/// edge and re-encoded, off the UI thread: as a JPEG, or as a PNG when any
/// pixel is transparent (a logo or sticker would get a black background as a
/// JPEG). On the web, where `compute` would run on the UI thread, see
/// [shrinkEmbeddedImageOnWeb]. Throws [UnsupportedImageException] when the
/// bytes are not an image, or are over the preflight bounds
/// ([preflightImage]: checked before any decode).
Future<Uint8List> shrinkEmbeddedImage(Uint8List bytes) async {
  preflightImage(bytes);
  if (kIsWeb) return shrinkEmbeddedImageOnWeb(bytes);
  final out = await compute(_shrinkEmbedded, bytes);
  if (out == null) throw const UnsupportedImageException();
  return out;
}

/// The web's [shrinkEmbeddedImage]: the engine's codec decodes [bytes]
/// straight to at most [kEmbeddedImageMaxEdge] px on the long edge (the
/// browser decodes off the Dart thread), and the result is stored as a PNG.
/// No metadata survives the re-encode. Throws [UnsupportedImageException]
/// as [shrinkEmbeddedImage] does.
@visibleForTesting
Future<Uint8List> shrinkEmbeddedImageOnWeb(Uint8List bytes) async {
  preflightImage(bytes);
  ui.Codec? codec;
  ui.Image? image;
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (width, height) {
        // For a format whose header the preflight cannot read.
        checkSourceDims(width, height);
        if (math.max(width, height) <= kEmbeddedImageMaxEdge) {
          return ui.TargetImageSize();
        }
        return width >= height
            ? ui.TargetImageSize(width: kEmbeddedImageMaxEdge)
            : ui.TargetImageSize(height: kEmbeddedImageMaxEdge);
      },
    );
    image = (await codec.getNextFrame()).image;
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) throw const UnsupportedImageException();
    return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
  } on UnsupportedImageException {
    rethrow;
  } catch (_) {
    throw const UnsupportedImageException();
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}

/// Null when [bytes] do not decode; an error is not thrown across the isolate.
Uint8List? _shrinkEmbedded(Uint8List bytes) {
  img.Image? decoded;
  try {
    decoded = img.decodeImage(bytes);
  } catch (_) {
    return null;
  }
  if (decoded == null) return null;
  // Upright pixels and no metadata (no camera orientation or location), as the
  // processor does for the photo itself.
  var image = img.bakeOrientation(decoded);
  image.exif.clear();
  if (math.max(image.width, image.height) > kEmbeddedImageMaxEdge) {
    image = image.width >= image.height
        ? img.copyResize(image, width: kEmbeddedImageMaxEdge)
        : img.copyResize(image, height: kEmbeddedImageMaxEdge);
  }
  return _hasTransparency(image)
      ? img.encodePng(image)
      : img.encodeJpg(image, quality: 85);
}

bool _hasTransparency(img.Image image) {
  if (!image.hasAlpha) return false;
  final opaque = image.maxChannelValue;
  for (final pixel in image) {
    if (pixel.a < opaque) return true;
  }
  return false;
}
