import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/feature_flags/feature_flags.dart';
import '../../../../../core/router/app_router.dart';
import '../../../../../core/widgets/shell/context_pane.dart';
import '../../../domain/beacons_feature_flag.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../bloc/beacons_cubit.dart';
import '../../bloc/beacons_state.dart';
import '../../bloc/plans_session.dart';
import 'plan_line.dart';

/// The side column's plans to join: the first [rows] of the app's hoisted
/// `/plans` list ([PlansSession.list]) as [PlanLine]s and "See plans" to
/// `/plans`. It sends at most the one call the Plans page sends too
/// (`ensureLoaded`: nothing when the list was loaded already).
///
/// The list is of the viewer's area once they chose one, and only then do the
/// words say "nearby". Draws nothing without `beacons`, while loading, empty
/// or failed (a secondary box has no error state), or when the list was
/// switched to a community, an activity or a day.
class UpcomingPlansCard extends StatefulWidget {
  const UpcomingPlansCard({
    super.key,
    required this.session,
    this.nearbyTitle = 'Happening nearby',
    this.title = 'Upcoming plans',
    this.rows = 3,
  });

  final PlansSession session;

  /// The title over plans of the viewer's area, and over any others.
  final String nearbyTitle;
  final String title;
  final int rows;

  @override
  State<UpcomingPlansCard> createState() => _UpcomingPlansCardState();
}

class _UpcomingPlansCardState extends State<UpcomingPlansCard> {
  @override
  void initState() {
    super.initState();
    if (!featureEnabledSnapshot(context, kFeatureBeacons)) return;
    unawaited(widget.session.list.ensureLoaded());
  }

  @override
  Widget build(BuildContext context) {
    if (!isFeatureEnabled(context, kFeatureBeacons)) {
      return const SizedBox.shrink();
    }
    return ListenableBuilder(
      listenable: widget.session.changes,
      builder: (context, _) {
        final cubit = widget.session.list;
        return BlocBuilder<BeaconsCubit, BeaconsState>(
          bloc: cubit,
          builder: (context, state) {
            if (state.status != BeaconsLoad.ready ||
                state.views.isEmpty ||
                !(state.selected.isPublic || state.selected.isNearby) ||
                state.activity !=
                    pb.BeaconActivity.BEACON_ACTIVITY_UNSPECIFIED) {
              return const SizedBox.shrink();
            }
            return ContextPaneCard(
              key: const ValueKey('upcoming-plans'),
              rows: PlanLine.gap,
              title: state.selected.isNearby
                  ? widget.nearbyTitle
                  : widget.title,
              actionLabel: 'See plans',
              onAction: () => context.go(AppRouter.plansPath),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final view in state.views.take(widget.rows))
                    PlanLine(
                      key: ValueKey(view.beacon.beaconId),
                      view: view,
                      onTap: () => context.push(
                        AppRouter.planPath(view.beacon.beaconId),
                      ),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
