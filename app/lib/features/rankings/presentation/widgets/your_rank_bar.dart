import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/app_avatar.dart';
import '../../../../shared/widgets/primitives/app_pill_button.dart';
import '../../domain/ranking_models.dart';

/// Sticky "Your Rank" bar pinned at the bottom of the Rankings screen.
/// Shows the user's current rank, score, distance to Top 10, and `+ Host Plan`
/// CTA when opted in; or a 1-tap opt-in CTA pre-filled from `LocationService`
/// when not yet opted in.
class YourRankBar extends StatelessWidget {
  const YourRankBar({
    super.key,
    required this.viewer,
    required this.viewerName,
    required this.viewerAvatarUrl,
    required this.submittingRegion,
    required this.onHostPlan,
    required this.onOptIn,
  });

  final ViewerRank viewer;
  final String viewerName;
  final String viewerAvatarUrl;
  final bool submittingRegion;
  final VoidCallback onHostPlan;
  final VoidCallback onOptIn;

  static final NumberFormat _ptsFmt = NumberFormat('#,##0');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;

    final String headline;
    final String subtitle;
    if (!viewer.optedIn) {
      headline = viewer.suggestedCityName.isNotEmpty
          ? 'Join ${viewer.suggestedCityName} Rankings'
          : 'Join Regional Rankings';
      subtitle = 'Opt in to appear on District, State & Country boards';
    } else if (viewer.rank > 0) {
      headline = '#${viewer.rank} Your Rank in';
      final pts = '${_ptsFmt.format(viewer.totalPoints)} pts';
      final gap = viewer.pointsToTop10 > 0
          ? ' · ${_ptsFmt.format(viewer.pointsToTop10)} to Top 10'
          : '';
      subtitle = '${viewer.regionLabel} · $pts$gap';
    } else {
      headline = 'Unranked in ${viewer.regionLabel}';
      subtitle = 'Host a plan or post to start earning points';
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.navBarSurface,
        border: Border(
          top: BorderSide(color: AppPalette.hairlineDark, width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.smd,
      ),
      child: Row(
        children: [
          AppAvatar(
            url: viewerAvatarUrl,
            name: viewerName.isEmpty ? 'You' : viewerName,
            radius: AppAvatarSize.row.diameter / 2,
          ),
          const SizedBox(width: AppSpacing.smd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  headline,
                  style: AppTextStyles.dzRowTitleS(
                    theme,
                  ).copyWith(color: AppPalette.pearl),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTextStyles.dzMeta(
                    theme,
                  ).copyWith(color: AppPalette.mutedOnDark),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          if (viewer.optedIn)
            AppPillButton(
              label: '+ Host Plan',
              compact: true,
              onPressed: onHostPlan,
            )
          else
            AppPillButton(
              label: 'Opt In',
              compact: true,
              busy: submittingRegion,
              onPressed: submittingRegion ? null : onOptIn,
            ),
        ],
      ),
    );
  }
}
