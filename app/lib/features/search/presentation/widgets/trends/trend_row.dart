import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/format/ordinal.dart';
import '../../../../../shared/format/view_count.dart';
import '../../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../../shared/widgets/primitives/display/app_facepile.dart';
import '../../../data/search_repository.dart' show Trend;

/// One trend: its place (the first three in the accent colour), the tag and
/// how many posts use it. The whole row opens the tag's results.
///
/// [detailed] adds what changed since yesterday ("up from 9th", "new today")
/// and the faces of people who use it; a side card has no room for them. A
/// trend without a rank is the newest hashtag: it has no place or count yet,
/// and says "Just posted".
class TrendRow extends StatelessWidget {
  const TrendRow({
    super.key,
    required this.trend,
    required this.onTap,
    this.detailed = false,
    this.beside = false,
    this.gap,
  });

  final Trend trend;
  final VoidCallback onTap;
  final bool detailed;

  /// In a box: smaller, and the place in one colour.
  final bool beside;

  /// The room above and below it; 10, or [besideGap] in a box.
  final double? gap;

  /// The room above and below each trend of a box, and of the box where the
  /// trends lead (Explore's own).
  static const double besideGap = 5;
  static const double leadingGap = 7;

  /// The last place that stands out.
  static const _podium = 3;

  String get _line {
    if (trend.rank == 0) return 'Just posted';
    final posts = postsCountText(trend.postCount.toInt());
    final before = trend.previousRank;
    if (!detailed || !trend.hasPreviousRank() || before == trend.rank) {
      return posts;
    }
    return switch (before) {
      0 => '$posts, new today',
      _ when before > trend.rank => '$posts, up from ${formatOrdinal(before)}',
      _ => '$posts, down from ${formatOrdinal(before)}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final ranked = trend.rank > 0;
    final line = _line;
    return Semantics(
      button: true,
      label: [
        if (ranked) 'Number ${trend.rank}',
        '#${trend.tag}',
        line,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: AppInkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: gap ?? (beside ? besideGap : 10),
            ),
            child: Row(
              children: [
                if (ranked) ...[
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      minWidth: beside
                          ? 18
                          : AppExplorePeopleLayout.trendRankWidth,
                    ),
                    child: Text(
                      '${trend.rank}',
                      textAlign: beside ? TextAlign.start : TextAlign.center,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontSize: beside ? 15 : 20,
                        height: beside ? 20 / 15 : 24 / 20,
                        fontWeight: AppTypeTokens.weightDisplay,
                        color: !beside && trend.rank <= _podium
                            ? context.appColors.accentText
                            : muted,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: beside
                        ? AppSpacing.smd
                        : AppExplorePeopleLayout.trendRankGap,
                  ),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '#${trend.tag}',
                        style: beside
                            ? AppTextStyles.dzRowTitleS(theme)
                            : AppTextStyles.dzRowTitle(theme),
                      ),
                      Text(
                        line,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
                if (detailed && trend.people.isNotEmpty) ...[
                  const SizedBox(width: AppSpacing.sm),
                  AppFacepile(
                    items: [
                      for (final person in trend.people)
                        AppFacepileItem(
                          url: person.avatarUrl,
                          name: person.displayName.isEmpty
                              ? person.handle
                              : person.displayName,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
