import 'package:material_ui/material_ui.dart';

import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../domain/beacon_labels.dart';
import '../shared/area_label.dart';
import 'plan_card.dart';

/// The viewer's part in a plan, as a list card says it: "Organising",
/// "Requested" or "You're going" (the designs' Plans list); null when none.
String? planViewerBadge(pb.ViewerState v) {
  if (v.canManage || v.role == pb.ViewerRole.VIEWER_ROLE_ORGANISER) {
    return 'Organising';
  }
  return switch (v.participantState) {
    pb.ParticipantState.PARTICIPANT_STATE_REQUESTED => 'Requested',
    pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED => "You're going",
    _ => null,
  };
}

/// What a card of [view] says to a screen reader; [scope] and [proximity] as in
/// [BeaconRow].
String planSpoken(
  BuildContext context,
  pb.BeaconView view, {
  String? scope,
  pb.AreaProximity? proximity,
}) {
  final b = view.beacon;
  return [
    activityLabel(b.activity),
    b.title,
    scope ?? (b.communityId.isEmpty ? 'Public' : 'Community'),
    beaconWhenText(b),
    b.venue,
    if (b.hasArea() && showsAreaLabel(context, b.area))
      areaLabelText(b.area, proximity),
    // A plan that is not open says its state instead of its spots.
    b.status == pb.BeaconStatus.BEACON_STATUS_OPEN
        ? planSpotsText(b)
        : statusLabel(b.status),
    ?planViewerBadge(view.viewer),
  ].join(', ');
}

/// One plan in a list: the [PlanCard], the same at every width.
///
/// The whole card is the tap target (>= 48 dp) and speaks title, when,
/// venue, the spots left or the status, and the viewer's part as one label.
class BeaconRow extends StatelessWidget {
  const BeaconRow({
    super.key,
    required this.view,
    this.onTap,
    this.proximity,
    this.scope,
    this.onJoined,
    this.margin = PlanCard.defaultMargin,
    this.coverHeight,
    this.action,
  });

  final pb.BeaconView view;
  final VoidCallback? onTap;

  /// Who the plan is for, spoken with the card ("Public", a community).
  final String? scope;
  final VoidCallback? onJoined;

  /// See [PlanCard.margin], [PlanCard.coverHeight] and [PlanCard.action].
  final EdgeInsetsGeometry margin;
  final double? coverHeight;
  final Widget? action;

  /// Where the plan's area sits relative to the area asked for (Explore
  /// Nearby rows): the area line reads "In your area", "Nearby: AREA" or
  /// "In CITY" instead of the area name.
  final pb.AreaProximity? proximity;

  @override
  Widget build(BuildContext context) {
    return PlanCard(
      margin: margin,
      view: view,
      badge: planViewerBadge(view.viewer),
      proximity: proximity,
      onOpen: onTap,
      onJoined: onJoined,
      coverHeight: coverHeight,
      action: action,
      spoken: planSpoken(context, view, scope: scope, proximity: proximity),
    );
  }
}
