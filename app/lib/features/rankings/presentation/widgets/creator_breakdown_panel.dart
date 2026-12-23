import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/share/share_links.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/post/menus/post_share_menu.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../domain/ranking_models.dart';

/// Creator Score Breakdown panel: shown inside a modal bottom sheet / tablet
/// dialog on Mobile & Tablet, and persistently in the right column on Desktop.
class CreatorBreakdownPanel extends StatelessWidget {
  const CreatorBreakdownPanel({
    super.key,
    required this.entry,
    required this.regionLabel,
    required this.windowLabel,
    this.windowSlug = 'week',
    this.inSheet = false,
  });

  final LeaderboardEntry entry;
  final String regionLabel;
  final String windowLabel;
  final String windowSlug;
  final bool inSheet;

  static final NumberFormat _ptsFmt = NumberFormat('#,##0');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final colors = context.appColors;
    final b = entry.breakdown;
    final maxPts = [
      b.plansPoints,
      b.videosPoints,
      b.articlesPoints,
      b.postsPoints,
      1,
    ].reduce((a, c) => a > c ? a : c);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        inSheet ? AppSpacing.sm : AppSpacing.md,
        AppSpacing.md,
        inSheet ? AppSpacing.lg : AppSpacing.md,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(
                url: entry.avatarUrl,
                name: entry.displayName,
                radius: AppAvatarSize.lg.diameter / 2,
              ),
              const SizedBox(width: AppSpacing.smd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.displayName,
                      style: AppTextStyles.dzHeading(theme),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '@${entry.handle} · #${entry.rank} in $regionLabel',
                      style: AppTextStyles.dzMeta(theme),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${_ptsFmt.format(entry.totalPoints)} pts',
                    style: AppTextStyles.dzCount(theme).copyWith(
                      fontSize: AppFontSize.row,
                      fontWeight: FontWeight.w800,
                      color: colors.accentText,
                    ),
                  ),
                  Text(
                    windowLabel,
                    style: AppTextStyles.dzMeta(theme),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'SCORE BREAKDOWN',
            style: AppTextStyles.dzSectionCaps(theme),
          ),
          const SizedBox(height: AppSpacing.smd),
          _PillarBar(
            label: 'Plans (Check-ins · +25 pts)',
            points: b.plansPoints,
            fraction: b.plansPoints / maxPts,
            barColor: colors.selectedIndicator,
          ),
          const SizedBox(height: AppSpacing.sm),
          _PillarBar(
            label: 'Videos (Watch / Share · +8 pts)',
            points: b.videosPoints,
            fraction: b.videosPoints / maxPts,
            barColor: cs.primary,
          ),
          const SizedBox(height: AppSpacing.sm),
          _PillarBar(
            label: 'Articles / Microblogs (+6 pts)',
            points: b.articlesPoints,
            fraction: b.articlesPoints / maxPts,
            barColor: colors.warning,
          ),
          const SizedBox(height: AppSpacing.sm),
          _PillarBar(
            label: 'Posts & Media (+2 to +4 pts)',
            points: b.postsPoints,
            fraction: b.postsPoints / maxPts,
            barColor: cs.onSurfaceVariant,
          ),
          if (entry.activePlan != null) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppSpacing.smd),
              decoration: BoxDecoration(
                color: cs.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(AppRadius.tile),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'ACTIVE LOCAL PLAN',
                    style: AppTextStyles.dzSectionCaps(theme),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    entry.activePlan!.title,
                    style: AppTextStyles.dzRowTitleS(theme),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (entry.activePlan!.venue.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      entry.activePlan!.venue,
                      style: AppTextStyles.dzMeta(theme),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: AppSpacing.smd),
                  SizedBox(
                    width: double.infinity,
                    child: AppPillButton(
                      label: 'Join Plan',
                      onPressed: () {
                        if (inSheet) Navigator.of(context).pop();
                        context.push(
                          AppRouter.planPath(entry.activePlan!.beaconId),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.smd),
          Row(
            children: [
              Expanded(
                child: AppPillButton(
                  label: 'View Profile',
                  variant: AppButtonVariant.outline,
                  onPressed: () {
                    if (inSheet) Navigator.of(context).pop();
                    context.push(AppRouter.profilePath(entry.handle));
                  },
                ),
              ),
              if (ShareLinksScope.maybeOf(context) != null &&
                  entry.handle.isNotEmpty) ...[
                const SizedBox(width: AppSpacing.sm),
                Builder(
                  builder: (shareCtx) => AppPillButton(
                    label: 'Share Rank',
                    variant: AppButtonVariant.outline,
                    onPressed: () {
                      final links = ShareLinksScope.maybeOf(shareCtx);
                      if (links == null) return;
                      final url = links.creatorRankUrl(
                        entry.handle,
                        window: windowSlug,
                      );
                      unawaited(
                        showPostShareMenu(
                          shareCtx,
                          url: url,
                          nativeShare: links.nativeShare,
                          anchor: targetRectOf(shareCtx),
                          title: 'Share creator rank',
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _PillarBar extends StatelessWidget {
  const _PillarBar({
    required this.label,
    required this.points,
    required this.fraction,
    required this.barColor,
  });

  final String label;
  final int points;
  final double fraction;
  final Color barColor;

  static final NumberFormat _ptsFmt = NumberFormat('#,##0');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AppTextStyles.dzMeta(theme).copyWith(
                  color: cs.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${_ptsFmt.format(points)} pts',
              style: AppTextStyles.dzCount(theme),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: LinearProgressIndicator(
            value: fraction.clamp(0.0, 1.0),
            minHeight: 8,
            backgroundColor: cs.surfaceContainerHighest,
            valueColor: AlwaysStoppedAnimation<Color>(barColor),
          ),
        ),
      ],
    );
  }
}
