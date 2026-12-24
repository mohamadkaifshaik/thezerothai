import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/context_pane.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../beacons/presentation/beacons_error_messages.dart';
import '../../../beacons/presentation/bloc/past_plans_cubit.dart';
import '../../../beacons/presentation/widgets/cards/beacon_row.dart';
import '../../../beacons/presentation/widgets/cards/plan_day_heading.dart';
import '../../../beacons/presentation/widgets/cards/plan_day_list.dart';
import '../../../beacons/presentation/widgets/shared/plan_skeletons.dart';

/// Over the next plan of someone else.
const kHostingNextTitle = 'Hosting next';

/// The next plan of a profile's owner, above their posts.
class HostingNext extends StatelessWidget {
  const HostingNext({
    super.key,
    required this.view,
    required this.onOpen,
    required this.onJoined,
  });

  final beacons.BeaconView view;
  final VoidCallback onOpen;
  final VoidCallback onJoined;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.xs),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const PlanDayHeading(kHostingNextTitle),
        BeaconRow(view: view, onTap: onOpen, onJoined: onJoined),
        const SizedBox(height: AppSpacing.sm),
        const Divider(height: 1),
      ],
    ),
  );
}

/// The same plan in the side column of a wide window.
class HostingNextCard extends StatelessWidget {
  const HostingNextCard({
    super.key,
    required this.view,
    required this.onOpen,
    required this.onJoined,
  });

  final beacons.BeaconView view;
  final VoidCallback onOpen;
  final VoidCallback onJoined;

  @override
  Widget build(BuildContext context) => ContextPaneCard(
    title: kHostingNextTitle,
    child: BeaconRow(
      view: view,
      onTap: onOpen,
      onJoined: onJoined,
      margin: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.md,
      ),
    ),
  );
}

/// The Plans tab of a profile: the public plans they host, to come by day,
/// then the ones that are over.
class ProfilePlansSliver extends StatelessWidget {
  const ProfilePlansSliver({
    super.key,
    required this.upcoming,
    required this.upcomingError,
    required this.past,
    required this.own,
    required this.handle,
    required this.onRetry,
    required this.onOpen,
    required this.onNewPlan,
  });

  /// Null until they are read, or when that failed ([upcomingError]).
  final List<beacons.BeaconView>? upcoming;
  final AppException? upcomingError;
  final PastPlansCubit past;
  final bool own;
  final String handle;

  /// Reads both lists again.
  final VoidCallback onRetry;
  final ValueChanged<beacons.BeaconView> onOpen;
  final VoidCallback onNewPlan;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<PastPlansCubit, PastPlansState>(
        bloc: past,
        builder: (context, state) {
          final next = upcoming;
          final error = upcomingError ?? state.error;
          Widget box(Widget child) => SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: child,
            ),
          );
          if (error == null && (next == null || state.loading)) {
            return const SliverToBoxAdapter(child: PlanCardListSkeleton());
          }
          if ((next ?? const []).isEmpty && state.views.isEmpty) {
            return box(
              error != null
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
                      title: own
                          ? "You haven't hosted a plan yet"
                          : "@$handle hasn't hosted a plan yet",
                      subtitle: 'Public plans are listed here.',
                      action: own
                          ? AppPillButton(
                              label: 'New plan',
                              compact: true,
                              onPressed: onNewPlan,
                            )
                          : null,
                    ),
            );
          }
          return SliverPadding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            sliver: SliverList.list(
              children: [
                ...planCardsByDay(
                  next ?? const [],
                  onOpen: onOpen,
                  onJoined: onRetry,
                ),
                if (state.views.isNotEmpty) ...[
                  const PlanDayHeading('Past plans'),
                  for (final view in state.views)
                    BeaconRow(
                      key: ValueKey(view.beacon.beaconId),
                      view: view,
                      onTap: () => onOpen(view),
                    ),
                ],
                if (error != null)
                  AppNoticeBanner(
                    message: beaconsErrorMessage(error),
                    onRetry: onRetry,
                  ),
              ],
            ),
          );
        },
      );
}
