import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/feature_flags.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/context_pane.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../beacons/data/beacons_repository.dart';
import '../../../beacons/domain/beacons_feature_flag.dart';
import '../../../beacons/presentation/widgets/cards/plan_line.dart';

/// The most communities asked for their plans, and the most plans shown.
const _asked = 3;
const _rows = 3;

/// "Plans in your communities": their next plans, soonest first.
///
/// One `ListBeacons` for each of the first [_asked] of [communities] that say
/// they have plans this week, and none when nobody does. Nothing while loading,
/// when it fails, without plans and without `beacons`.
class CommunityPlansCard extends StatefulWidget {
  const CommunityPlansCard({super.key, required this.communities});

  final List<pb.Community> communities;

  @override
  State<CommunityPlansCard> createState() => _CommunityPlansCardState();
}

class _CommunityPlansCardState extends State<CommunityPlansCard> {
  List<String> _ids = const [];
  List<beacons.BeaconView> _plans = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didUpdateWidget(CommunityPlansCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    unawaited(_load());
  }

  Future<void> _load() async {
    final repository = context.read<BeaconsRepository?>();
    if (repository == null ||
        !featureEnabledSnapshot(context, kFeatureBeacons)) {
      return;
    }
    final ids = [
      for (final c in widget.communities)
        if (c.plansThisWeek > 0) c.communityId,
    ].take(_asked).toList();
    if (listEquals(ids, _ids)) return;
    _ids = ids;
    final pages = await Future.wait([
      for (final id in ids)
        repository
            .listBeacons(communityId: id, limit: _rows)
            .then((page) => page.views)
            .onError<AppException>((_, _) => const <beacons.BeaconView>[]),
    ]);
    if (!mounted || !identical(ids, _ids)) return;
    final all = [for (final page in pages) ...page]
      ..sort(
        (a, b) => a.beacon.startAt.toDateTime().compareTo(
          b.beacon.startAt.toDateTime(),
        ),
      );
    setState(() => _plans = all.take(_rows).toList());
  }

  @override
  Widget build(BuildContext context) => _plans.isEmpty
      ? const SizedBox.shrink()
      : ContextPaneCard(
          key: const ValueKey('community-plans'),
          title: 'Plans in your communities',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final view in _plans)
                PlanLine(
                  key: ValueKey(view.beacon.beaconId),
                  view: view,
                  onTap: () =>
                      context.push(AppRouter.planPath(view.beacon.beaconId)),
                ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        );
}
