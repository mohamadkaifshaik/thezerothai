import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// Characters left in a text field (negative once over the limit, e.g. `-1`
/// for 281 of 280). The count turns amber for the last [warnAt] and red once
/// over; a field too short for a warning ([_shortField]) only turns red.
/// Announced as "Characters remaining: N" / "Characters over the limit: N"
/// instead of the bare number.
///
/// With [limit] set the visible text is the used count against it, "7 / 25"
/// (the poll builder's choices); the spoken label is unchanged.
///
/// [CharacterCounter.ring] (the composers) draws the share of [ringOf] used
/// as a ring before the count left.
class CharacterCounter extends StatelessWidget {
  const CharacterCounter({super.key, required this.remaining, this.limit})
    : ringOf = null,
      ringSize = 0,
      showNumber = true;

  /// The ring style: [ringOf] is the field's limit, [ringSize] the ring's
  /// diameter.
  const CharacterCounter.ring({
    super.key,
    required this.remaining,
    required int this.ringOf,
    this.ringSize = AppSize.counterRing,
    this.showNumber = true,
  }) : limit = null;

  final int remaining;

  /// The field's limit; null shows the bare remaining count.
  final int? limit;

  /// The limit the ring measures against; null draws no ring.
  final int? ringOf;

  final double ringSize;
  final bool showNumber;

  /// The count warns from this many characters left.
  static const int warnAt = 20;

  /// A field at most this long would warn almost from the first character.
  static const int _shortField = 100;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final over = remaining < 0;
    final max = ringOf;
    final short = (max ?? limit ?? _shortField + 1) <= _shortField;
    final alert = over
        ? theme.colorScheme.error
        : remaining <= warnAt && !short
        ? context.appColors.warning
        : null;
    final text = Text(
      limit == null ? '$remaining' : '${limit! - remaining} / $limit',
      style: theme.textTheme.bodySmall?.copyWith(
        fontWeight: AppTypeTokens.weightLabel,
        color: alert ?? theme.colorScheme.onSurfaceVariant,
      ),
    );
    return Semantics(
      label: over
          ? 'Characters over the limit: ${-remaining}'
          : 'Characters remaining: $remaining',
      excludeSemantics: true,
      child: max == null
          ? text
          : Row(
              mainAxisSize: MainAxisSize.min,
              spacing: AppSpacing.sm,
              children: [
                SizedBox.square(
                  dimension: ringSize,
                  child: CustomPaint(
                    painter: _RingPainter(
                      used: max <= 0 ? 1 : (max - remaining) / max,
                      fill: alert ?? AppPalette.teal,
                      track: theme.colorScheme.outlineVariant,
                    ),
                  ),
                ),
                if (showNumber) text,
              ],
            ),
    );
  }
}

/// A ring filled to [used] (0-1) in [fill] over a [track].
class _RingPainter extends CustomPainter {
  _RingPainter({required this.used, required this.fill, required this.track});

  final double used;
  final Color fill;
  final Color track;

  static const double _stroke = 3;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(_stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(rect, paint..color = track);
    final sweep = used.clamp(0.0, 1.0) * 2 * math.pi;
    if (sweep > 0) {
      canvas.drawArc(rect, -math.pi / 2, sweep, false, paint..color = fill);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.used != used || old.fill != fill || old.track != track;
}
