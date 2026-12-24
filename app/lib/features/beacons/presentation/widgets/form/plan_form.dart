import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../../../shared/format/scheduled_time.dart';
import '../../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../../../shared/widgets/primitives/display/app_facepile.dart'
    show AppFacepileItem;
import '../../../../../shared/widgets/primitives/display/app_seats.dart';
import '../../../../../shared/widgets/primitives/inputs/app_labeled_field.dart';
import '../../../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../domain/beacon_labels.dart';
import '../../../domain/beacon_text_rules.dart';
import '../../../domain/beacons_feature_flag.dart';
import '../../../domain/plan_quick_start.dart';
import '../../../domain/plan_title_suggestions.dart';
import '../../../../../shared/widgets/primitives/inputs/app_choice_field.dart';
import 'plan_form_fields.dart';

/// The day, time and length of a [PlanForm]; none once a plan has started.
class PlanFormWhen {
  const PlanFormWhen({
    required this.start,
    required this.minutes,
    required this.lengths,
    required this.onPickDate,
    required this.onPickTime,
    required this.onLength,
    this.quick,
    this.quickChoices = const [],
    this.onQuick,
    this.error,
  });

  final DateTime start;
  final int minutes;
  final List<int> lengths;
  final VoidCallback onPickDate;
  final VoidCallback onPickTime;
  final ValueChanged<int> onLength;

  /// The shortcuts over the day ("Tonight"), and the one in use.
  final PlanQuickStart? quick;
  final List<PlanQuickStart> quickChoices;
  final ValueChanged<PlanQuickStart>? onQuick;
  final String? error;
}

/// One answer under the seats: a row of a group, or a field.
typedef PlanFormChoice = Widget Function({required bool row});

/// The fields of a plan, in one order at every size and on both forms: what,
/// when, where, seats, who and cost, and what else to know. New plan and
/// Edit plan own the values; this draws them.
class PlanForm extends StatelessWidget {
  const PlanForm({
    super.key,
    required this.enabled,
    required this.title,
    required this.venue,
    required this.details,
    required this.when,
    required this.spots,
    required this.onSpots,
    required this.choices,
    this.minSpots = kBeaconMinSpots,
    this.going = 0,
    this.host,
    this.activity,
    this.onActivity,
    this.area,
    this.lead = const [],
    this.trail = const [],
  });

  final bool enabled;
  final TextEditingController title;
  final TextEditingController venue;
  final TextEditingController details;
  final PlanFormWhen? when;
  final int spots;
  final int minSpots;
  final ValueChanged<int> onSpots;

  /// The people going already: their seats are filled.
  final int going;
  final common.AuthorSnapshot? host;

  /// The activity to choose from; null where it was set at creation.
  final pb.BeaconActivity? activity;
  final ValueChanged<pb.BeaconActivity>? onActivity;

  /// Who can see it, the cost, the chat: rows on a phone, fields elsewhere.
  final List<PlanFormChoice> choices;
  final Widget? area;

  /// Over the first field, and after the last.
  final List<Widget> lead;
  final List<Widget> trail;

  static const EdgeInsets _gutter = EdgeInsets.symmetric(
    horizontal: AppSpacing.md,
  );
  static const double _gap = 10;

  static int _left(TextEditingController c, int max) =>
      max - beaconTextLength(c.text);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
      Widget pad(Widget child, {double top = 14}) => Padding(
        padding: _gutter + EdgeInsets.only(top: top),
        child: child,
      );
      final when = this.when;
      final rows = [
        if (phone && when != null) _length(when, row: true),
        for (final choice in choices) choice(row: phone),
      ];
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final widget in lead) pad(widget),
          pad(
            AppLabeledField(
              label: 'What’s the plan?',
              fieldName: 'Title',
              hint: 'Filter coffee and sketching',
              controller: title,
              enabled: enabled,
              textInputAction: TextInputAction.next,
              limit: kBeaconTitleMaxLength,
              remaining: _left(title, kBeaconTitleMaxLength),
              error: beaconFieldError(
                beaconTitleIssue(title.text),
                max: kBeaconTitleMaxLength,
              ),
            ),
            top: 0,
          ),
          if (activity case final activity?) ...[
            const SizedBox(height: AppSpacing.sm),
            AppFilterPillRow(
              label: 'Activity',
              pills: [
                for (final a in pb.BeaconActivity.values.skip(1))
                  AppFilterPill(
                    label: activityLabel(a),
                    selected: a == activity,
                    onPressed: enabled ? () => onActivity?.call(a) : null,
                  ),
              ],
            ),
            if (title.text.isEmpty) _suggestions(activity),
          ],
          if (when != null) ...[
            if (when.quickChoices.isNotEmpty)
              AppFilterPillRow(
                label: 'When',
                pills: [
                  for (final q in when.quickChoices)
                    AppFilterPill(
                      label: q.label,
                      selected: q == when.quick,
                      onPressed: enabled ? () => when.onQuick?.call(q) : null,
                    ),
                ],
              ),
            pad(
              _when(context, when, phone: phone),
              top: when.quickChoices.isEmpty ? 14 : AppSpacing.xs,
            ),
          ],
          pad(
            AppLabeledField(
              label: 'Meeting point',
              controller: venue,
              enabled: enabled,
              textInputAction: TextInputAction.done,
              prefixIcon: Icons.place_outlined,
              hint: 'A public, named place',
              limit: kBeaconVenueMaxLength,
              remaining: _left(venue, kBeaconVenueMaxLength),
              helper: kMeetingPointNote,
              error: beaconFieldError(
                beaconVenueIssue(venue.text),
                max: kBeaconVenueMaxLength,
              ),
            ),
            top: 0,
          ),
          if (area case final area?) pad(area, top: 0),
          pad(
            PlanSpotsCard(
              value: spots,
              min: minSpots,
              enabled: enabled,
              onChanged: onSpots,
              going: going,
              host: host,
            ),
          ),
          pad(
            phone
                ? AppSurface(
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final (i, row) in rows.indexed) ...[
                          if (i > 0) const Divider(height: 1, indent: 52),
                          row,
                        ],
                      ],
                    ),
                  )
                : _pairs(context, rows, box.maxWidth),
          ),
          pad(
            AppLabeledField(
              label: 'Details',
              hint: 'Anything people should know? Cost, what to bring…',
              controller: details,
              enabled: enabled,
              minLines: 2,
              maxLines: 4,
              limit: kBeaconDetailsMaxLength,
              remaining: _left(details, kBeaconDetailsMaxLength),
              error: beaconFieldError(
                beaconDetailsIssue(details.text),
                max: kBeaconDetailsMaxLength,
              ),
            ),
            top: 0,
          ),
          for (final widget in trail) pad(widget),
          const SizedBox(height: AppSpacing.lg),
        ],
      );
    },
  );

  /// Titles to start from while there is none.
  Widget _suggestions(pb.BeaconActivity activity) {
    final titles = planTitleSuggestions(activity);
    if (titles.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: _gutter,
      child: Row(
        spacing: AppSpacing.sm,
        children: [
          for (final suggestion in titles)
            ActionChip(
              key: ValueKey('title-suggestion-$suggestion'),
              visualDensity: VisualDensity.compact,
              label: Text(suggestion),
              onPressed: enabled ? () => title.text = suggestion : null,
            ),
        ],
      ),
    );
  }

  Widget _length(PlanFormWhen when, {required bool row}) =>
      AppChoiceField<int>(
        label: 'Length',
        icon: Icons.timelapse_outlined,
        values: when.lengths,
        selected: when.minutes,
        text: planLengthText,
        enabled: enabled,
        onSelected: when.onLength,
        row: row,
      );

  Widget _when(BuildContext context, PlanFormWhen when, {required bool phone}) {
    final theme = Theme.of(context);
    final fields = [
      PlanWhenField(
        label: 'Day',
        value: formatScheduledDate(when.start),
        tooltip: 'Pick a date',
        icon: Icons.calendar_today_outlined,
        onTap: enabled ? when.onPickDate : null,
      ),
      PlanWhenField(
        label: 'Time',
        value: formatScheduledClock(when.start),
        tooltip: 'Pick a time',
        icon: Icons.schedule_outlined,
        onTap: enabled ? when.onPickTime : null,
      ),
      if (!phone) _length(when, row: false),
    ];
    // A date never breaks: at large text the fields go one under the other.
    final beside = MediaQuery.textScalerOf(context).scale(1) < 1.3;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (beside)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _gap,
            children: [
              for (final (i, field) in fields.indexed)
                Expanded(flex: i == 0 ? 4 : 3, child: field),
            ],
          )
        else ...[
          for (final (i, field) in fields.indexed) ...[
            if (i > 0) const SizedBox(height: _gap),
            field,
          ],
        ],
        if (when.error case final error?)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Two answers beside each other, one under the other at large text.
  Widget _pairs(BuildContext context, List<Widget> fields, double width) {
    final columns = MediaQuery.textScalerOf(context).scale(1) < 1.5 ? 2 : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        for (var i = 0; i < fields.length; i += columns)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: _gap,
            children: [
              for (var j = i; j < i + columns; j++)
                Expanded(
                  child: j < fields.length ? fields[j] : const SizedBox(),
                ),
            ],
          ),
      ],
    );
  }
}

/// "30 min", "1 hr", "1 hr 30 min".
String planLengthText(int minutes) {
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return [
    if (hours > 0) '$hours hr',
    if (rest > 0 || hours == 0) '$rest min',
  ].join(' ');
}

/// "Open spots": the number with a button on each side, and the seats it
/// makes, the host's first.
class PlanSpotsCard extends StatelessWidget {
  const PlanSpotsCard({
    super.key,
    required this.value,
    required this.min,
    required this.enabled,
    required this.onChanged,
    required this.going,
    required this.host,
  });

  final int value;
  final int min;
  final bool enabled;
  final ValueChanged<int> onChanged;
  final int going;
  final common.AuthorSnapshot? host;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    Widget step(IconData icon, String tooltip, int next, bool allowed) =>
        AppIconButton(
          icon: icon,
          tooltip: tooltip,
          onPressed: enabled && allowed ? () => onChanged(next) : null,
        );
    return AppSurface(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.smd,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Open spots',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    going > 0
                        ? '$going going, so no fewer than $min'
                        : 'Keep it small: 2 to 6 people',
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: AppSpacing.sm,
                children: [
                  step(
                    Icons.remove_circle_outline,
                    'Fewer spots',
                    value - 1,
                    value > min,
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 28),
                    child: Semantics(
                      liveRegion: true,
                      label: '$value open spots',
                      excludeSemantics: true,
                      child: Text(
                        '$value',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  step(
                    Icons.add_circle_outline,
                    'More spots',
                    value + 1,
                    value < kBeaconMaxSpots,
                  ),
                ],
              ),
            ],
          ),
          AppSeats(
            total: value + 1,
            taken: going + 1,
            size: 34,
            faces: [
              if (host case final host?)
                AppFacepileItem(
                  url: host.avatarUrl,
                  name: host.displayName.isEmpty
                      ? host.handle
                      : host.displayName,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
