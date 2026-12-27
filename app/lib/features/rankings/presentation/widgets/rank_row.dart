import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../domain/ranking_models.dart';

/// What a place on a board says to a screen reader.
String rankSpoken(LeaderboardEntry entry, {bool tied = false}) {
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
      '@${entry.handle}, ${formatFullCount(entry.totalPoints)} points, $move';
}

/// One place on a board: the rank (`=2` when tied), who, their points and how
/// far they moved since the last update.
class RankRow extends StatelessWidget {
  const RankRow({
    super.key,
    required this.entry,
    required this.onTap,
    this.tied = false,
    this.marked = false,
  });

  final LeaderboardEntry entry;
  final VoidCallback onTap;

  /// Another entry shares this rank.
  final bool tied;

  /// The viewer's own row, or the one a page is about.
  final bool marked;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(1);
    final points = Text(
      formatFullCount(entry.totalPoints),
      style: theme.textTheme.titleSmall?.copyWith(
        fontSize: AppFontSize.body,
        fontWeight: AppTypeTokens.weightUi,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
    final move = _Movement(entry: entry);
    // At large text the points move under the handle: the name keeps its room.
    final stacked = scale > 1.35;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: rankSpoken(entry, tied: tied),
      onTap: onTap,
      child: Material(
        color: marked ? context.appColors.tealTint : Colors.transparent,
        child: AppInkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: 9,
            ),
            child: Row(
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 26),
                  child: Text(
                    tied ? '=${entry.rank}' : '${entry.rank}',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontSize: AppFontSize.row,
                      fontWeight: AppTypeTokens.weightDisplay,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.smd),
                AppAvatar(
                  url: entry.avatarUrl,
                  name: entry.displayName,
                  radius: 20,
                ),
                const SizedBox(width: AppSpacing.smd),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.displayName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: AppFontSize.body,
                          height: 20 / 15,
                          fontWeight: AppTypeTokens.weightUi,
                        ),
                      ),
                      Text(
                        '@${entry.handle}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: AppFontSize.small,
                          height: 18 / 13,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (stacked) Wrap(spacing: 12, children: [points, move]),
                    ],
                  ),
                ),
                if (!stacked) ...[
                  const SizedBox(width: AppSpacing.smd),
                  points,
                  const SizedBox(width: AppSpacing.smd),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 34),
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      widthFactor: 1,
                      child: move,
                    ),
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

class _Movement extends StatelessWidget {
  const _Movement({required this.entry});

  final LeaderboardEntry entry;

  @override
  Widget build(BuildContext context) {
    if (entry.isNew) {
      return const AppTintBadge(label: 'New', tone: AppTintTone.info);
    }
    final theme = Theme.of(context);
    final moved = entry.movement;
    final color = moved > 0
        ? context.appColors.accentText
        : theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 2,
      children: [
        if (moved != 0)
          DzIcon(
            moved > 0 ? DzIcons.chevronUp : DzIcons.chevronDown,
            size: 14,
            color: color,
          ),
        Text(
          '${moved.abs()}',
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: AppFontSize.small,
            color: color,
            fontWeight: moved == 0
                ? AppTypeTokens.weightBody
                : AppTypeTokens.weightUi,
          ),
        ),
      ],
    );
  }
}
