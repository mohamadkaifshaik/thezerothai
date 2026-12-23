import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/states/app_tap_area.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../data/beacons_repository.dart';
import '../shared/beacon_status_pill.dart';
import 'plan_card_frame.dart';
import 'plan_date_tile.dart';

/// The phone My plans card. Request counts come from the same
/// organiser-only list as the Requests screen.
class MyPlansPhoneCard extends StatefulWidget {
  const MyPlansPhoneCard({
    super.key,
    required this.view,
    required this.viewerBadge,
    required this.semanticLabel,
    required this.past,
    required this.requestCountRevision,
    required this.onOpen,
    required this.onRequests,
  });

  final pb.BeaconView view;
  final String? viewerBadge;
  final String semanticLabel;
  final bool past;
  final int requestCountRevision;
  final VoidCallback? onOpen;
  final VoidCallback? onRequests;

  bool get showRequests =>
      onRequests != null &&
      !past &&
      view.viewer.canManage &&
      (view.beacon.status == pb.BeaconStatus.BEACON_STATUS_OPEN ||
          view.beacon.status == pb.BeaconStatus.BEACON_STATUS_FULL);

  @override
  State<MyPlansPhoneCard> createState() => _MyPlansPhoneCardState();
}

class _MyPlansPhoneCardState extends State<MyPlansPhoneCard> {
  Future<int?>? _requestCount;

  @override
  void initState() {
    super.initState();
    _requestCount = _loadRequests();
  }

  @override
  void didUpdateWidget(MyPlansPhoneCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.showRequests != widget.showRequests ||
        oldWidget.view.beacon.beaconId != widget.view.beacon.beaconId ||
        oldWidget.requestCountRevision != widget.requestCountRevision) {
      _requestCount = _loadRequests();
    }
  }

  Future<int?>? _loadRequests() => widget.showRequests
      ? _countRequests(
          context.read<BeaconsRepository>(),
          widget.view.beacon.beaconId,
        )
      : null;

  Future<int?> _countRequests(BeaconsRepository repository, String id) async {
    var count = 0;
    var token = '';
    try {
      do {
        final page = await repository.listParticipants(
          beaconId: id,
          filter: pb.ParticipantFilter.PARTICIPANT_FILTER_REQUESTED,
          limit: 50,
          pageToken: token,
        );
        count += page.participants.length;
        token = page.nextPageToken;
      } while (token.isNotEmpty);
    } on AppException {
      // A failed page leaves the total unknown. Refresh can retry the read.
      return null;
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final plan = widget.view.beacon;
    final start = plan.startAt.toDateTime().toLocal();
    final cancelled = plan.status == pb.BeaconStatus.BEACON_STATUS_CANCELLED;
    final past =
        !cancelled &&
        (widget.past || plan.status == pb.BeaconStatus.BEACON_STATUS_ENDED);
    final status = past
        ? 'Past'
        : switch (widget.viewerBadge) {
            "You're going" => 'Going',
            final badge => badge,
          };
    final text = theme.textTheme.bodyMedium!.copyWith(letterSpacing: 0);
    final ink = colors.onSurface;
    final secondary = light ? AppPalette.text2 : colors.onSurfaceVariant;
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(start),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final meta = past
        ? 'Ended · ${plan.acceptedCount} went'
        : plan.venue.isEmpty
        ? time
        : '$time · ${plan.venue}';
    final tone = switch (status) {
      'Requested' => AppTintTone.warning,
      'Past' => AppTintTone.neutral,
      _ => AppTintTone.accent,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Semantics(
        label: widget.semanticLabel,
        button: widget.onOpen != null,
        onTap: widget.onOpen,
        explicitChildNodes: true,
        child: PlanCardFrame(
          onTap: widget.onOpen,
          child: Padding(
            padding: PlanCardFrame.padding,
            child: Row(
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PlanDateTile(start: start, past: past || cancelled),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            ExcludeSemantics(
                              child: Text(
                                plan.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: text.copyWith(
                                  color: ink,
                                  fontSize: AppFontSize.row,
                                  fontWeight: FontWeight.w700,
                                  height: 1.25,
                                ),
                              ),
                            ),
                            const SizedBox(height: 2),
                            ExcludeSemantics(
                              child: Text(
                                meta,
                                style: text.copyWith(
                                  color: light
                                      ? AppPalette.mutedOnLight
                                      : secondary,
                                  fontSize: AppFontSize.small,
                                  height: 16 / 13,
                                ),
                              ),
                            ),
                            FutureBuilder(
                              future: _requestCount,
                              builder: (context, snapshot) => _badges(
                                status: status,
                                planStatus:
                                    cancelled ||
                                        (!past &&
                                            plan.status ==
                                                pb
                                                    .BeaconStatus
                                                    .BEACON_STATUS_FULL)
                                    ? plan.status
                                    : null,
                                count:
                                    snapshot.connectionState ==
                                        ConnectionState.done
                                    ? snapshot.data ?? 0
                                    : 0,
                                tone: tone,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Transform.flip(
                  flipX: Directionality.of(context) == TextDirection.rtl,
                  child: DzIcon(
                    DzIcons.chevronRight,
                    size: 18,
                    color: secondary,
                    strokeWidth: 2.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _badges({
    required String? status,
    required pb.BeaconStatus? planStatus,
    required int count,
    required AppTintTone tone,
  }) {
    if (status == null && planStatus == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (status != null)
            AppTintBadge(label: status, tone: tone, excludeSemantics: true),
          if (planStatus != null)
            ExcludeSemantics(child: BeaconStatusPill(status: planStatus)),
          if (count > 0)
            AppTapArea(
              child: InkWell(
                onTap: widget.onRequests,
                borderRadius: BorderRadius.circular(AppRadius.thumb),
                child: AppTintBadge(
                  label: count == 1 ? '1 request' : '$count requests',
                  tone: tone,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
