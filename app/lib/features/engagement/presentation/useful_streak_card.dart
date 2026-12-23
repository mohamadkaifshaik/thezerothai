import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// Displays a user's calm useful-action streak (Phase 5, FEATURE_ETHICAL_ENGAGEMENT).
/// Tracks meaningful contributions (context notes, verified sources, resolved challenges)
/// with weekly grace days and graceful repair—never punitive app-open streaks.
class UsefulStreakCard extends StatelessWidget {
  const UsefulStreakCard({
    super.key,
    required this.currentStreak,
    required this.longestStreak,
    this.graceUsedThisWeek = false,
    this.repairAvailable = false,
  });

  final int currentStreak;
  final int longestStreak;
  final bool graceUsedThisWeek;
  final bool repairAvailable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.eco_outlined, size: 20, color: colors.primary),
              const SizedBox(width: 8),
              Text(
                'Useful contributions',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              Text(
                '$currentStreak-day streak',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Best: $longestStreak days · ${graceUsedThisWeek ? "Weekly grace day used" : "1 weekly grace day available"}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (repairAvailable) ...[
            const SizedBox(height: 6),
            Text(
              'Missed a couple of days? Add a sourced post or context note to repair your streak.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.secondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
