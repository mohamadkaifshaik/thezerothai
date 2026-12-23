import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/router/app_router.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/format/scheduled_time.dart';
import '../../../../location/domain/location_models.dart';

/// Shows the date picker; null when dismissed. A seam so tests need not drive
/// the platform dial.
typedef BeaconPickDate = Future<DateTime?> Function(
  BuildContext context, {
  required DateTime initial,
  required DateTime first,
  required DateTime last,
});

/// Shows the time picker; null when dismissed.
typedef BeaconPickTime = Future<TimeOfDay?> Function(
  BuildContext context, {
  required TimeOfDay initial,
});

/// The helper under Date and Time on the edit form (F28; the designs'
/// PlanEdit): a new date or time tells everyone who joined (owner ruling,
/// third round: `NOTIFICATION_TYPE_BEACON_UPDATED`).
const kPlanEditNotifyHelper = 'People who joined will be notified.';

/// The title of the edit form's read-only box (the designs' PlanEdit): what
/// `UpdateBeacon` does not change.
const kPlanSetAtCreation = 'Set when the plan was created';

/// The read-only box's title once the plan has started: the start and the
/// cost join what can't change.
const kPlanFixedNow = "Can't change now";

/// The costs a plan form offers, in the designs' order.
const kPlanCosts = <pb.BeaconCost>[
  pb.BeaconCost.BEACON_COST_FREE,
  pb.BeaconCost.BEACON_COST_EVERYONE_PAYS_OWN,
  pb.BeaconCost.BEACON_COST_SPLIT_EVENLY,
];

/// Why a started plan's edit form has no date, time, duration or cost: the
/// server refuses them once the plan has started (F28, reason "started").
const kPlanStartedNote =
    "This plan has started, so its time and cost can't change.";

/// One group of a plan form (the designs' `.field label`: 14 sp w600 in
/// text2): its label, a heading for screen readers as before, over [child].
class PlanFormSection extends StatelessWidget {
  const PlanFormSection({super.key, required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: theme.textTheme.labelMedium?.copyWith(
                color: context.appColors.text2,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          child,
        ],
      ),
    );
  }
}

/// Two fields of a form side by side when the column has room for both
/// ([AppPlansLayout.formPairMin]), one over the other otherwise (a phone).
class PlanPair extends StatelessWidget {
  const PlanPair({super.key, required this.first, required this.second});

  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < AppPlansLayout.formPairMin) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, second],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: second),
        ],
      );
    },
  );
}

/// A wrapping row of choice pills (the themed [ChoiceChip]: a check and the
/// indicator colour when selected).
class PlanChoiceChips<T> extends StatelessWidget {
  const PlanChoiceChips({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.enabled,
    required this.onSelected,
  });

  final List<T> values;
  final T selected;
  final String Function(T) label;
  final bool enabled;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.xs,
    children: [
      for (final v in values)
        ChoiceChip(
          label: Text(label(v)),
          selected: v == selected,
          onSelected: enabled ? (_) => onSelected(v) : null,
        ),
    ],
  );
}

/// A plan's start as two fields, Date and Time (the designs' PlanCreate and
/// PlanEdit): each a label over a field-shaped button with its value and a
/// calendar or clock glyph, opening the picker. Side by side when both
/// values fit whole; one over the other otherwise (a phone, large text), so
/// a value is never cut. [helper] (muted) and [error] sit under them.
class PlanWhenFields extends StatelessWidget {
  const PlanWhenFields({
    super.key,
    required this.start,
    required this.onPickDate,
    required this.onPickTime,
    this.enabled = true,
    this.durationMinutes,
    this.helper,
    this.error,
  });

  final DateTime start;
  final VoidCallback onPickDate;
  final VoidCallback onPickTime;
  final int? durationMinutes;
  final bool enabled;
  final String? helper;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = formatScheduledDate(start);
    final time = formatScheduledClock(start);
    if (durationMinutes != null &&
        MediaQuery.sizeOf(context).width < AppBreakpoints.mobile) {
      Widget button(
        String label,
        String value,
        String tooltip,
        VoidCallback tap,
      ) => Expanded(
        child: Tooltip(
          message: tooltip,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.field),
              ),
            ),
            onPressed: enabled ? tap : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: theme.textTheme.bodySmall),
                Text(value, style: theme.textTheme.titleSmall),
              ],
            ),
          ),
        ),
      );
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                button(
                  'Date',
                  DateFormat('EEE, d MMM').format(start),
                  'Pick a date',
                  onPickDate,
                ),
                const SizedBox(width: 8),
                button(
                  'Time · Duration',
                  '$time · $durationMinutes min',
                  'Pick a time',
                  onPickTime,
                ),
              ],
            ),
            if (error != null)
              Text(error!, style: TextStyle(color: theme.colorScheme.error)),
          ],
        ),
      );
    }
    final dateField = _PickerField(
      label: 'Date',
      value: date,
      tooltip: 'Pick a date',
      icon: Icons.calendar_today_outlined,
      onTap: enabled ? onPickDate : null,
    );
    final timeField = _PickerField(
      label: 'Time',
      value: time,
      tooltip: 'Pick a time',
      icon: Icons.schedule_outlined,
      onTap: enabled ? onPickTime : null,
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final need = [
                date,
                time,
              ].map((v) => _PickerField.widthFor(context, v)).reduce(_max);
              final beside = 2 * need + AppSpacing.smd <= constraints.maxWidth;
              if (beside) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: dateField),
                    const SizedBox(width: AppSpacing.smd),
                    Expanded(child: timeField),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  dateField,
                  const SizedBox(height: AppSpacing.smd),
                  timeField,
                ],
              );
            },
          ),
          if (helper != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                helper!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                error!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
        ],
      ),
    );
  }

  static double _max(double a, double b) => a > b ? a : b;
}

/// One picker field: [label] above a field-shaped button that shows [value]
/// and [icon]. One button node, "Date, Tue, Nov 17, 2026", with [tooltip].
class _PickerField extends StatelessWidget {
  const _PickerField({
    required this.label,
    required this.value,
    required this.tooltip,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final String tooltip;
  final IconData icon;
  final VoidCallback? onTap;

  static const _padding = EdgeInsets.symmetric(
    horizontal: AppSpacing.md,
    vertical: AppSpacing.fieldVertical,
  );
  static const _iconGap = AppSpacing.sm;

  static TextStyle? _valueStyle(ThemeData theme) =>
      theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600);

  /// The width [value] needs in a field, whole, at the current text scale.
  static double widthFor(BuildContext context, String value) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: _valueStyle(Theme.of(context))),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width + _padding.horizontal + _iconGap + AppIconSize.action + 2;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final enabled = onTap != null;
    final radius = BorderRadius.circular(AppRadius.field);
    final fill =
        theme.inputDecorationTheme.fillColor ??
        theme.colorScheme.surfaceContainer;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ExcludeSemantics(
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(color: colors.text2),
          ),
        ),
        const SizedBox(height: 6),
        Tooltip(
          message: tooltip,
          excludeFromSemantics: true,
          child: Semantics(
            button: true,
            enabled: enabled,
            label: '$label, $value',
            onTap: onTap,
            excludeSemantics: true,
            child: Material(
              color: fill,
              shape: RoundedRectangleBorder(
                borderRadius: radius,
                side: BorderSide(color: theme.colorScheme.outline),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: AppSpacing.minTapTarget,
                  ),
                  child: Padding(
                    padding: _padding,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            value,
                            style: _valueStyle(theme)?.copyWith(
                              color: enabled
                                  ? theme.colorScheme.onSurface
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(width: _iconGap),
                        Icon(
                          icon,
                          size: AppIconSize.action,
                          color: colors.accentText,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "Open spots" with its stepper at the end (the designs' PlanCreate and
/// PlanEdit): two raised 48 dp round buttons around the count, the count
/// spoken as "3 open spots", and an optional muted [helper] under them.
class PlanSpotsStepper extends StatelessWidget {
  const PlanSpotsStepper({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.enabled,
    required this.onChanged,
    this.helper,
  });

  final int value;
  final int min;
  final int max;
  final bool enabled;
  final ValueChanged<int> onChanged;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = IconButton.styleFrom(
      backgroundColor: theme.brightness == Brightness.dark
          ? theme.colorScheme.surfaceContainerHigh
          : AppPalette.white,
      elevation: 1,
      shadowColor: AppPalette.navy.withValues(alpha: 0.2),
      minimumSize: const Size.square(AppSpacing.minTapTarget),
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md, bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Open spots', style: theme.textTheme.titleSmall),
                ),
              ),
              IconButton(
                tooltip: 'Fewer spots',
                style: style,
                icon: const Icon(Icons.remove_circle_outline),
                onPressed: enabled && value > min
                    ? () => onChanged(value - 1)
                    : null,
              ),
              const SizedBox(width: AppSpacing.smd),
              Semantics(
                label: '$value open spots',
                excludeSemantics: true,
                child: Text('$value', style: theme.textTheme.titleLarge),
              ),
              const SizedBox(width: AppSpacing.smd),
              IconButton(
                tooltip: 'More spots',
                style: style,
                icon: const Icon(Icons.add_circle_outline),
                onPressed: enabled && value < max
                    ? () => onChanged(value + 1)
                    : null,
              ),
            ],
          ),
          if (helper != null)
            Text(
              helper!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// The edit form's read-only box (the designs' PlanEdit, "Set when the plan
/// was created"): what `UpdateBeacon` does not change, one line each.
class PlanReadOnlyBox extends StatelessWidget {
  const PlanReadOnlyBox({
    super.key,
    required this.title,
    required this.lines,
    this.note,
  });

  final String title;
  final List<String> lines;

  /// A muted line under them (why they can't change).
  final String? note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: AppSpacing.smd,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.labelMedium?.copyWith(color: colors.text2),
            ),
            const SizedBox(height: AppSpacing.xs),
            for (final line in lines)
              Text(
                line,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (note != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                note!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The label of the plan forms' area field.
const kPlanAreaTitle = 'Area (optional)';
const kPlanAreaChoose = 'Choose an area';
const kPlanAreaClear = 'Clear area';
const kPlanAreaUseMine = 'Use my area';
const kPlanAreaHint =
    'Pick the area of the meeting point, not where you live. Everyone who can '
    'see the plan sees this area, and people who choose it see the plan in '
    'Nearby.';

/// The one-line hint of the compact (create) area field.
const kPlanAreaHintShort = "The meeting point's area, not where you live.";

/// Opens the area picker (`/area-picker`); null when dismissed.
Future<AreaRef?> pickPlanArea(BuildContext context) =>
    context.push<AreaRef>(AppRouter.areaPickerPath);

/// "Area (optional)" under "Meeting point" on the plan forms: the chosen
/// area (or "Choose an area") opening the picker, a clear button and the
/// hint. It describes the plan's place, so it needs neither the user's own
/// area nor their consent. Show it only with `location` on.
class PlanAreaField extends StatelessWidget {
  const PlanAreaField({
    super.key,
    required this.label,
    required this.enabled,
    required this.onPick,
    required this.onClear,
    this.onUseMine,
    this.compact = false,
  });

  /// Fills the caller's saved area (a button while no area is chosen); null
  /// when there is none to offer.
  final VoidCallback? onUseMine;

  /// Compact: no title and a one-line hint (the create form, where the
  /// essentials must fit a phone without scrolling).
  final bool compact;

  /// The chosen area's label; null when none.
  final String? label;
  final bool enabled;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final has = label != null && label!.isNotEmpty;
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                button: true,
                label: has ? 'Area: $label' : kPlanAreaChoose,
                excludeSemantics: true,
                child: InkWell(
                  key: const ValueKey('plan-area-field'),
                  onTap: enabled ? onPick : null,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      minHeight: AppSpacing.minTapTarget,
                    ),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.place_outlined),
                      ),
                      child: Text(
                        has ? label! : kPlanAreaChoose,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: has
                            ? theme.textTheme.bodyLarge
                            : theme.textTheme.bodyLarge?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (has)
              IconButton(
                key: const ValueKey('plan-area-clear'),
                tooltip: kPlanAreaClear,
                icon: const Icon(Icons.close),
                onPressed: enabled ? onClear : null,
              )
            else if (onUseMine != null)
              TextButton(
                key: const ValueKey('plan-area-use-mine'),
                onPressed: enabled ? onUseMine : null,
                child: const Text(kPlanAreaUseMine),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          compact ? kPlanAreaHintShort : kPlanAreaHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    if (!compact) return PlanFormSection(title: kPlanAreaTitle, child: body);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: body,
    );
  }
}
