import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../domain/ranking_models.dart';

/// Sticky "Your Rank" bar pinned at the bottom of the Rankings screen.
/// Shows the user's current rank, score, distance to Top 10, and `+ Host Plan`
/// CTA when opted in; or an opt-in CTA that opens the city picker when not yet
/// opted in.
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
      headline = 'Join regional rankings';
      subtitle = 'Show your profile on the board.';
    } else if (viewer.rank > 0) {
      headline = 'Your rank: #${viewer.rank}';
      final pts = '${_ptsFmt.format(viewer.totalPoints)} pts';
      final gap = viewer.pointsToTop10 > 0
          ? ' · ${_ptsFmt.format(viewer.pointsToTop10)} to Top 10'
          : '';
      subtitle = '${viewer.regionLabel} · $pts$gap';
    } else {
      headline = 'Unranked in ${viewer.regionLabel}';
      subtitle = 'Host a plan or post to start earning points';
    }

    final cs = theme.colorScheme;
    // At large text sizes the button moves under the text.
    final stacked = MediaQuery.textScalerOf(context).scale(10) > 13.5;
    final Widget text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          headline,
          style: AppTextStyles.dzRowTitleS(theme).copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: cs.onSurface,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          style: AppTextStyles.dzMeta(theme)
              .copyWith(fontSize: AppFontSize.body, color: colors.text2),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
    final Widget button = viewer.optedIn
        ? AppPillButton(
            label: '+ Host Plan',
            compact: true,
            onPressed: onHostPlan,
          )
        : AppPillButton(
            label: 'Opt in',
            compact: true,
            busy: submittingRegion,
            onPressed: submittingRegion ? null : onOptIn,
          );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: cs.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(AppRadius.card),
          border: Border.all(color: colors.uiBorder),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  text,
                  const SizedBox(height: AppSpacing.sm),
                  button,
                ],
              )
            : Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: AppSpacing.sm),
                  button,
                ],
              ),
      ),
    );
  }
}
