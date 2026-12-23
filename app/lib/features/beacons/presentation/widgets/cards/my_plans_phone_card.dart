import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/states/app_tap_area.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../data/beacons_repository.dart';
import '../shared/beacon_status_pill.dart';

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
  static const _radius = BorderRadius.all(Radius.circular(AppRadius.cardSmall));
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
    final tile = light
        ? switch (status) {
            'Past' => AppPalette.lightContainerHigh,
            'Organising' => switch (plan.activity) {
              pb.BeaconActivity.BEACON_ACTIVITY_STUDY =>
                AppPalette.drawerTileBlue,
              _ => AppPalette.welcomePlanGreen,
            },
            _ => AppPalette.planOverviewLight,
          }
        : colors.surfaceContainerHighest;
    final locale = Localizations.localeOf(context).toString();
    final time = MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(start),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    final meta = past
        ? 'Ended · ${plan.acceptedCount} went'
        : plan.venue.isEmpty
        ? time
        : '$time · ${plan.venue}';
    final badgeStyle = text.copyWith(
      fontSize: AppFontSize.caption,
      fontWeight: FontWeight.w700,
      height: 1.25,
    );
    final (badgeFill, badgeInk) = switch (status) {
      'Going' when light => (AppPalette.drawerTileTeal, AppPalette.tealText),
      'Requested' when light => (
        AppPalette.warningSurfaceLight,
        AppPalette.amberOnLight,
      ),
      'Past' when light => (AppPalette.lightContainerHigh, AppPalette.text2),
      'Organising' =>
        light
            ? (AppPalette.navy, AppPalette.white)
            : (colors.onSurface, colors.surface),
      _ => (colors.surfaceContainerHighest, colors.onSurface),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Material(
        color: light ? AppPalette.white : colors.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: _radius,
          side: BorderSide(
            color: light
                ? AppPalette.lightContainerHighest
                : colors.outlineVariant,
          ),
        ),
        child: Semantics(
          label: widget.semanticLabel,
          button: widget.onOpen != null,
          onTap: widget.onOpen,
          explicitChildNodes: true,
          child: InkWell(
            onTap: widget.onOpen,
            excludeFromSemantics: true,
            borderRadius: _radius,
            child: AppTapAreaHost(
              child: Padding(
                padding: const EdgeInsets.all(15),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _dateTile(start, locale, text, tile, ink, secondary),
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
                                    style: badgeStyle.copyWith(color: badgeInk),
                                    fill: badgeFill,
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
        ),
      ),
    );
  }

  Widget _dateTile(
    DateTime start,
    String locale,
    TextStyle text,
    Color tile,
    Color ink,
    Color secondary,
  ) => ExcludeSemantics(
    child: Container(
      constraints: const BoxConstraints(minWidth: 52, minHeight: 56),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: tile,
        borderRadius: BorderRadius.circular(AppRadius.tile),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            DateFormat.MMM(locale).format(start).toUpperCase(),
            style: text.copyWith(
              color: secondary,
              fontSize: AppFontSize.badge,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
          Text(
            DateFormat('dd', locale).format(start),
            style: text.copyWith(
              color: ink,
              fontSize: AppFontSize.heading,
              fontWeight: FontWeight.w800,
              height: 1,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _badges({
    required String? status,
    required pb.BeaconStatus? planStatus,
    required int count,
    required TextStyle style,
    required Color fill,
  }) {
    if (status == null && planStatus == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          if (status != null)
            ExcludeSemantics(child: _pill(status, style, fill)),
          if (planStatus != null)
            ExcludeSemantics(child: BeaconStatusPill(status: planStatus)),
          if (count > 0)
            AppTapArea(
              child: InkWell(
                onTap: widget.onRequests,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: _pill(
                  count == 1 ? '1 request' : '$count requests',
                  style,
                  fill,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _pill(String label, TextStyle style, Color fill) => Ink(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(AppRadius.md),
    ),
    child: Text(label, style: style),
  );
}
