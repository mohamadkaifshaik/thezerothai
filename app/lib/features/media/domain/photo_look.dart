import 'dart:math' as math;

/// X's filter set, in X's order. Each filter is a saturation and contrast
/// (1 is neutral) plus colour offsets (0 is neutral): warmth pushes red up and
/// blue down, tint pushes green, exposure lifts all three.
enum PhotoFilter {
  none('None', 1, 1, 0),
  vibrance('Vibrance', 1.35, 1.09, 0),
  warm('Warm', 1.12, 1.02, 13),
  cool('Cool', 1.05, 1.03, -13),
  sepia('Sepia', 0.23, 0.95, 27),
  noir('Noir', 0, 1.45, 0, exposure: -10),
  bw('B&W', 0, 1.15, 0),
  antique('Antique', 0.55, 0.9, 18, tint: 4, exposure: 6),
  exposure('Exposure', 1.05, 1, 0, exposure: 28),
  retro('Retro', 0.8, 0.88, 10, tint: -6, exposure: 8),
  xPro('X-Pro', 1.25, 1.22, 8, tint: 4),
  raven('Raven', 0.35, 1.2, -6, exposure: -14),
  goldenHour('Golden Hour', 1.15, 1.04, 24, tint: 8, exposure: 6),
  lapis('Lapis', 1, 0.98, -20, tint: 10, exposure: 8),
  vail('Vail', 0.85, 0.9, -6, tint: 2, exposure: 14);

  const PhotoFilter(
    this.label,
    this.saturation,
    this.contrast,
    this.warmth, {
    this.tint = 0,
    double exposure = 0,
  }) : exposureOffset = exposure;

  final String label;
  final double saturation;
  final double contrast;
  final double warmth;
  final double tint;

  /// The constructor's `exposure`; the enum value [PhotoFilter.exposure]
  /// already owns that name.
  final double exposureOffset;

  /// The colour matrix for this filter at [intensity] (clamped to 0..1, where
  /// 0 is no filter; NaN counts as 1), with the enhance boost on top when
  /// [enhance] is set.
  List<double> matrix(bool enhance, {double intensity = 1}) {
    final t = intensity.isNaN ? 1.0 : intensity.clamp(0.0, 1.0);
    // `p * t + neutral * (1 - t)` gives exactly `p` at t = 1.
    final s = (saturation * t + (1 - t)) * (enhance ? 1.18 : 1);
    final c = (contrast * t + (1 - t)) * (enhance ? 1.08 : 1);
    final w = warmth * t;
    final e = exposureOffset * t;
    final r = 0.2126 * (1 - s) * c;
    final g = 0.7152 * (1 - s) * c;
    final b = 0.0722 * (1 - s) * c;
    final offset = 127.5 * (1 - c) + (enhance ? 7 : 0);
    return [
      r + s * c,
      g,
      b,
      0,
      offset + w + e,
      r,
      g + s * c,
      b,
      0,
      offset + tint * t + e,
      r,
      g,
      b + s * c,
      0,
      offset - w + e,
      0,
      0,
      0,
      1,
      0,
    ];
  }
}

enum StickerShape {
  star('Star', 0xffffc547),
  heart('Heart', 0xffef4f75),
  sparkle('Sparkle', 0xff72d8ff);

  const StickerShape(this.label, this.color);
  final String label;
  final int color;
}

/// The center is relative to the uncropped, rotated photo. The diameter is
/// relative to its shorter edge, so the artwork keeps its proportions.
typedef PhotoSticker = ({
  StickerShape shape,
  double x,
  double y,
  double size,
  double angle,
});

List<math.Point<double>> stickerOutline(
  PhotoSticker sticker,
  double width,
  double height,
) {
  final count = switch (sticker.shape) {
    StickerShape.star => 10,
    StickerShape.heart => 48,
    StickerShape.sparkle => 8,
  };
  final radius = sticker.size * math.min(width, height) / 2;
  final sin = math.sin(sticker.angle);
  final cos = math.cos(sticker.angle);
  return List.generate(count, (i) {
    final theta = i * 2 * math.pi / count;
    final double x;
    final double y;
    if (sticker.shape == StickerShape.heart) {
      x = math.pow(math.sin(theta), 3).toDouble();
      y =
          -(13 * math.cos(theta) -
              5 * math.cos(2 * theta) -
              2 * math.cos(3 * theta) -
              math.cos(4 * theta)) /
          17;
    } else {
      final factor = i.isEven ? 1.0 : 0.38;
      x = math.sin(theta) * factor;
      y = -math.cos(theta) * factor;
    }
    return math.Point(
      sticker.x * width + radius * (x * cos - y * sin),
      sticker.y * height + radius * (x * sin + y * cos),
    );
  });
}
