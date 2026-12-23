import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import '../../../beacons/data/beacons_repository.dart';
import '../../../beacons/domain/beacons_feature_flag.dart';
import '../../../beacons/presentation/widgets/cards/beacon_row.dart';

/// "Saved, starting soon": the next plan among the saved posts, when it
/// starts within [horizon]. One GetBeacon per plan shown (the post carries no
/// seats and no answer); a plan that cannot be read draws nothing.
class SavedNextPlan extends StatefulWidget {
  const SavedNextPlan({
    super.key,
    required this.saved,
    this.now = DateTime.now,
  });

  final List<posts.PostView> saved;
  final DateTime Function() now;

  static const Duration horizon = Duration(days: 7);

  /// The id of the plan to show, or null.
  static String? nextOf(List<posts.PostView> saved, DateTime now) {
    posts.BeaconPreview? next;
    for (final view in saved) {
      final plan = view.post.beacon;
      if (view.withheld ||
          !view.post.hasBeacon() ||
          plan.unavailable ||
          !plan.hasStartAt() ||
          (plan.status != pb.BeaconStatus.BEACON_STATUS_OPEN &&
              plan.status != pb.BeaconStatus.BEACON_STATUS_FULL)) {
        continue;
      }
      final start = plan.startAt.toDateTime();
      if (start.isBefore(now) || start.isAfter(now.add(horizon))) continue;
      if (next == null || start.isBefore(next.startAt.toDateTime())) {
        next = plan;
      }
    }
    return next?.beaconId;
  }

  @override
  State<SavedNextPlan> createState() => _SavedNextPlanState();
}

class _SavedNextPlanState extends State<SavedNextPlan> {
  String? _id;
  pb.BeaconView? _view;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _choose();
  }

  @override
  void didUpdateWidget(SavedNextPlan oldWidget) {
    super.didUpdateWidget(oldWidget);
    _choose();
  }

  void _choose() {
    final id = featureEnabledSnapshot(context, kFeatureBeacons)
        ? SavedNextPlan.nextOf(widget.saved, widget.now())
        : null;
    if (id == _id) return;
    _id = id;
    _view = null;
    if (id != null) unawaited(_load(id));
  }

  Future<void> _load(String id) async {
    try {
      final view = await context.read<BeaconsRepository>().getBeacon(id);
      if (mounted && _id == id) setState(() => _view = view);
    } on AppException {
      // The post itself is in the list below.
    }
  }

  @override
  Widget build(BuildContext context) {
    final view = _view;
    if (view == null) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('saved-next-plan'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            14,
            AppSpacing.md,
            AppSpacing.xs,
          ),
          child: Semantics(
            header: true,
            child: Text(
              'Saved, starting soon',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        BeaconRow(
          view: view,
          onTap: () =>
              unawaited(context.push(AppRouter.planPath(view.beacon.beaconId))),
        ),
        const SizedBox(height: AppSpacing.sm),
        const Divider(height: 1),
      ],
    );
  }
}
