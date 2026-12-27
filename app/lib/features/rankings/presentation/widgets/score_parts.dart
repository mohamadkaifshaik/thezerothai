import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/view_count.dart';
import '../../domain/ranking_models.dart';

/// What earned a score: a bar for each part against the largest, all in one
/// colour since they measure the same thing.
class ScoreParts extends StatelessWidget {
  const ScoreParts({super.key, required this.breakdown});

  final ScoreBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final b = breakdown;
    final parts = [
      ('Plans hosted and joined', b.plansPoints, b.plansCount, 'check-in'),
      ('Posts and photos', b.postsPoints, b.postsCount, 'response'),
      ('Videos', b.videosPoints, b.videosCount, 'response'),
      ('Articles', b.articlesPoints, b.articlesCount, 'response'),
    ];
    final most = parts.fold(1, (m, p) => p.$2 > m ? p.$2 : m);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        for (final (label, points, count, what) in parts)
          _Part(
            label: label,
            points: points,
            share: points / most,
            // Points earned before they were counted have no count.
            note: points > 0 && count > 0
                ? '${formatFullCount(count)} ${count == 1 ? what : '${what}s'}'
                : null,
          ),
      ],
    );
  }
}

class _Part extends StatelessWidget {
  const _Part({
    required this.label,
    required this.points,
    required this.share,
    required this.note,
  });

  final String label;
  final int points;
  final double share;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final line = theme.textTheme.bodyMedium?.copyWith(
      fontSize: AppFontSize.label,
      height: 20 / 14,
    );
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Text(
                  label,
                  style: line?.copyWith(fontWeight: AppTypeTokens.weightLabel),
                ),
              ),
              Text(
                formatFullCount(points),
                semanticsLabel: '${formatFullCount(points)} points',
                style: line?.copyWith(
                  fontWeight: AppTypeTokens.weightUi,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: const BorderRadiusDirectional.horizontal(
              end: Radius.circular(5),
            ),
            child: ColoredBox(
              color: theme.colorScheme.surfaceContainerHighest,
              child: FractionallySizedBox(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: share,
                child: SizedBox(
                  height: 10,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.appColors.accentText,
                      borderRadius: const BorderRadiusDirectional.horizontal(
                        end: Radius.circular(5),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (note case final note?) ...[
            const SizedBox(height: AppSpacing.xs),
            Text(
              note,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: AppFontSize.small,
                height: 18 / 13,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
