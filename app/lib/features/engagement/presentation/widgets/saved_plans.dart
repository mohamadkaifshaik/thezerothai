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
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../beacons/data/beacons_repository.dart';
import '../../../beacons/domain/beacons_feature_flag.dart';
import '../../../beacons/presentation/widgets/cards/beacon_row.dart';

/// Whether a saved plan has [query] in its title, its place or its organiser.
bool savedPlanMatches(pb.BeaconView view, String query) {
  final wanted = query.trim().toLowerCase();
  final plan = view.beacon;
  return [
    plan.title,
    plan.venue,
    plan.organiser.displayName,
    '@${plan.organiser.handle}',
  ].any((text) => text.toLowerCase().contains(wanted));
}

/// The plans on top of the Saved list. "Saved, starting soon" is the next one
/// within [horizon], saved itself or in a saved post (then one GetBeacon: the
/// post carries no seats). Under it every other saved plan when [all], else
/// the way to them. While searching, the plans that match and nothing else.
class SavedPlans extends StatefulWidget {
  const SavedPlans({
    super.key,
    required this.plans,
    required this.saved,
    required this.all,
    required this.onSeeAll,
    required this.onChanged,
    this.query = '',
    this.now = DateTime.now,
  });

  /// The saved plans, soonest first; while searching, the ones that match.
  final List<pb.BeaconView> plans;
  final List<posts.PostView> saved;

  /// The Plans chip: every plan. False: All.
  final bool all;
  final VoidCallback onSeeAll;

  /// A plan was opened and may have been taken off there.
  final VoidCallback onChanged;
  final String query;
  final DateTime Function() now;

  static const Duration horizon = Duration(days: 7);

  /// The next plan of [saved] that starts within [horizon], or null.
  static posts.BeaconPreview? nextOf(List<posts.PostView> saved, DateTime now) {
    posts.BeaconPreview? next;
    for (final view in saved) {
      final plan = view.post.beacon;
      if (view.withheld ||
          !view.post.hasBeacon() ||
          plan.unavailable ||
          !plan.hasStartAt() ||
          (plan.status != pb.BeaconStatus.BEACON_STATUS_OPEN &&
              plan.status != pb.BeaconStatus.BEACON_STATUS_FULL) ||
          !_soon(plan.startAt.toDateTime(), now)) {
        continue;
      }
      if (next == null ||
          plan.startAt.toDateTime().isBefore(next.startAt.toDateTime())) {
        next = plan;
      }
    }
    return next;
  }

  static bool _soon(DateTime start, DateTime now) =>
      !start.isBefore(now) && !start.isAfter(now.add(horizon));

  @override
  State<SavedPlans> createState() => _SavedPlansState();
}

class _SavedPlansState extends State<SavedPlans> {
  /// The plan of a post read for the card, and the id asked for.
  String? _id;
  pb.BeaconView? _view;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _choose();
  }

  @override
  void didUpdateWidget(SavedPlans oldWidget) {
    super.didUpdateWidget(oldWidget);
    _choose();
  }

  /// The next saved plan itself, when no saved post has an earlier one.
  pb.BeaconView? get _own => widget.plans
      .where(
        (v) => SavedPlans._soon(v.beacon.startAt.toDateTime(), widget.now()),
      )
      .firstOrNull;

  void _choose() {
    final own = _own;
    final post =
        widget.query.isEmpty && featureEnabledSnapshot(context, kFeatureBeacons)
        ? SavedPlans.nextOf(widget.saved, widget.now())
        : null;
    final id =
        post == null ||
            (own != null &&
                !post.startAt.toDateTime().isBefore(
                  own.beacon.startAt.toDateTime(),
                ))
        ? null
        : post.beaconId;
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

  Future<void> _open(pb.BeaconView view) async {
    await context.push(AppRouter.planPath(view.beacon.beaconId));
    if (mounted) widget.onChanged();
  }

  Widget _card(pb.BeaconView view) => BeaconRow(
    key: ValueKey('saved-plan-${view.beacon.beaconId}'),
    view: view,
    onTap: () => unawaited(_open(view)),
    onJoined: widget.onChanged,
  );

  @override
  Widget build(BuildContext context) {
    if (widget.query.isNotEmpty) {
      return Column(children: [for (final view in widget.plans) _card(view)]);
    }
    final next = _view ?? (_id == null ? _own : null);
    final others = [
      for (final view in widget.plans)
        if (view.beacon.beaconId != next?.beacon.beaconId) view,
    ];
    if (next == null && others.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('saved-plans'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (next != null) ...[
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
                    ?.copyWith(fontWeight: AppTypeTokens.weightUi),
              ),
            ),
          ),
          _card(next),
        ],
        if (widget.all)
          for (final view in others) _card(view)
        else if (others.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              child: AppPillButton(
                label: others.length == 1
                    ? 'See 1 ${next == null ? '' : 'more '}saved plan'
                    : 'See ${others.length} ${next == null ? '' : 'more '}'
                          'saved plans',
                variant: AppButtonVariant.text,
                compact: true,
                onPressed: widget.onSeeAll,
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.sm),
        const Divider(height: 1),
      ],
    );
  }
}
