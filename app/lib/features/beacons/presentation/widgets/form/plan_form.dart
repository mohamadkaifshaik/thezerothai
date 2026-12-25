import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../../shared/widgets/primitives/inputs/character_counter.dart';
import '../../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../../shared/widgets/primitives/buttons/app_more_button.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/icons/dz_icon_data.dart';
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
class PlanForm extends StatefulWidget {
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
    this.more = const [],
    this.preview,
    this.moreTrail,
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

  /// Who can see it and the cost: rows on a phone, fields elsewhere.
  final List<PlanFormChoice> choices;

  /// The chat: under "More options".
  final List<PlanFormChoice> more;

  /// Shows the plan's page as it will read; under "More options" too.
  final VoidCallback? preview;

  /// Last under "More options": what cannot be changed.
  final Widget? moreTrail;
  final Widget? area;

  /// Over the first field, and after the last.
  final List<Widget> lead;
  final List<Widget> trail;

  @override
  State<PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<PlanForm> {
  static const double _gap = 10;

  /// "More options" is open: at once for a plan that has something there.
  late bool _more = widget.details.text.isNotEmpty;

  @override
  void initState() {
    super.initState();
    widget.details.addListener(_detailsWritten);
  }

  /// The details of a draft or of a plan being edited come after the form.
  void _detailsWritten() {
    if (!_more && widget.details.text.isNotEmpty) {
      setState(() => _more = true);
    }
  }

  @override
  void dispose() {
    widget.details.removeListener(_detailsWritten);
    super.dispose();
  }

  static int _left(TextEditingController c, int max) =>
      max - beaconTextLength(c.text);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
      final gutter = phone ? AppSpacing.md : 20.0;
      final when = widget.when;
      final gap = phone ? 14.0 : 16.0;
      Widget pad(Widget child) => Padding(
        padding: EdgeInsets.symmetric(horizontal: gutter),
        child: child,
      );
      Widget answers(List<Widget> rows) =>
          phone ? _group(rows) : _pairs(context, rows);
      final more = [
        if (phone && when != null) _length(when, row: true),
        for (final choice in widget.more) choice(row: phone),
      ];
      return Padding(
        padding: EdgeInsets.symmetric(vertical: phone ? 14 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: [
            for (final widget in widget.lead) pad(widget),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                pad(_title()),
                // The row brings 8 above and below its pills.
                if (widget.activity case final activity?)
                  AppFilterPillRow(
                    label: 'Activity',
                    pills: [
                      for (final a in _activities)
                        AppFilterPill(
                          label: activityLabel(a),
                          selected: a == activity,
                          onPressed: widget.enabled
                              ? () => widget.onActivity?.call(a)
                              : null,
                        ),
                    ],
                  ),
                if (when != null) ...[
                  SizedBox(height: widget.activity == null ? gap : gap - 8),
                  pad(_when(context, when, phone: phone)),
                ],
              ],
            ),
            pad(
              AppLabeledField(
                label: 'Meeting point',
                gapAbove: 0,
                controller: widget.venue,
                enabled: widget.enabled,
                textInputAction: TextInputAction.done,
                prefixIcon: Icons.place_outlined,
                hint: 'A public, named place',
                // The count comes when it starts to matter.
                limit:
                    _left(widget.venue, kBeaconVenueMaxLength) <=
                        CharacterCounter.warnAt
                    ? kBeaconVenueMaxLength
                    : null,
                remaining: _left(widget.venue, kBeaconVenueMaxLength),
                helper: kMeetingPointNote,
                error: beaconFieldError(
                  beaconVenueIssue(widget.venue.text),
                  max: kBeaconVenueMaxLength,
                ),
              ),
            ),
            if (widget.area case final area?) pad(area),
            pad(
              PlanSpotsCard(
                value: widget.spots,
                min: widget.minSpots,
                enabled: widget.enabled,
                onChanged: widget.onSpots,
                going: widget.going,
                host: widget.host,
              ),
            ),
            if (widget.choices.isNotEmpty)
              pad(
                answers([
                  for (final choice in widget.choices) choice(row: phone),
                ]),
              ),
            pad(_moreButton(context)),
            if (_more) ...[
              if (more.isNotEmpty) pad(answers(more)),
              pad(
                AppLabeledField(
                  label: 'Details',
                  gapAbove: 0,
                  hint: 'Anything people should know? Cost, what to bring…',
                  controller: widget.details,
                  enabled: widget.enabled,
                  minLines: 2,
                  maxLines: 4,
                  limit: kBeaconDetailsMaxLength,
                  remaining: _left(widget.details, kBeaconDetailsMaxLength),
                  error: beaconFieldError(
                    beaconDetailsIssue(widget.details.text),
                    max: kBeaconDetailsMaxLength,
                  ),
                ),
              ),
              if (widget.preview case final preview?)
                pad(
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: AppPillButton(
                      label: 'Preview',
                      variant: AppButtonVariant.outline,
                      compact: true,
                      onPressed: preview,
                    ),
                  ),
                ),
              if (widget.moreTrail case final trail?) pad(trail),
            ],
            for (final widget in widget.trail) pad(widget),
          ],
        ),
      );
    },
  );

  /// The activities as the designs have them; Shopping comes last.
  static final List<pb.BeaconActivity> _activities = [
    for (final a in pb.BeaconActivity.values.skip(1))
      if (a != pb.BeaconActivity.BEACON_ACTIVITY_SHOPPING) a,
    pb.BeaconActivity.BEACON_ACTIVITY_SHOPPING,
  ];

  Widget _title() {
    final activity = widget.activity;
    final ideas = activity == null
        ? const <String>[]
        : planTitleSuggestions(activity);
    return AppLabeledField(
      label: 'What’s the plan?',
      fieldName: 'Title',
      gapAbove: 0,
      hint: 'Filter coffee and sketching',
      controller: widget.title,
      enabled: widget.enabled,
      textInputAction: TextInputAction.next,
      limit: kBeaconTitleMaxLength,
      remaining: _left(widget.title, kBeaconTitleMaxLength),
      error: beaconFieldError(
        beaconTitleIssue(widget.title.text),
        max: kBeaconTitleMaxLength,
      ),
      // Titles to start from while there is none.
      suffixIcon: widget.title.text.isNotEmpty || ideas.isEmpty
          ? null
          : AppMoreButton(
              tooltip: 'Ideas for a title',
              enabled: widget.enabled,
              onSelected: (idea) => widget.title.text = idea,
              itemBuilder: (_) => [
                for (final idea in ideas)
                  PopupMenuItem(
                    value: idea,
                    child: AppMenuItemRow.dz(
                      icon: DzIcons.compose,
                      label: idea,
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _moreButton(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Semantics(
      expanded: _more,
      child: AppPillButton(
        label: _more ? 'Fewer options' : 'More options',
        variant: AppButtonVariant.text,
        compact: true,
        trailingIcon: _more
            ? Icons.keyboard_arrow_up
            : Icons.keyboard_arrow_down,
        onPressed: () => setState(() => _more = !_more),
      ),
    ),
  );

  Widget _group(List<Widget> rows) => AppSurface(
    padding: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0) const Divider(height: 1, indent: 56),
          row,
        ],
      ],
    ),
  );

  Widget _length(PlanFormWhen when, {required bool row}) => AppChoiceField<int>(
    label: 'Length',
    icon: Icons.timelapse_outlined,
    values: when.lengths,
    selected: when.minutes,
    text: planLengthText,
    enabled: widget.enabled,
    onSelected: when.onLength,
    row: row,
  );

  /// The day: the ready ones ("Tonight") first, then the calendar.
  Future<void> _pickDay(BuildContext anchor, PlanFormWhen when) async {
    if (when.quickChoices.isEmpty) return when.onPickDate();
    final overlay =
        Navigator.of(anchor).overlay!.context.findRenderObject()! as RenderBox;
    final box = anchor.findRenderObject()! as RenderBox;
    final picked = await showMenu<VoidCallback>(
      context: anchor,
      position: RelativeRect.fromRect(
        box.localToGlobal(Offset(0, box.size.height), ancestor: overlay) &
            Size(box.size.width, 0),
        Offset.zero & overlay.size,
      ),
      items: [
        for (final q in when.quickChoices)
          PopupMenuItem(
            value: () => when.onQuick?.call(q),
            child: AppMenuItemRow.dz(
              icon: DzIcons.clock,
              label: q.label,
              selected: q == when.quick,
            ),
          ),
        PopupMenuItem(
          value: when.onPickDate,
          child: const AppMenuItemRow.dz(
            icon: DzIcons.calendar,
            label: 'Pick a date',
          ),
        ),
      ],
    );
    picked?.call();
  }

  Widget _when(BuildContext context, PlanFormWhen when, {required bool phone}) {
    final theme = Theme.of(context);
    final enabled = widget.enabled;
    final fields = [
      Builder(
        builder: (anchor) => PlanWhenField(
          label: 'Day',
          value: formatScheduledDate(when.start),
          tooltip: 'Pick a date',
          icon: Icons.calendar_today_outlined,
          onTap: enabled ? () => unawaited(_pickDay(anchor, when)) : null,
        ),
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
            children: [for (final field in fields) Expanded(child: field)],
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
  Widget _pairs(BuildContext context, List<Widget> fields) {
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
    Widget step(DzIconData icon, String tooltip, int next, bool allowed) =>
        AppIconButton.dz(
          icon: icon,
          outlined: true,
          tooltip: tooltip,
          onPressed: enabled && allowed ? () => onChanged(next) : null,
        );
    return AppSurface(
      radius: AppRadius.box,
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
                spacing: 6,
                children: [
                  step(DzIcons.minus, 'Fewer spots', value - 1, value > min),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 34),
                    child: Semantics(
                      liveRegion: true,
                      label: '$value open spots',
                      excludeSemantics: true,
                      child: Text(
                        '$value',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  step(
                    DzIcons.plus,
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
            size: MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
                ? 34
                : 36,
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
