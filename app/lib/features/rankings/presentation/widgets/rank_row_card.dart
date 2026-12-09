import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../domain/ranking_models.dart';

/// Compact card row for Ranks #4 – #10 with rank number, avatar, display name,
/// @handle, trend indicator (▲ / ▼ / —), and tabular points.
class RankRowCard extends StatelessWidget {
  const RankRowCard({
    super.key,
    required this.entry,
    required this.selected,
    required this.onTap,
  });

  final LeaderboardEntry entry;
  final bool selected;
  final VoidCallback onTap;

  static final NumberFormat _ptsFmt = NumberFormat('#,##0');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final colors = context.appColors;
    final ptsLabel = '${_ptsFmt.format(entry.totalPoints)} pts';

    final (trendIcon, trendColor) = switch (entry.trend) {
      RankTrend.up => (Icons.trending_up_rounded, colors.positive),
      RankTrend.down => (Icons.trending_down_rounded, cs.error),
      RankTrend.flat => (Icons.remove_rounded, colors.text2),
    };

    return Semantics(
      button: true,
      label:
          'Rank ${entry.rank}, ${entry.displayName}, @${entry.handle}, $ptsLabel',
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
                  SizedBox(
                    width: 44,
                    child: Text(
                      '${entry.rank}',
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
                          style: AppTextStyles.dzRowTitleS(
                            theme,
                          ).copyWith(fontSize: 17, fontWeight: FontWeight.w700),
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
                      ],
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Icon(trendIcon, size: AppIconSize.md, color: trendColor),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    ptsLabel,
                    style: AppTextStyles.dzCount(theme).copyWith(
                      fontWeight: FontWeight.w400,
                      fontSize: 16,
                      color: cs.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    );
  }
}
