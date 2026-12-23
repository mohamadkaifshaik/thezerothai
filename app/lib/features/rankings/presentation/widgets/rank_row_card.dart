import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../domain/ranking_models.dart';

/// Compact card row for a board entry: rank number (`=2` when tied), avatar,
/// display name, @handle, movement since the last refresh (▲3 / ▼2 / New /
/// —), and tabular points. The row reads as one sentence to a screen reader.
class RankRowCard extends StatelessWidget {
  const RankRowCard({
    super.key,
    required this.entry,
    required this.selected,
    required this.onTap,
    this.tied = false,
  });

  final LeaderboardEntry entry;
  final bool selected;
  final VoidCallback onTap;

  /// Another entry shares this rank.
  final bool tied;

  /// The screen-reader sentence for [entry].
  static String semanticsLabel(LeaderboardEntry entry, {bool tied = false}) {
    final pts = '${_ptsFmt.format(entry.totalPoints)} points';
    final move = entry.isNew
        ? 'new on the board'
        : switch (entry.movement) {
            0 => 'no change',
            1 => 'up 1 place',
            -1 => 'down 1 place',
            > 0 => 'up ${entry.movement} places',
            _ => 'down ${-entry.movement} places',
          };
    return 'Rank ${entry.rank}${tied ? ', tied' : ''}, ${entry.displayName}, '
        '@${entry.handle}, $pts, $move';
  }

  static final NumberFormat _ptsFmt = NumberFormat('#,##0');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final colors = context.appColors;
    final ptsLabel = '${_ptsFmt.format(entry.totalPoints)} pts';

    final (trendIcon, trendColor) = switch (entry.trend) {
      RankTrend.up => (Icons.arrow_drop_up_rounded, colors.positive),
      RankTrend.down => (Icons.arrow_drop_down_rounded, cs.error),
      RankTrend.flat => (Icons.remove_rounded, colors.text2),
    };
    final moveStyle = AppTextStyles.dzMeta(theme)
        .copyWith(color: trendColor, fontWeight: FontWeight.w600);
    final Widget movement = entry.isNew
        ? Text('New', style: moveStyle.copyWith(color: colors.text2))
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(trendIcon, size: AppIconSize.md, color: trendColor),
              if (entry.movement != 0)
                Text('${entry.movement.abs()}', style: moveStyle),
            ],
          );

    // At large text sizes the movement and points move under the handle,
    // so the name keeps its room.
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13.5;
    final trailing = Wrap(
      spacing: AppSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        movement,
        Text(
          ptsLabel,
          style: AppTextStyles.dzCount(theme).copyWith(
            fontWeight: FontWeight.w400,
            fontSize: AppFontSize.row,
            color: cs.onSurface,
          ),
        ),
      ],
    );
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: semanticsLabel(entry, tied: tied),
      child: Material(
        color: selected
            ? colors.selectedIndicator.withValues(alpha: 0.08)
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 72),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.smd,
            ),
            child: Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 44),
                  child: Text(
                    tied ? '=${entry.rank}' : '${entry.rank}',
                    style: AppTextStyles.dzCount(theme).copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 19,
                      color: cs.onSurface,
                    ),
                  ),
                ),
                AppAvatar(
                  url: entry.avatarUrl,
                  name: entry.displayName,
                  radius: 25,
                ),
                const SizedBox(width: AppSpacing.smd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        entry.displayName,
                        style: AppTextStyles.dzRowTitleS(theme).copyWith(
                          fontSize: AppFontSize.title,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '@${entry.handle}',
                        style: AppTextStyles.dzMeta(theme),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (stacked) ...[const SizedBox(height: 2), trailing],
                    ],
                  ),
                ),
                if (!stacked) ...[
                  const SizedBox(width: AppSpacing.sm),
                  trailing,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
