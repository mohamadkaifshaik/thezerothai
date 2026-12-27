import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import 'app_avatar.dart';
import 'app_facepile.dart' show AppFacepileItem;

/// The most seats drawn before the rest become "+N".
const int kAppSeatsMax = 8;

/// The seats of a plan or a group, one circle each: the people in [faces]
/// first, then a filled seat for each other person of [taken], then a dashed
/// ring for every place still open.
///
/// [total] and [taken] count the host too. Only pass the faces this viewer may
/// see: who is going stays private, so for anyone else that is the host alone.
///
/// Above [kAppSeatsMax] the rest are a "+N", and one ring stays in sight while
/// a place is open. It speaks "3 of 6 seats taken" and never a name.
class AppSeats extends StatelessWidget {
  const AppSeats({
    super.key,
    required this.total,
    required this.taken,
    this.faces = const [],
    this.size = 22,
  });

  final int total;
  final int taken;
  final List<AppFacepileItem> faces;

  /// The diameter of one seat.
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final theme = Theme.of(context);
    final all = math.max(0, total);
    final filled = taken.clamp(0, all);
    final shown = math.min(all, kAppSeatsMax);
    final shownFilled = filled < all
        ? math.min(filled, shown - 1)
        : math.min(filled, shown);
    Widget seat(int i) {
      if (i < shownFilled && i < faces.length) {
        final face = AppAvatar(
          url: faces[i].url,
          name: faces[i].name,
          radius: size / 2,
          maxDecodePx: (size * 3).round(),
        );
        return KeyedSubtree(
          key: ValueKey('app-seat-face-$i'),
          // Without a photo a face may be navy, as the dark page is.
          child: theme.brightness == Brightness.dark
              ? DecoratedBox(
                  position: DecorationPosition.foreground,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: colors.uiBorder),
                  ),
                  child: face,
                )
              : face,
        );
      }
      if (i < shownFilled) {
        return DecoratedBox(
          key: ValueKey('app-seat-taken-$i'),
          decoration: BoxDecoration(
            color: colors.accentText,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: DzIcon(
              DzIcons.person,
              size: size * 0.62,
              color: theme.colorScheme.surface,
              strokeWidth: 2.4,
            ),
          ),
        );
      }
      return CustomPaint(
        key: ValueKey('app-seat-open-$i'),
        painter: DashedRingPainter(
          color: colors.uiBorder,
          stroke: size > 30 ? 2.5 : 2,
        ),
      );
    }

    return Semantics(
      image: true,
      label: '$filled of $all seats taken',
      excludeSemantics: true,
      // Never wider than its place: a narrow card draws them smaller.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            for (var i = 0; i < shown; i++)
              SizedBox.square(dimension: size, child: seat(i)),
            if (all > shown)
              Text(
                '+${all - shown}',
                textScaler: TextScaler.noScaling,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: AppTypeTokens.weightLabel,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A dashed ring whose dashes close evenly at every size: a place still open.
class DashedRingPainter extends CustomPainter {
  const DashedRingPainter({
    required this.color,
    required this.stroke,
    this.dash = 7,
  });

  final Color color;
  final double stroke;

  /// About the length of a dash and its gap; the ring holds whole dashes.
  final double dash;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = (Offset.zero & size).deflate(stroke / 2);
    final dashes = math.max(6, (math.pi * ring.width / dash).round());
    final step = 2 * math.pi / dashes;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(ring, i * step - math.pi / 2, step * 0.6, false, paint);
    }
  }

  @override
  bool shouldRepaint(DashedRingPainter old) =>
      old.color != color || old.stroke != stroke || old.dash != dash;
}
