import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// The DZEROTH mark drawn as vector paths: the white `d`-shaped speech
/// bubble with its -44° slash, on a transparent box.
///
/// It paints on the first frame (no image decode), so the splash can sit it
/// exactly where the native and web launch screens drew it and the hand-off
/// shows no blink. The geometry is the brand symbol's 1000-unit box
/// (`web/landing.html` `#dz-mark`, `assets/branding/icon.png`): a mark of
/// [size] lines up with the app icon of the same size.
class DzMark extends StatelessWidget {
  const DzMark({
    super.key,
    required this.size,
    this.color = AppPalette.white,
    this.slashColor,
  });

  final double size;
  final Color color;

  /// The slash; the bubble's background shows through when null (the app
  /// icon's look on navy).
  final Color? slashColor;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: DzMarkPainter(color: color, slashColor: slashColor ?? color),
    ),
  );
}

/// Paints [DzMark]. Public so launch-screen assets can be checked against it.
class DzMarkPainter extends CustomPainter {
  const DzMarkPainter({required this.color, required this.slashColor});

  final Color color;
  final Color slashColor;

  /// The bubble and its counter (the `d`'s bowl), in the 1000-unit box.
  static ui.Path bubble() {
    final path = ui.Path()
      ..fillType = ui.PathFillType.evenOdd
      ..moveTo(660, 190)
      ..cubicTo(660, 159.6, 684.6, 135, 715, 135)
      ..lineTo(757, 135)
      ..cubicTo(787.4, 135, 812, 159.6, 812, 190)
      ..lineTo(812, 580)
      ..cubicTo(812, 738, 678, 851, 502, 851)
      ..cubicTo(447, 851, 395, 837, 349, 811)
      ..lineTo(226, 866)
      ..cubicTo(202, 877, 180, 851, 193, 830)
      ..lineTo(256, 731)
      ..cubicTo(220, 686, 200, 633, 200, 575)
      ..cubicTo(200, 412, 338, 281, 512, 281)
      ..cubicTo(567, 281, 618, 297, 660, 325)
      ..close()
      ..addOval(
        Rect.fromCenter(
          center: const Offset(503, 566),
          width: 346,
          height: 364,
        ),
      );
    return path;
  }

  /// The slash: from (416, 646) to (581, 485), 68 units wide with round
  /// caps (about -44° on screen).
  static const slashStart = Offset(416, 646);
  static const slashEnd = Offset(581, 485);
  static const slashWidth = 68.0;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 1000;
    canvas
      ..save()
      ..translate(
        (size.width - 1000 * scale) / 2,
        (size.height - 1000 * scale) / 2,
      )
      ..scale(scale)
      ..drawPath(
        bubble(),
        Paint()
          ..color = color
          ..isAntiAlias = true,
      )
      ..drawLine(
        slashStart,
        slashEnd,
        Paint()
          ..color = slashColor
          ..strokeWidth = slashWidth
          ..strokeCap = StrokeCap.round
          ..isAntiAlias = true,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(DzMarkPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.slashColor != slashColor;
}

/// The logo: [DzMark] on its navy tile, as the app icon. It looks the same in
/// light and dark.
class DzLogo extends StatelessWidget {
  const DzLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size * 120 / 512),
    child: ColoredBox(
      color: AppPalette.navy,
      child: DzMark(size: size),
    ),
  );
}
