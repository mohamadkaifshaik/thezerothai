import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// A drawing of a neighbourhood with [name] on it: streets, green, water and
/// one marked part. The same drawing for every area, on purpose: the app
/// holds no coordinates, so it is not a map and is not read as one.
class AreaPicture extends StatelessWidget {
  const AreaPicture({super.key, required this.name, this.height = 200});

  final String name;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Semantics(
      label: 'Drawing of $name',
      image: true,
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.field),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: _AreaPainter(
              dark: dark,
              mark: context.appColors.accentText,
            ),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    color: context.appColors.strongPillFill,
                    shape: const StadiumBorder(),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    child: Text(
                      name,
                      maxLines: 2,
                      textAlign: TextAlign.center,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: context.appColors.strongPillLabel,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Drawn on a 520 x 240 board that covers the box.
class _AreaPainter extends CustomPainter {
  const _AreaPainter({required this.dark, required this.mark});

  final bool dark;
  final Color mark;

  static const _board = Size(520, 240);

  /// The marked part with a little air on both sides.
  static const double _markWidth = 206;

  @override
  void paint(Canvas canvas, Size size) {
    final colors = dark ? AppAreaPicture.dark : AppAreaPicture.light;
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.ground);
    // The board covers the box, but the marked part always fits across it.
    final scale = math.min(
      math.max(size.width / _board.width, size.height / _board.height),
      size.width / _markWidth,
    );
    canvas
      ..translate(
        (size.width - _board.width * scale) / 2,
        (size.height - _board.height * scale) / 2,
      )
      ..scale(scale);

    Path shape(List<Offset> points) => Path()..addPolygon(points, true);
    final green = Paint()..color = colors.green;
    canvas
      ..drawPath(
        shape(const [
          Offset(0, 40),
          Offset(90, 0),
          Offset(170, 0),
          Offset(140, 80),
          Offset(0, 120),
        ]),
        green,
      )
      ..drawPath(
        shape(const [
          Offset(330, 0),
          Offset(520, 0),
          Offset(520, 90),
          Offset(400, 110),
        ]),
        green,
      )
      ..drawPath(
        shape(const [
          Offset(40, 240),
          Offset(100, 150),
          Offset(190, 170),
          Offset(200, 240),
        ]),
        green,
      )
      ..drawOval(
        const Rect.fromLTWH(404, 146, 92, 66),
        Paint()..color = colors.water,
      );
    final street = Paint()
      ..color = colors.street
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9;
    canvas
      ..drawPath(
        Path()
          ..moveTo(0, 130)
          ..cubicTo(120, 100, 220, 140, 520, 96),
        street,
      )
      ..drawPath(
        Path()
          ..moveTo(147, -60)
          ..cubicTo(151, -20, 160, 70, 147, 140)
          ..quadraticBezierTo(147, 240, 160, 300),
        street,
      )
      ..drawPath(
        Path()
          ..moveTo(354, -60)
          ..cubicTo(340, 20, 380, 120, 360, 300),
        street,
      )
      ..drawPath(
        Path()
          ..moveTo(0, 200)
          ..cubicTo(160, 180, 300, 220, 520, 190),
        street,
      );
    final area = shape(const [
      Offset(196, 58),
      Offset(292, 40),
      Offset(354, 80),
      Offset(358, 154),
      Offset(288, 198),
      Offset(204, 176),
      Offset(172, 114),
    ]);
    canvas.drawPath(area, Paint()..color = mark.withValues(alpha: .2));
    final outline = Paint()
      ..color = mark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final edge in area.computeMetrics()) {
      for (var at = 0.0; at < edge.length; at += 15) {
        canvas.drawPath(edge.extractPath(at, at + 9), outline);
      }
    }
  }

  @override
  bool shouldRepaint(_AreaPainter oldDelegate) =>
      oldDelegate.dark != dark || oldDelegate.mark != mark;
}
