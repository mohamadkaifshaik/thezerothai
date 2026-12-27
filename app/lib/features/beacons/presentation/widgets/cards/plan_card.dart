import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../domain/beacon_labels.dart';
import '../../beacon_icons.dart';
import '../detail/plan_overview.dart' show PlanCover;
import '../detail/quick_join.dart';
import '../shared/area_label.dart';
import '../shared/beacon_status_pill.dart';
import 'plan_card_frame.dart';
import 'plan_seats.dart';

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
      radius: coverHeight == null ? AppRadius.card : AppRadius.field,
      child: coverHeight == null ? _body(context) : _next(context),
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

  Widget _body(BuildContext context) => Padding(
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
  );

  /// The plan that matters most: its drawing across the card, and under it
  /// the facts in three lines with the action beside them.
  Widget _next(BuildContext context) {
    final theme = Theme.of(context);
    final plan = view.beacon;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 2,
      children: [
        Text(
          planWhenText(
            plan.startAt.toDateTime().toLocal(),
            use24Hour: MediaQuery.alwaysUse24HourFormatOf(context),
          ),
          style: AppTextStyles.dzMeta(theme).copyWith(
            color: context.appColors.accentText,
            fontWeight: AppTypeTokens.weightUi,
          ),
        ),
        Text(
          plan.title,
          style: AppTextStyles.dzRowTitle(theme).copyWith(height: 21 / 16),
        ),
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Wrap(
            spacing: AppSpacing.sm,
            runSpacing: 3,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PlanSeats(view: view, size: 18),
              if (plan.status == pb.BeaconStatus.BEACON_STATUS_OPEN)
                Text(planSpotsText(plan), style: AppTextStyles.dzMeta(theme))
              else
                BeaconStatusPill(status: plan.status),
            ],
          ),
        ),
      ],
    );
    // At large text the action goes under the facts.
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    final action = _action();
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.field),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PlanCover(activity: plan.activity, height: coverHeight!),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: AppSpacing.smd,
            ),
            child: large
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      ExcludeSemantics(child: words),
                      ?action,
                    ],
                  )
                : Row(
                    spacing: 12,
                    children: [
                      Expanded(child: ExcludeSemantics(child: words)),
                      ?action,
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _facts(BuildContext context) {
    final theme = Theme.of(context);
    final plan = view.beacon;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.field),
          child: SizedBox.square(
            dimension: _scene,
            child: AppScene(activityScene(plan.activity)),
          ),
        ),
        const SizedBox(width: 14),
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
                  fontWeight: AppTypeTokens.weightUi,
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
                style: theme.textTheme.titleMedium?.copyWith(height: 22 / 17),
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
        PlanSeats(view: view),
        if (open)
          Text(
            planSpotsText(plan),
            style: theme.textTheme.bodySmall?.copyWith(
              color: context.appColors.text2,
              fontWeight: AppTypeTokens.weightLabel,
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
      final part = view.viewer.participantState;
      return AppTintBadge(
        label: label,
        tone: part == pb.ParticipantState.PARTICIPANT_STATE_REQUESTED
            ? AppTintTone.neutral
            : AppTintTone.accent,
        icon: part == pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED
            ? DzIcons.check
            : null,
        excludeSemantics: true,
      );
    }
    if (!view.viewer.canRequest) return null;
    return PlanQuickJoinPill(
      key: ValueKey('quick-join-${view.beacon.beaconId}'),
      view: view,
      onJoined: onJoined,
    );
  }
}
