import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../data/search_repository.dart' show Trend;

/// One trending hashtag (X's trend row): a grey "N - Trending" meta
/// line (the rank), the bold `#tag`, and a grey "N posts" line. The whole row is
/// one button (>= 48dp) that calls [onTap] (it opens the tag's results). Grows
/// with the text scale; the tag wraps to two lines before it is cut.
///
/// [ranked] is Explore's look (the Explore reference): the plain rank number
/// in front, the bold tag over "1.8M posts", a hairline under the row (not
/// drawn under the last one, [last]). The default is the compact side
/// card's row.
class TrendRow extends StatelessWidget {
  const TrendRow({
    super.key,
    required this.trend,
    required this.onTap,
    this.ranked = false,
    this.last = false,
    this.kicker,
  });

  final Trend trend;
  final VoidCallback onTap;
  final bool ranked;

  /// The last row of a ranked list: no hairline under it.
  final bool last;

  /// The Latest row's small label above the tag ("Latest", "Just posted"). With it the row has no rank
  /// and no post count (a newest hashtag has no count yet).
  final String? kicker;

  /// "1.2K posts", "1 post".
  static String postsLabel(int count) =>
      count == 1 ? '1 post' : '${NumberFormat.compact().format(count)} posts';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final count = trend.postCount.toInt();
    final kicked = kicker;
    final texts = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (kicked != null)
          Text(
            kicked,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        if (kicked == null && !ranked)
          Text(
            '${trend.rank} · Trending',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
        Text(
          '#${trend.tag}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        if (kicked == null)
          Text(
            postsLabel(count),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(color: muted),
          ),
      ],
    );
    final side = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
        ? AppExplorePeopleLayout.trendPaddingPhone
        : AppExplorePeopleLayout.trendPaddingWide;
    return Semantics(
      button: true,
      label: kicked != null
          ? '$kicked, #${trend.tag}'
          : 'Trending number ${trend.rank}, #${trend.tag}, ${postsLabel(count)}',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: ranked && !last
                  ? Border(
                      bottom: BorderSide(
                        color: theme.colorScheme.outlineVariant,
                      ),
                    )
                  : null,
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.minTapTarget,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: ranked ? side : AppSpacing.md,
                  vertical: AppSpacing.sm,
                ),
                child: ranked
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (kicked != null)
                            Expanded(child: texts)
                          else ...[
                            ConstrainedBox(
                              constraints: const BoxConstraints(
                                minWidth: AppExplorePeopleLayout.trendRankWidth,
                              ),
                              child: Text(
                                trend.rank.toString(),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const SizedBox(
                              width: AppExplorePeopleLayout.trendRankGap,
                            ),
                            Expanded(child: texts),
                          ],
                        ],
                      )
                    : texts,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
