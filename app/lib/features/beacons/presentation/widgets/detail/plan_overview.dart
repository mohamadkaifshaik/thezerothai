import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/format/scheduled_time.dart';
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../../../shared/widgets/user/verified_badge.dart';
import '../../../domain/beacon_labels.dart';
import '../../beacon_icons.dart';
import '../cards/plan_card_frame.dart';
import '../form/plan_form.dart' show planLengthText;
import '../shared/area_label.dart';
import '../shared/beacon_status_pill.dart';
import 'plan_seats_card.dart';

/// The drawing of the plan's activity, [height] tall.
class PlanCover extends StatelessWidget {
  const PlanCover({super.key, required this.activity, required this.height});

  final pb.BeaconActivity activity;
  final double height;

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: height, child: AppScene(activityScene(activity)));
}

/// A plan as its page tells it: when, the title and the details, the seats,
/// the organiser and the facts. The Preview of a plan being written is the
/// same, with [titlePlaceholder] and [venuePlaceholder] for what is empty.
class PlanOverview extends StatelessWidget {
  const PlanOverview({
    super.key,
    required this.beacon,
    this.faces = const [],
    this.hosted = 0,
    this.showOrganiser = true,
    this.organiserAction,
    this.onPeople,
    this.goingPrivate = false,
    this.onCalendar,
    this.titlePlaceholder,
    this.venuePlaceholder,
  });

  final pb.Beacon beacon;

  /// The people going this viewer may see.
  final List<pb.Participant> faces;

  /// How many plans the organiser has hosted; 0 is not told.
  final int hosted;

  /// False when the organiser is not known (a preview without a profile).
  final bool showOrganiser;
  final Widget? organiserAction;

  /// Opens the list of people; null for a viewer who may not see it.
  final VoidCallback? onPeople;

  /// Says who may see the people going.
  final bool goingPrivate;

  /// Adds the plan to a calendar, from the button's place on the screen.
  final ValueChanged<Rect>? onCalendar;
  final String? titlePlaceholder;
  final String? venuePlaceholder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final untitled = beacon.title.isEmpty && titlePlaceholder != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.xs,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              planWhenText(
                beacon.startAt.toDateTime().toLocal(),
                use24Hour: MediaQuery.alwaysUse24HourFormatOf(context),
              ),
              key: const ValueKey('plan-when'),
              style: theme.textTheme.bodyLarge?.copyWith(
                color: context.appColors.accentText,
                fontSize: 15,
                height: 21 / 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (beacon.status != pb.BeaconStatus.BEACON_STATUS_OPEN &&
                beacon.status != pb.BeaconStatus.BEACON_STATUS_UNSPECIFIED)
              BeaconStatusPill(status: beacon.status),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Semantics(
          key: const ValueKey('plan-title'),
          header: true,
          child: Text(
            untitled ? titlePlaceholder! : beacon.title,
            style: AppTextStyles.dzHeroTitle(theme).copyWith(
              fontSize: phone ? 28 : 32,
              height: phone ? 33 / 28 : 37 / 32,
              color: untitled ? theme.colorScheme.onSurfaceVariant : null,
            ),
          ),
        ),
        if (beacon.details.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            beacon.details,
            style: AppTextStyles.dzBody(theme)
                .copyWith(color: context.appColors.text2, height: 24 / 16),
          ),
        ],
        if (beacon.hidden) ...[
          const SizedBox(height: _gap),
          const AppNoticeBanner(
            message: 'Hidden by moderation: only you can see this plan.',
          ),
        ],
        const SizedBox(height: _gap),
        PlanSeatsCard(
          beacon: beacon,
          faces: faces,
          onTap: onPeople,
          lines: [
            if (faces.isNotEmpty)
              goingSentence(
                faces.map(participantName).toList(),
                beacon.acceptedCount,
              ),
            if (goingPrivate) kPeopleListNote,
          ],
        ),
        if (showOrganiser) ...[
          const SizedBox(height: _gap),
          _Organiser(beacon: beacon, hosted: hosted, action: organiserAction),
        ],
        const SizedBox(height: _gap),
        _Facts(
          beacon: beacon,
          onCalendar: onCalendar,
          venuePlaceholder: venuePlaceholder,
        ),
      ],
    );
  }

  static const double _gap = 18;
}

class _Organiser extends StatelessWidget {
  const _Organiser({
    required this.beacon,
    required this.hosted,
    required this.action,
  });

  final pb.Beacon beacon;
  final int hosted;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final organiser = beacon.organiser;
    final name = planOrganiserName(beacon);
    final style = AppTextStyles.dzCardTitle(theme);
    final tick = verifiedKindOf(
      brand: organiser.verified,
      subscriber: organiser.subscriptionVerified,
    );
    return PlanCardFrame(
      onTap: null,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: LayoutBuilder(
          builder: (context, box) {
            // The name keeps its room: with large text the button goes under.
            final under =
                action != null &&
                box.maxWidth < 280 * MediaQuery.textScalerOf(context).scale(1);
            return Row(
              spacing: AppSpacing.smd,
              children: [
                AppAvatar(url: organiser.avatarUrl, name: name, radius: 24),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The name wraps first; the tick after it stays.
                      Row(
                        children: [
                          Flexible(child: Text(name, style: style)),
                          if (tick != null) ...[
                            const SizedBox(width: AppSpacing.xs),
                            VerifiedBadge(kind: tick, nameStyle: style),
                          ],
                        ],
                      ),
                      Text(switch (hosted) {
                        0 => 'Organiser',
                        1 => 'Organiser, hosted 1 plan',
                        _ => 'Organiser, hosted $hosted plans',
                      }, style: AppTextStyles.dzMeta(theme)),
                      if (under) ...[
                        const SizedBox(height: AppSpacing.sm),
                        action!,
                      ],
                    ],
                  ),
                ),
                if (action != null && !under) action!,
              ],
            );
          },
        ),
      ),
    );
  }
}

/// When, where, the cost, the chat and the kind of plan, one line each.
class _Facts extends StatelessWidget {
  const _Facts({
    required this.beacon,
    required this.onCalendar,
    required this.venuePlaceholder,
  });

  final pb.Beacon beacon;
  final ValueChanged<Rect>? onCalendar;
  final String? venuePlaceholder;

  @override
  Widget build(BuildContext context) {
    final b = beacon;
    final noVenue = b.venue.isEmpty && venuePlaceholder != null;
    final area = b.hasArea() && showsAreaLabel(context, b.area)
        ? areaLabelText(b.area)
        : null;
    final rows = [
      _Fact(
        icon: Icons.schedule_outlined,
        // The date in full; the line over the title may say "Tomorrow".
        title: formatScheduledTime(b.startAt.toDateTime().toLocal()),
        line: planLengthText(b.durationMinutes),
        action: onCalendar == null
            ? null
            : Builder(
                builder: (context) => AppPillButton(
                  label: 'Add to calendar',
                  variant: AppButtonVariant.text,
                  compact: true,
                  onPressed: () {
                    final box = context.findRenderObject()! as RenderBox;
                    onCalendar!(box.localToGlobal(Offset.zero) & box.size);
                  },
                ),
              ),
      ),
      _Fact(
        icon: Icons.place_outlined,
        title: noVenue ? venuePlaceholder! : b.venue,
        muted: noVenue,
        line: area == null
            ? kMeetingPointNote
            : '$area, a named place, never coordinates',
      ),
      if (b.cost != pb.BeaconCost.BEACON_COST_UNSPECIFIED)
        _Fact(
          icon: Icons.payments_outlined,
          title: costLabel(b.cost),
          line: 'Cost',
        ),
      if (b.chatPreference != pb.ChatPreference.CHAT_PREFERENCE_UNSPECIFIED)
        _Fact(
          icon: Icons.chat_bubble_outline,
          title: chatPreferenceLabel(b.chatPreference),
          line: 'Conversation',
        ),
      _Fact(
        icon: activityIcon(b.activity),
        title: activityLabel(b.activity),
        line: b.communityId.isEmpty ? 'Public plan' : 'Community plan',
      ),
    ];
    return PlanCardFrame(
      key: const ValueKey('plan-facts'),
      onTap: null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: _Fact.textStart),
            row,
          ],
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({
    required this.icon,
    required this.title,
    required this.line,
    this.muted = false,
    this.action,
  });

  final IconData icon;
  final String title;
  final String line;

  /// [title] is a stand-in for something not written yet.
  final bool muted;
  final Widget? action;

  static const double textStart = 56;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    return LayoutBuilder(
      builder: (context, box) {
        final under =
            box.maxWidth < 380 * MediaQuery.textScalerOf(context).scale(1);
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 11, 12, 11),
            child: Row(
              children: [
                Icon(icon, size: 22, color: quiet),
                const SizedBox(width: textStart - 18 - 22),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppTextStyles.dzRowTitleS(theme)
                            .copyWith(color: muted ? quiet : null),
                      ),
                      Text(line, style: AppTextStyles.dzMeta(theme)),
                      if (action != null && under)
                        // Its words line up with the lines above.
                        Transform.translate(
                          offset: Offset(
                            Directionality.of(context) == TextDirection.rtl
                                ? AppSpacing.sm
                                : -AppSpacing.sm,
                            0,
                          ),
                          child: action,
                        ),
                    ],
                  ),
                ),
                if (action != null && !under) action!,
              ],
            ),
          ),
        );
      },
    );
  }
}
