import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/network/app_exception.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/display/app_facepile.dart';
import '../../../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../../../shared/widgets/primitives/display/app_seats.dart';
import '../../../../../shared/widgets/primitives/display/app_status_pill.dart';
import '../../../data/beacons_repository.dart';
import '../../../domain/beacon_labels.dart';
import '../../beacon_icons.dart';
import '../detail/plan_overview.dart' show PlanCover;
import '../detail/quick_join.dart';
import '../shared/area_label.dart';
import '../shared/beacon_status_pill.dart';
import 'plan_card_frame.dart';

/// The plan card of a list, the same at every width: a drawing of the
/// activity, when, what and where, then the open seats with how many are left
/// and the viewer's part ([badge]) or "Ask to join".
///
/// To a screen reader the card is one button that says [spoken], and the
/// action is a button of its own inside it.
class PlanCard extends StatelessWidget {
  const PlanCard({
    super.key,
    required this.view,
    required this.badge,
    required this.spoken,
    required this.onOpen,
    this.onJoined,
    this.proximity,
    this.margin = defaultMargin,
    this.coverHeight,
    this.action,
  });

  final pb.BeaconView view;
  final String? badge;
  final String spoken;
  final VoidCallback? onOpen;

  /// Called once a request went through; null reloads the plans of the
  /// session, if there is one.
  final VoidCallback? onJoined;

  /// See `BeaconRow.proximity`.
  final pb.AreaProximity? proximity;

  /// Around the card; two cards side by side share the gutter between them.
  final EdgeInsetsGeometry margin;

  /// The drawing across the top at this height, for the plan that matters
  /// most; null: small, beside the facts.
  final double? coverHeight;

  /// In place of [badge] or "Ask to join".
  final Widget? action;
  static const EdgeInsetsGeometry defaultMargin = EdgeInsets.symmetric(
    horizontal: AppPlansLayout.wideGutter,
    vertical: 6,
  );

  /// The drawing's side.
  static const double _scene = 76;

  @override
  Widget build(BuildContext context) {
    final card = PlanCardFrame(
      onTap: onOpen,
      child: _withCover(
        Padding(
          padding: PlanCardFrame.padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ExcludeSemantics(child: _facts(context)),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ExcludeSemantics(child: _seats(context)),
                  ?_action(),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: margin,
      child: Semantics(
        button: onOpen != null,
        label: spoken,
        onTap: onOpen,
        child: card,
      ),
    );
  }

  Widget _withCover(Widget body) => switch (coverHeight) {
    final height? => ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.card),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PlanCover(activity: view.beacon.activity, height: height),
          body,
        ],
      ),
    ),
    null => body,
  };

  Widget _facts(BuildContext context) {
    final theme = Theme.of(context);
    final plan = view.beacon;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (coverHeight == null) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.field),
            child: SizedBox.square(
              dimension: _scene,
              child: AppScene(activityScene(plan.activity)),
            ),
          ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 3,
            children: [
              Text(
                planWhenText(
                  plan.startAt.toDateTime().toLocal(),
                  use24Hour: MediaQuery.alwaysUse24HourFormatOf(context),
                ),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: context.appColors.accentText,
                  fontWeight: FontWeight.w700,
                  height: 18 / 14,
                ),
              ),
              Text(
                plan.title,
                // Large text takes more lines, so the title stays whole.
                maxLines: MediaQuery.textScalerOf(context).scale(1) >= 1.5
                    ? 4
                    : 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.dzCardTitle(theme)
                    .copyWith(fontSize: AppFontSize.heading),
              ),
              if (plan.venue.isNotEmpty)
                Text(
                  plan.venue,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppTextStyles.dzMeta(theme),
                ),
              if (plan.hasArea())
                AreaLabel(area: plan.area, proximity: proximity),
            ],
          ),
        ),
      ],
    );
  }

  Widget _seats(BuildContext context) {
    final theme = Theme.of(context);
    final plan = view.beacon;
    final open = plan.status == pb.BeaconStatus.BEACON_STATUS_OPEN;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        _PlanSeats(view: view),
        if (open)
          Text(
            planSpotsText(plan),
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.appColors.text2,
              fontWeight: FontWeight.w600,
            ),
          )
        else
          BeaconStatusPill(status: plan.status),
      ],
    );
  }

  Widget? _action() {
    if (action != null) return action;
    if (badge case final label?) {
      return AppStatusPill(label: label, tone: AppStatusTone.info);
    }
    if (!view.viewer.canRequest) return null;
    return PlanQuickJoinPill(
      key: ValueKey('quick-join-${view.beacon.beaconId}'),
      view: view,
      onJoined: onJoined,
    );
  }
}

/// The seats of a plan. The host always has a face; the people going have one
/// only for the host and for each other, as the server decides: their names
/// are read when such a card is shown, and never asked for otherwise.
class _PlanSeats extends StatefulWidget {
  const _PlanSeats({required this.view});

  final pb.BeaconView view;

  @override
  State<_PlanSeats> createState() => _PlanSeatsState();
}

class _PlanSeatsState extends State<_PlanSeats> {
  List<pb.Participant> _going = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_PlanSeats old) {
    super.didUpdateWidget(old);
    final before = old.view.beacon;
    final now = widget.view.beacon;
    if (before.beaconId != now.beaconId ||
        before.acceptedCount != now.acceptedCount ||
        before.updatedAt != now.updatedAt) {
      if (before.beaconId != now.beaconId) _going = const [];
      _load();
    }
  }

  Future<void> _load() async {
    final view = widget.view;
    final maySee = view.viewer.canManage || view.viewer.canLeave;
    if (!maySee || view.beacon.acceptedCount == 0) return;
    try {
      final page = await context.read<BeaconsRepository>().listParticipants(
        beaconId: view.beacon.beaconId,
        filter: pb.ParticipantFilter.PARTICIPANT_FILTER_ACCEPTED,
        // The seats drawn beside the host's.
        limit: kAppSeatsMax - 1,
      );
      if (!mounted || widget.view.beacon.beaconId != view.beacon.beaconId) {
        return;
      }
      setState(() => _going = page.participants);
    } on AppException {
      // The seats stay without faces.
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.view.beacon;
    String nameOf(String name, String handle) => name.isEmpty ? handle : name;
    return AppSeats(
      // The host's seat is not one of the plan's open spots.
      total: plan.openSpots + 1,
      taken: plan.acceptedCount + 1,
      faces: [
        AppFacepileItem(
          url: plan.organiser.avatarUrl,
          name: nameOf(plan.organiser.displayName, plan.organiser.handle),
        ),
        for (final p in _going)
          AppFacepileItem(
            url: p.user.avatarUrl,
            name: nameOf(p.user.displayName, p.user.handle),
          ),
      ],
    );
  }
}
