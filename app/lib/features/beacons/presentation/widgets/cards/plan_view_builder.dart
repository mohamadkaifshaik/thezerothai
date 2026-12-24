import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/feature_flags/feature_flags.dart';
import '../../../../../core/router/app_router.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../data/beacons_repository.dart';
import '../../../domain/beacons_feature_flag.dart';
import '../../bloc/plans_session.dart';

/// [builder] over the plan [beaconId] as the viewer may see it, for a page
/// that only knows its id (a group chat, a link in a message): null while it
/// loads (`loading`), without an id, and for a plan the viewer may not see or
/// that is gone. Plans off asks nothing.
///
/// One read per plan a minute, however often it is drawn
/// ([PlansSession.view]).
class PlanViewBuilder extends StatefulWidget {
  const PlanViewBuilder({
    super.key,
    required this.beaconId,
    required this.builder,
  });

  /// '' for none.
  final String beaconId;
  final Widget Function(
    BuildContext context,
    pb.BeaconView? plan, {
    required bool loading,
  })
  builder;

  @override
  State<PlanViewBuilder> createState() => _PlanViewBuilderState();
}

class _PlanViewBuilderState extends State<PlanViewBuilder> {
  pb.BeaconView? _plan;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(PlanViewBuilder old) {
    super.didUpdateWidget(old);
    if (old.beaconId == widget.beaconId) return;
    _plan = null;
    _loading = false;
    unawaited(_load());
  }

  Future<void> _load() async {
    final id = widget.beaconId;
    if (id.isEmpty || !plansOn(context)) return;
    final session = context.read<PlansSession?>();
    final repository = context.read<BeaconsRepository?>();
    if (session == null && repository == null) return;
    _loading = true;
    pb.BeaconView? plan;
    try {
      plan = await (session?.view(id) ?? repository!.getBeacon(id));
    } on Object {
      // Not for this viewer, gone, or offline: drawn without it.
    }
    if (!mounted || widget.beaconId != id) return;
    setState(() {
      _plan = plan;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _plan, loading: _loading);
}

/// Whether the viewer has plans, read once; false in a tree without a session.
bool plansOn(BuildContext context) {
  try {
    return featureEnabledSnapshot(context, kFeatureBeacons);
  } on ProviderNotFoundException {
    return false;
  }
}

/// Opens the page of the plan [beaconId].
void openPlan(BuildContext context, String beaconId) =>
    unawaited(context.push<void>(AppRouter.planPath(beaconId)));
