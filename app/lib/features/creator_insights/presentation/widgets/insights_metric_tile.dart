import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// "+12.5%", "-3%", "0%": one decimal under 10 percent, none above.
String formatChangePct(double pct) {
  final abs = pct.abs();
  final text = abs < 10 ? abs.toStringAsFixed(1) : abs.toStringAsFixed(0);
  final trimmed = text.endsWith('.0')
      ? text.substring(0, text.length - 2)
      : text;
  if (trimmed == '0') return '0%';
  return '${pct < 0 ? '-' : '+'}$trimmed%';
}

class InsightsMetricTile extends StatelessWidget {
  const InsightsMetricTile({
    super.key,
    required this.label,
    required this.value,
    this.change,
    this.decreased = false,
    this.highlighted = false,
    this.unavailable = false,
  });

  final String label;
  final String value;
  final String? change;
  final bool decreased;
  final bool highlighted;
  final bool unavailable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = highlighted ? AppPalette.white : colors.onSurface;
    final muted = highlighted
        ? AppPalette.mutedOnDark
        : colors.onSurfaceVariant;
    final changeColor = decreased
        ? (highlighted ? AppPalette.dangerOnDark : colors.error)
        : (highlighted
              ? AppPalette.tealElectric
              : context.appColors.accentText);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: highlighted
            ? (theme.brightness == Brightness.dark
                  ? AppPalette.navy2
                  : AppPalette.navy)
            : colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(AppRadius.cardSmall),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: AppFontSize.small,
                height: 16 / 13,
                fontWeight: FontWeight.w600,
                color: muted,
              ),
            ),
            const SizedBox(height: 4),
            // A long value or a large text scale shrinks to fit the tile
            // instead of wrapping or overflowing.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 26,
                  height: 32 / 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: foreground,
                ),
              ),
            ),
            const SizedBox(height: 2),
            if (change != null || unavailable)
              Text(
                unavailable ? 'Unavailable' : change!,
                key: unavailable ? null : const ValueKey('insight-change'),
                style: TextStyle(
                  fontSize: AppFontSize.small,
                  height: 16 / 13,
                  fontWeight: FontWeight.w700,
                  color: unavailable ? muted : changeColor,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
