import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';

/// How a number moved since the period before: up or down, and by how much in
/// words ("18% more", "2 fewer").
@immutable
class MetricChange {
  const MetricChange._(this.words, this.up);

  /// By [pct] percent: one decimal under ten, none above.
  factory MetricChange.percent(double pct) {
    final abs = pct.abs();
    final text = abs < 10 ? abs.toStringAsFixed(1) : abs.toStringAsFixed(0);
    final trimmed = text.endsWith('.0')
        ? text.substring(0, text.length - 2)
        : text;
    if (trimmed == '0') return same;
    return MetricChange._('$trimmed% ${pct < 0 ? 'fewer' : 'more'}', pct > 0);
  }

  factory MetricChange.count(int n) => n == 0
      ? same
      : MetricChange._('${n.abs()} ${n < 0 ? 'fewer' : 'more'}', n > 0);

  static const same = MetricChange._('Same as before', null);

  final String words;

  /// Null when it did not move.
  final bool? up;
}

/// One number of the period with its name and how it moved. Read as one line.
class InsightsMetricTile extends StatelessWidget {
  const InsightsMetricTile({
    super.key,
    required this.label,
    required this.value,
    this.change,
    this.goodUp = true,
  });

  final String label;
  final String value;

  /// Null when there is nothing to compare with.
  final MetricChange? change;

  /// More of it is good news (not so for unfollows): only then a rise takes
  /// the accent colour.
  final bool goodUp;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final change = this.change;
    final ink = change?.up == true && goodUp
        ? context.appColors.accentText
        : muted;
    return MergeSemantics(
      child: AppSurface(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: AppTypeTokens.weightLabel,
                color: muted,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            // A long value or a large text scale shrinks to fit the tile
            // instead of wrapping or overflowing.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                maxLines: 1,
                style: theme.textTheme.displaySmall?.copyWith(
                  fontSize: 32,
                  height: 38 / 32,
                  fontWeight: AppTypeTokens.weightDisplay,
                ),
              ),
            ),
            if (change != null)
              Row(
                key: const ValueKey('insight-change'),
                spacing: 4,
                children: [
                  if (change.up case final up?)
                    DzIcon(
                      up ? DzIcons.chevronUp : DzIcons.chevronDown,
                      size: 14,
                      color: ink,
                    ),
                  Flexible(
                    child: Text(
                      change.words,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: AppTypeTokens.weightLabel,
                        color: ink,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
