import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../../../shared/format/calendar_day.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../beacons/presentation/beacons_error_messages.dart';
import '../../../beacons/presentation/bloc/community_plans_cubit.dart';
import '../../../beacons/presentation/widgets/cards/beacon_row.dart';
import '../../../beacons/presentation/widgets/cards/plan_day_heading.dart';
import '../../../beacons/presentation/widgets/shared/plan_skeletons.dart';

/// The Plans tab of a community: its plans to come, each under its day.
List<Widget> communityPlansSlivers({
  required CommunityPlansState state,
  required String communityName,
  required ValueChanged<beacons.BeaconView> onOpen,
  required VoidCallback onRetry,
  required VoidCallback onLoadMore,
  required VoidCallback onNewPlan,
}) {
  Widget box(Widget child) => SliverToBoxAdapter(child: child);
  if (state.loading) return [box(const PlanCardListSkeleton())];
  final error = state.error;
  if (state.views.isEmpty && !state.hasMore) {
    return [
      box(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
          child: error != null
              ? AppEmptyView(
                  icon: Icons.error_outline,
                  title: beaconsErrorMessage(error),
                  action: AppPillButton(
                    label: 'Retry',
                    compact: true,
                    onPressed: onRetry,
                  ),
                )
              : AppEmptyView(
                  icon: Icons.event_outlined,
                  title: 'No plans yet',
                  subtitle: 'Make one for the members of $communityName.',
                  action: AppPillButton(
                    label: 'New plan',
                    compact: true,
                    onPressed: onNewPlan,
                  ),
                ),
        ),
      ),
    ];
  }
  final now = DateTime.now();
  String? day;
  final rows = [
    for (final view in state.views) ...[
      if (formatDayHeading(view.beacon.startAt.toDateTime(), now)
          case final heading when heading != day)
        PlanDayHeading(day = heading, key: ValueKey('plans-$heading')),
      BeaconRow(
        key: ValueKey(view.beacon.beaconId),
        view: view,
        scope: communityName,
        onTap: () => onOpen(view),
        onJoined: onRetry,
      ),
    ],
  ];
  return [
    const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.sm)),
    SliverList.list(children: rows),
    if (error != null)
      box(
        AppNoticeBanner(message: beaconsErrorMessage(error), onRetry: onRetry),
      )
    else if (state.hasMore)
      box(
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Center(
            child: state.loadingMore
                ? const AppSpinner(size: AppIconSize.lg)
                : AppPillButton(
                    label: 'Load more',
                    variant: AppButtonVariant.text,
                    onPressed: onLoadMore,
                  ),
          ),
        ),
      ),
  ];
}
