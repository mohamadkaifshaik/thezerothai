import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/layout/app_card.dart';
import '../../../../../shared/widgets/primitives/display/app_status_pill.dart';
import '../../../../../shared/widgets/primitives/display/app_tile_icon.dart';
import '../../../domain/beacon_labels.dart';
import '../../beacon_icons.dart';
import '../shared/area_label.dart';
import 'my_plans_phone_card.dart';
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

/// One plan in a list. Plans and Explore draw the [PlanCard], the same at
/// every width.
///
/// [dense] is the compact row of "Your plans" (the designs' side box rows):
/// the activity tile, title, when, and the viewer's part. [compact] is the
/// row of My plans: the tile, the viewer's part in the eyebrow ("ORGANISING ·
/// COFFEE"), title and when, and the going count (or "Waiting") at the end.
///
/// The whole card is the tap target (>= 48 dp) and speaks title, when,
/// venue, the spots left or the status, and the viewer's part as one label. [selected]
/// marks the open plan in the band B list pane (tablet layout): a 2 dp
/// indicator outline and `selected` in semantics.
class BeaconRow extends StatelessWidget {
  const BeaconRow({
    super.key,
    required this.view,
    this.onTap,
    this.selected = false,
    this.dense = false,
    this.compact = false,
    this.proximity,
    this.scope,
    this.onJoined,
    this.past = false,
    this.requestCountRevision = 0,
    this.onRequests,
  });

  final pb.BeaconView view;
  final VoidCallback? onTap;
  final bool selected;
  final bool dense;
  final bool compact;

  /// Who the plan is for, spoken with the card ("Public", a community).
  final String? scope;
  final VoidCallback? onJoined;
  final bool past;
  final int requestCountRevision;
  final VoidCallback? onRequests;

  /// Where the plan's area sits relative to the area asked for (Explore
  /// Nearby rows): the area line reads "In your area", "Nearby: AREA" or
  /// "In CITY" instead of the area name.
  final pb.AreaProximity? proximity;

  @override
  Widget build(BuildContext context) {
    final b = view.beacon;
    final when = beaconWhenText(b);
    final status = b.status == pb.BeaconStatus.BEACON_STATUS_OPEN
        ? null
        : statusLabel(b.status);
    final badge = planViewerBadge(view.viewer);
    final area = b.hasArea() && showsAreaLabel(context, b.area)
        ? areaLabelText(b.area, proximity)
        : null;
    final spoken = [
      activityLabel(b.activity),
      b.title,
      if (!dense && !compact)
        scope ?? (b.communityId.isEmpty ? 'Public' : 'Community'),
      when,
      b.venue,
      ?area,
      // A plan that is not open says its state instead of its spots.
      status ?? planSpotsText(b),
      ?badge,
    ].join(', ');
    Widget spokenAs(Widget child) => Semantics(
      button: onTap != null,
      selected: selected ? true : null,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
      child: child,
    );
    if (dense) return spokenAs(_dense(context, badge, when));
    if (compact && MediaQuery.sizeOf(context).width < AppBreakpoints.mobile) {
      return MyPlansPhoneCard(
        view: view,
        viewerBadge: badge,
        semanticLabel: spoken,
        past: past,
        requestCountRevision: requestCountRevision,
        onOpen: onTap,
        onRequests: onRequests,
      );
    }
    if (compact) {
      return _compactCard(context, badge, when, spokenAs: spokenAs);
    }
    return PlanCard(
      view: view,
      badge: badge,
      proximity: proximity,
      selected: selected,
      onOpen: onTap,
      onJoined: onJoined,
      spoken: spoken,
    );
  }

  Widget _dense(BuildContext context, String? badge, String when) {
    final theme = Theme.of(context);
    final b = view.beacon;
    final row = InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.smd,
          ),
          child: Row(
            children: [
              AppTileIcon(icon: activityIcon(b.activity)),
              const SizedBox(width: AppSpacing.smd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall,
                    ),
                    Text(
                      when,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (badge != null) ...[
                const SizedBox(width: AppSpacing.sm),
                AppStatusPill(label: badge, tone: AppStatusTone.info),
              ],
            ],
          ),
        ),
      ),
    );
    return selected
        ? Material(color: context.appColors.selectedRow, child: row)
        : row;
  }

  /// My plans' row on a wide window: a card around [_compactBody].
  Widget _compactCard(
    BuildContext context,
    String? badge,
    String when, {
    required Widget Function(Widget child) spokenAs,
  }) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppPlansLayout.wideGutter,
      vertical: 6,
    ),
    child: AppCard(
      padding: EdgeInsets.zero,
      child: spokenAs(
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AppRadius.card),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: _compactBody(context, badge, when),
            ),
          ),
        ),
      ),
    ),
  );

  /// The eyebrow of My plans: the viewer's part, "ORGANISING · COFFEE" (the
  /// pill says "You're going"; the eyebrow, "Going"), else "PLAN · COFFEE".
  Widget _eyebrow(BuildContext context, String? badge) {
    final activity = activityLabel(view.beacon.activity);
    final part = badge == "You're going" ? 'Going' : badge;
    final text = part != null ? '$part · $activity' : 'Plan · $activity';
    return Text(
      text.toUpperCase(),
      style: AppTextStyles.eyebrow(Theme.of(context))
          .copyWith(color: context.appColors.accentText),
    );
  }

  /// My plans' row: the tile, the eyebrow, title and when, and the count at
  /// the end.
  Widget _compactBody(BuildContext context, String? badge, String when) {
    final theme = Theme.of(context);
    final b = view.beacon;
    final waiting =
        view.viewer.participantState ==
        pb.ParticipantState.PARTICIPANT_STATE_REQUESTED;
    final end = waiting
        ? 'Waiting'
        : b.status == pb.BeaconStatus.BEACON_STATUS_OPEN
        ? '${b.acceptedCount} going'
        : statusLabel(b.status);
    return Row(
      children: [
        AppTileIcon(
          icon: activityIcon(b.activity),
          size: AppPlansLayout.tileSize,
        ),
        const SizedBox(width: AppSpacing.smd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _eyebrow(context, badge),
              Text(
                b.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
              Text(
                when,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        AppStatusPill(
          label: end,
          tone: b.status == pb.BeaconStatus.BEACON_STATUS_ENDED
              ? AppStatusTone.danger
              : AppStatusTone.info,
        ),
      ],
    );
  }
}
