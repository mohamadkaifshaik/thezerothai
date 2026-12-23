import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/icons/dz_icon_data.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/display/app_facepile.dart';
import '../../../../../shared/widgets/primitives/display/app_status_pill.dart';
import '../../../data/beacons_repository.dart';
import '../../../domain/beacon_labels.dart';
import '../shared/area_label.dart';
import '../shared/beacon_status_pill.dart';
import '../detail/quick_join.dart';
import 'plan_card_frame.dart';
import 'plan_date_tile.dart';

/// The card for the phone's main Plans list.
class PlansPhoneCard extends StatelessWidget {
  const PlansPhoneCard({
    super.key,
    required this.view,
    required this.scope,
    required this.badge,
    required this.showArea,
    required this.onOpen,
    required this.spokenAs,
    this.onJoined,
    this.proximity,
  });

  final pb.BeaconView view;
  final String scope;
  final String? badge;
  final bool showArea;
  final VoidCallback? onOpen;

  /// Set, the card offers Join to everyone who may ask; null, only the one-tap
  /// join the server allows.
  final VoidCallback? onJoined;

  /// See `BeaconRow.proximity`.
  final pb.AreaProximity? proximity;
  final Widget Function(Widget) spokenAs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final surface = light ? AppPalette.white : colors.surfaceContainer;
    final bodyInk = light
        ? AppPalette.phoneSecondaryInk
        : colors.onSurfaceVariant;
    final body = theme.textTheme.bodyMedium!.copyWith(letterSpacing: 0);
    final plan = view.beacon;
    final action = _action(context);
    final attendance = ExcludeSemantics(
      child: Row(
        children: [
          if (plan.acceptedCount > 0 &&
              (view.viewer.canManage || view.viewer.canLeave))
            _PlanAttendeeAvatars(view: view, ring: surface),
          Flexible(
            child: Text(
              '${plan.acceptedCount}/${plan.openSpots} going',
              style: body.copyWith(
                color: bodyInk,
                fontSize: AppFontSize.small,
                fontWeight: FontWeight.w600,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: PlanCardFrame(
        onTap: onOpen,
        child: Stack(
          children: [
            Positioned.fill(child: spokenAs(const SizedBox.expand())),
            Padding(
              padding: PlanCardFrame.padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ExcludeSemantics(child: _overview(context, body, bodyInk)),
                  const SizedBox(height: 12),
                  if (action == null)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 38),
                      child: attendance,
                    )
                  else
                    LayoutBuilder(
                      builder: (context, box) => Row(
                        children: [
                          Expanded(child: attendance),
                          const SizedBox(width: 10),
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: box.maxWidth / 2,
                            ),
                            child: action,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget? _action(BuildContext context) {
    if (badge case final label?) {
      return AppStatusPill(label: label, tone: AppStatusTone.info);
    }
    final joins = onJoined == null
        ? showsQuickJoin(context, view.viewer)
        : view.viewer.canRequest;
    return joins
        ? PlanQuickJoinPill(
            key: ValueKey('quick-join-${view.beacon.beaconId}'),
            view: view,
            onJoined: onJoined,
          )
        : null;
  }

  Widget _overview(BuildContext context, TextStyle body, Color bodyInk) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final plan = view.beacon;
    final start = plan.startAt.toDateTime().toLocal();
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(start),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final metadata = body.copyWith(
      color: colors.onSurfaceVariant,
      fontSize: AppFontSize.small,
      fontWeight: FontWeight.w400,
      height: 1.3,
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PlanDateTile(start: start),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 4,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: light
                          ? AppPalette.lightContainerHigh
                          : colors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(AppRadius.tag),
                    ),
                    child: Text(
                      '${activityLabel(plan.activity)} · $scope',
                      style: body.copyWith(
                        color: bodyInk,
                        fontSize: AppFontSize.caption,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                  ),
                  if (plan.status != pb.BeaconStatus.BEACON_STATUS_OPEN)
                    BeaconStatusPill(status: plan.status),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                plan.title,
                style: body.copyWith(
                  color: colors.onSurface,
                  fontSize: AppFontSize.row,
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  _fact(DzIcons.clock, time, metadata),
                  if (plan.venue.isNotEmpty)
                    _fact(DzIcons.mapPin, plan.venue, metadata),
                ],
              ),
              if (showArea) AreaLabel(area: plan.area, proximity: proximity),
            ],
          ),
        ),
      ],
    );
  }

  Widget _fact(DzIconData icon, String label, TextStyle style) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      DzIcon(icon, size: 14, color: style.color),
      const SizedBox(width: 6),
      Flexible(child: Text(label, style: style)),
    ],
  );
}

/// Attendee identities are returned only to the organiser and accepted
/// attendees. The permission-checked read runs when a visible card needs it.
class _PlanAttendeeAvatars extends StatefulWidget {
  const _PlanAttendeeAvatars({required this.view, required this.ring});

  final pb.BeaconView view;
  final Color ring;

  @override
  State<_PlanAttendeeAvatars> createState() => _PlanAttendeeAvatarsState();
}

class _PlanAttendeeAvatarsState extends State<_PlanAttendeeAvatars> {
  late Future<List<pb.Participant>> _attendees;

  @override
  void initState() {
    super.initState();
    _attendees = _load();
  }

  @override
  void didUpdateWidget(_PlanAttendeeAvatars oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.view.beacon;
    final current = widget.view.beacon;
    if (previous.beaconId != current.beaconId ||
        previous.acceptedCount != current.acceptedCount ||
        previous.updatedAt != current.updatedAt) {
      _attendees = _load();
    }
  }

  Future<List<pb.Participant>> _load() async {
    try {
      final page = await context.read<BeaconsRepository>().listParticipants(
        beaconId: widget.view.beacon.beaconId,
        filter: pb.ParticipantFilter.PARTICIPANT_FILTER_ACCEPTED,
        limit: 2,
      );
      return page.participants;
    } on AppException {
      return const [];
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _attendees,
      builder: (context, snapshot) {
        final attendees = snapshot.connectionState == ConnectionState.done
            ? snapshot.data ?? const <pb.Participant>[]
            : const <pb.Participant>[];
        if (attendees.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsetsDirectional.only(end: 10),
          child: AppFacepile(
            key: const ValueKey('plans-attendee-avatars'),
            ringColor: widget.ring,
            items: [
              for (final p in attendees)
                AppFacepileItem(
                  url: p.user.avatarUrl,
                  name: p.user.displayName.isEmpty
                      ? p.user.handle
                      : p.user.displayName,
                ),
            ],
          ),
        );
      },
    );
  }
}
