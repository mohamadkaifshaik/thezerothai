import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/states/app_tap_area.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/format/calendar_day.dart';
import '../../../../../shared/format/scheduled_time.dart';
import '../../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../../../shared/widgets/user/verified_badge.dart';
import '../../../domain/beacon_labels.dart';
import '../../../domain/beacon_text_rules.dart';
import '../../../domain/beacons_feature_flag.dart';
import '../../beacon_people_screen.dart' show kPeopleListNote;
import '../shared/area_label.dart';

Color planDetailDivider(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
    ? AppPalette.lightContainerHighest
    : Theme.of(context).colorScheme.outlineVariant;

String planOrganiserName(pb.Beacon beacon) =>
    beacon.organiser.displayName.isEmpty
    ? '@${beacon.organiser.handle}'
    : beacon.organiser.displayName;

int planSpotsLeft(pb.Beacon beacon) =>
    (beacon.openSpots - beacon.acceptedCount).clamp(0, beacon.openSpots);

/// The screen 14 body. The route owns the request draft and all mutations.
class PlanDetailPhone extends StatelessWidget {
  const PlanDetailPhone({
    super.key,
    required this.beacon,
    required this.faces,
    required this.showGoingNote,
    this.organiserAction,
    this.onPeople,
    this.note,
    this.hostAction,
  });

  final pb.Beacon beacon;
  final List<pb.Participant> faces;
  final bool showGoingNote;
  final Widget? organiserAction;
  final VoidCallback? onPeople;
  final Widget? note;
  final Widget? hostAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final organiser = beacon.organiser;
    final name = planOrganiserName(beacon);
    final verified = verifiedKindOf(
      brand: organiser.verified,
      subscriber: organiser.subscriptionVerified,
    );
    final border = Border.all(color: planDetailDivider(context));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Overview(beacon),
        const SizedBox(height: 16),
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerLowest,
            border: border,
            borderRadius: BorderRadius.circular(AppRadius.cardSmall),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
            child: LayoutBuilder(
              builder: (context, constraints) => Row(
                children: [
                  AppAvatar(
                    url: organiser.avatarUrl,
                    name: name,
                    radius: 22,
                    fallbackTint: AppPalette.communityAvatarPurple,
                    fallbackFontSize: 16,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // The name wraps first; the tick after it stays.
                        Row(
                          children: [
                            Flexible(
                              child: Text(name, style: _valueStyle(theme)),
                            ),
                            if (verified != null) ...[
                              const SizedBox(width: AppSpacing.xs),
                              VerifiedBadge(
                                kind: verified,
                                nameStyle: _valueStyle(theme),
                              ),
                            ],
                          ],
                        ),
                        Text('Organiser', style: _metaStyle(theme)),
                      ],
                    ),
                  ),
                  if (organiserAction != null) ...[
                    const SizedBox(width: 12),
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth * .42,
                      ),
                      child: organiserAction!,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (beacon.hidden) ...[
          const SizedBox(height: 16),
          const AppNoticeBanner(
            message: 'Hidden by moderation: only you can see this plan.',
          ),
        ],
        if (beacon.details.isNotEmpty) ...[
          const SizedBox(height: 20),
          _heading(theme, 'Details'),
          const SizedBox(height: 6),
          Text(
            beacon.details,
            style: AppTextStyles.dzBody(theme)
                .copyWith(color: context.appColors.text2),
          ),
        ],
        const SizedBox(height: 20),
        _Going(
          count: beacon.acceptedCount,
          faces: faces,
          showPrivacyNote: showGoingNote,
          onTap: onPeople,
        ),
        if (note != null) ...[const SizedBox(height: 20), note!],
        if (beacon.chatPreference !=
            pb.ChatPreference.CHAT_PREFERENCE_UNSPECIFIED) ...[
          const SizedBox(height: 16),
          Text(
            'Chat: ${chatPreferenceLabel(beacon.chatPreference)}',
            style: _metaStyle(theme),
          ),
        ],
        ?hostAction,
      ],
    );
  }
}

TextStyle _valueStyle(ThemeData theme) =>
    AppTextStyles.dzRowTitleS(theme).copyWith(height: 18 / 15);

TextStyle _metaStyle(ThemeData theme) =>
    AppTextStyles.dzMeta(theme).copyWith(height: 16 / 13);

Widget _heading(ThemeData theme, String text) => Semantics(
  header: true,
  child: Text(
    text,
    style: AppTextStyles.dzCardTitle(theme).copyWith(height: 20 / 16),
  ),
);

class _Overview extends StatelessWidget {
  const _Overview(this.beacon);

  final pb.Beacon beacon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final light = theme.brightness == Brightness.light;
    final b = beacon;
    final start = b.startAt.toDateTime().toLocal();
    final minutes = b.durationMinutes;
    final hours = minutes ~/ 60;
    final duration = minutes % 60 == 0 && hours > 0
        ? '$hours ${hours == 1 ? 'hr' : 'hrs'}'
        : '$minutes min';
    final hasArea =
        b.hasArea() &&
        b.area.name.isNotEmpty &&
        showsAreaLabel(context, b.area);
    final ownCost = b.cost == pb.BeaconCost.BEACON_COST_EVERYONE_PAYS_OWN;
    final when = _Fact(
      label: 'WHEN',
      value: formatWeekday(start),
      secondary: '${formatScheduledClock(start)} · $duration',
    );
    final where = _Fact(
      label: 'WHERE',
      value: hasArea ? b.area.name : b.venue,
      secondary: hasArea && b.venue != b.area.name ? b.venue : null,
    );
    final cost = _Fact(
      label: 'COST',
      value: ownCost ? 'Pay for yourself' : costLabel(b.cost),
    );
    final spots = _Fact(
      label: 'SPOTS',
      value: '${planSpotsLeft(b)} of ${b.openSpots} open',
    );
    return Container(
      key: const ValueKey('plan-hero'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: light
            ? AppPalette.planOverviewLight
            : theme.colorScheme.surfaceContainerHigh,
        border: Border.all(color: planDetailDivider(context)),
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _Tag(activityLabel(b.activity), activity: true),
              _Tag(b.communityId.isEmpty ? 'Public' : 'Community'),
              if (b.status != pb.BeaconStatus.BEACON_STATUS_OPEN)
                _Tag(statusLabel(b.status)),
            ],
          ),
          const SizedBox(height: 12),
          Semantics(
            key: const ValueKey('plan-title'),
            header: true,
            child: Text(
              b.title,
              style: AppTextStyles.dzHeroTitle(theme)
                  .copyWith(fontVariations: const [FontVariation('opsz', 14)]),
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoColumns =
                  constraints.maxWidth >=
                  240 * MediaQuery.textScalerOf(context).scale(1);
              if (!twoColumns) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [when, where, cost, spots],
                );
              }
              Widget pair(Widget left, Widget right) => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Expanded(child: left),
                  Expanded(child: right),
                ],
              );
              return Column(
                spacing: 12,
                children: [pair(when, where), pair(cost, spots)],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.label, {this.activity = false});

  final String label;
  final bool activity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 28),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: ShapeDecoration(
        color: theme.colorScheme.surfaceContainerLowest,
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          if (activity)
            const DecoratedBox(
              decoration: BoxDecoration(
                color: AppPalette.teal,
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(dimension: 8),
            ),
          Flexible(
            child: Text(
              label,
              style: _metaStyle(theme).copyWith(
                color: activity
                    ? theme.colorScheme.onSurface
                    : context.appColors.text2,
                fontWeight: activity ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value, this.secondary});

  final String label;
  final String value;
  final String? secondary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyles.dzFieldLabel(theme).copyWith(height: 15 / 12),
        ),
        const SizedBox(height: 2),
        Text(value, style: _valueStyle(theme).copyWith(height: 19 / 15)),
        if (secondary != null)
          Text(
            secondary!,
            style: AppTextStyles.dzSubtitle(theme)
                .copyWith(color: context.appColors.text2, height: 17 / 14),
          ),
      ],
    );
  }
}

class _Going extends StatelessWidget {
  const _Going({
    required this.count,
    required this.faces,
    required this.showPrivacyNote,
    this.onTap,
  });

  final int count;
  final List<pb.Participant> faces;
  final bool showPrivacyNote;
  final VoidCallback? onTap;

  static const _placeholderTints = [
    AppPalette.welcomeParticipantRose,
    AppPalette.welcomeParticipantSlate,
    AppPalette.welcomeParticipantSage,
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = (onTap == null ? count : faces.length).clamp(0, 3);
    final heading = 'Going · $count';
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(theme, heading),
        if (visible > 0 || showPrivacyNote) ...[
          const SizedBox(height: 8),
          Row(
            key: visible > 0 ? const ValueKey('plan-going-faces') : null,
            spacing: visible > 0 ? 10 : 0,
            children: [
              if (visible > 0)
                SizedBox(
                  width: 38 + (visible - 1) * 28,
                  height: 38,
                  child: Stack(
                    children: [
                      for (var i = 0; i < visible; i++)
                        Positioned(
                          left: i * 28,
                          child: Container(
                            width: 38,
                            height: 38,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.surface,
                              shape: BoxShape.circle,
                            ),
                            child: onTap == null
                                ? DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: _placeholderTints[i],
                                      shape: BoxShape.circle,
                                    ),
                                  )
                                : AppAvatar(
                                    url: faces[i].user.avatarUrl,
                                    name: faces[i].user.displayName.isEmpty
                                        ? faces[i].user.handle
                                        : faces[i].user.displayName,
                                    radius: 17,
                                  ),
                          ),
                        ),
                    ],
                  ),
                ),
              if (showPrivacyNote)
                Expanded(
                  child: Text(kPeopleListNote, style: _metaStyle(theme)),
                ),
            ],
          ),
        ],
      ],
    );
    return Semantics(
      key: const ValueKey('plan-people-card'),
      button: onTap != null,
      child: onTap == null
          ? content
          : InkWell(
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  minHeight: AppSpacing.minTapTarget,
                ),
                child: Align(alignment: Alignment.topLeft, child: content),
              ),
            ),
    );
  }
}

/// The 38 dp outlined card action and the 52 dp footer action.
class PlanDetailPhoneButton extends StatelessWidget {
  const PlanDetailPhoneButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.compact = false,
    this.outline = false,
    this.teal = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool compact;
  final bool outline;
  final bool teal;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final fill = outline
        ? colors.surfaceContainerLowest
        : teal
        ? AppPalette.tealElectric
        : context.appColors.strongPillFill;
    final ink = outline
        ? colors.onSurface
        : teal
        ? AppPalette.navy
        : (light ? AppPalette.white : AppPalette.navy);
    final shape = StadiumBorder(
      side: BorderSide(
        color: outline
            ? (light ? AppPalette.uiBorderOnLight : AppPalette.uiBorderOnDark)
            : fill,
        width: 1,
      ),
    );
    return AppTapArea(
      child: Semantics(
        button: true,
        enabled: onPressed != null,
        child: Opacity(
          opacity: onPressed == null ? .55 : 1,
          child: Material(
            color: fill,
            shape: shape,
            child: InkWell(
              customBorder: shape,
              onTap: onPressed,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: compact ? 38 : 52),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: compact ? 15 : 25,
                    vertical: 4,
                  ),
                  child: Center(
                    widthFactor: 1,
                    heightFactor: 1,
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.dzButtonS(theme).copyWith(
                        color: ink,
                        fontSize: compact ? 14 : 16,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class PlanDetailPhoneNote extends StatelessWidget {
  const PlanDetailPhoneNote({
    super.key,
    required this.headingKey,
    required this.controller,
    required this.requiredNote,
    required this.enabled,
    required this.onChanged,
  });

  final GlobalKey headingKey;
  final TextEditingController controller;
  final bool requiredNote;
  final bool enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final label = requiredNote ? 'Note' : 'Note (optional)';
    final issue = beaconNoteIssue(controller.text);
    OutlineInputBorder fieldBorder(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.tile),
      borderSide: BorderSide(color: color),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(AppRadius.cardSmall),
        border: Border.all(color: AppPalette.teal),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, key: headingKey, style: _valueStyle(theme)),
          const SizedBox(height: 2),
          Text(
            'Add a note so the organiser knows who you are. '
            'The organiser sees it with your request.',
            style: _metaStyle(theme),
          ),
          const SizedBox(height: 8),
          Semantics(
            label: label,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 76),
              child: TextField(
                controller: controller,
                enabled: enabled,
                minLines: 2,
                maxLines: 2,
                textInputAction: TextInputAction.done,
                onChanged: onChanged,
                style: AppTextStyles.dzBody(theme),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: colors.surface,
                  hintText: 'Hi! I sketch on weekends too.',
                  hintStyle: AppTextStyles.dzBody(theme)
                      .copyWith(color: colors.onSurfaceVariant),
                  errorText: beaconFieldError(issue, max: kBeaconNoteMaxLength),
                  contentPadding: const EdgeInsets.fromLTRB(12, 5, 12, 27),
                  border: fieldBorder(
                    light
                        ? AppPalette.uiBorderOnLight
                        : AppPalette.uiBorderOnDark,
                  ),
                  enabledBorder: fieldBorder(
                    light
                        ? AppPalette.uiBorderOnLight
                        : AppPalette.uiBorderOnDark,
                  ),
                  focusedBorder: fieldBorder(
                    light ? AppPalette.tealText : AppPalette.tealElectric,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${beaconTextLength(controller.text)}/$kBeaconNoteMaxLength',
            textAlign: TextAlign.end,
            style: AppTextStyles.dzFootnote(theme).copyWith(height: 15 / 12),
          ),
        ],
      ),
    );
  }
}
