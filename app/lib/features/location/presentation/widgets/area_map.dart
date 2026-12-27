import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// A drawn map around the area the viewer chose. The same drawing for every
/// area: the app has no map of them and never the viewer's own place.
class AreaMap extends StatelessWidget {
  const AreaMap({super.key, required this.name, this.height = 200});

  final String name;
  final double height;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      image: true,
      label: 'Drawing of a map around $name',
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.field),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: _MapPainter(
              colors: dark ? _MapColors.dark : _MapColors.light,
              outline: context.appColors.accentText,
            ),
            child: Center(
              child: Container(
                margin: const EdgeInsets.all(AppSpacing.md),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppPalette.navy,
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                ),
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppFonts.body,
                    fontSize: AppFontSize.label,
                    height: 18 / 14,
                    fontWeight: AppTypeTokens.weightUi,
                    color: AppPalette.pearl,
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

enum _MapColors {
  light(
    ground: AppPalette.areaMapLand,
    park: AppPalette.areaMapPark,
    water: AppPalette.areaMapLake,
    road: AppPalette.white,
  ),
  dark(
    ground: AppPalette.areaMapLandDark,
    park: AppPalette.areaMapParkDark,
    water: AppPalette.areaMapLakeDark,
    road: AppPalette.areaMapRoadDark,
  );

  const _MapColors({
    required this.ground,
    required this.park,
    required this.water,
    required this.road,
  });

  final Color ground;
  final Color park;
  final Color water;
  final Color road;
}

class _MapPainter extends CustomPainter {
  const _MapPainter({required this.colors, required this.outline});

  final _MapColors colors;
  final Color outline;

  /// What the drawing is drawn in; it covers the box around its centre.
  static const Size _sheet = Size(520, 240);

  /// The area, with a little air on both sides.
  static const double _areaWidth = 206;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.ground);
    // The sheet covers the box, but the area always fits across it.
    final scale = math.min(
      math.max(size.width / _sheet.width, size.height / _sheet.height),
      size.width / _areaWidth,
    );
    canvas
      ..save()
      ..translate(
        (size.width - _sheet.width * scale) / 2,
        (size.height - _sheet.height * scale) / 2,
      )
      ..scale(scale);

    final park = Paint()..color = colors.park;
    for (final corners in const [
      [
        Offset(0, 40),
        Offset(90, 0),
        Offset(170, 0),
        Offset(140, 80),
        Offset(0, 120),
      ],
      [Offset(330, 0), Offset(520, 0), Offset(520, 90), Offset(400, 110)],
      [Offset(40, 240), Offset(100, 150), Offset(190, 170), Offset(200, 240)],
    ]) {
      canvas.drawPath(Path()..addPolygon(corners, true), park);
    }
    final water = Paint()..color = colors.water;
    canvas
      ..drawOval(const Rect.fromLTRB(404, 142, 492, 212), water)
      ..drawOval(const Rect.fromLTRB(20, 84, 76, 122), water);

    canvas.drawPath(
      Path()
        ..moveTo(-60, 146)
        ..cubicTo(120, 92, 220, 140, 580, 88)
        ..moveTo(147, -60)
        ..cubicTo(151, -20, 160, 70, 147, 140)
        ..cubicTo(140, 200, 147, 240, 160, 300)
        ..moveTo(354, -60)
        ..cubicTo(340, 20, 380, 120, 360, 300)
        ..moveTo(-60, 206)
        ..cubicTo(160, 180, 300, 220, 580, 188),
      Paint()
        ..color = colors.road
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9,
    );

    const area = [
      Offset(196, 58),
      Offset(292, 40),
      Offset(354, 80),
      Offset(358, 154),
      Offset(288, 198),
      Offset(204, 176),
      Offset(172, 114),
    ];
    canvas.drawPath(
      Path()..addPolygon(area, true),
      Paint()..color = AppPalette.areaMapSelection,
    );
    final edge = Paint()
      ..color = outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final (i, from) in area.indexed) {
      final side = area[(i + 1) % area.length] - from;
      final step = side / side.distance;
      for (var at = 0.0; at < side.distance; at += 15) {
        final to = at + 8 < side.distance ? at + 8 : side.distance;
        canvas.drawLine(from + step * at, from + step * to, edge);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MapPainter old) =>
      old.colors != colors || old.outline != outline;
}
