import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/router/app_router.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../location/domain/location_models.dart';
import 'plan_choice_field.dart';
import '../../../../../core/widgets/shell/context_pane.dart';
import '../../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';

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

/// Over the edit form of a plan with people going: what an edit tells them.
/// The server notifies them of a new start, length or cost, not of the rest.
String planEditNotice(int going) =>
    '${going == 1 ? '1 person is' : '$going people are'} going. They will be '
    'told if the day, time, length or cost changes.';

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

/// The day or the time of a plan: its label over a box with the value,
/// opening the picker. One button, "Day, Tue, Nov 17, 2026".
class PlanWhenField extends StatelessWidget {
  const PlanWhenField({
    super.key,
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

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    excludeFromSemantics: true,
    child: Semantics(
      button: true,
      enabled: onTap != null,
      label: '$label, $value',
      onTap: onTap,
      excludeSemantics: true,
      child: PlanFieldBox(label: label, value: value, icon: icon, onTap: onTap),
    ),
  );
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

/// Opens the area picker (`/area-picker`) with [chosen] ticked; null when
/// dismissed.
Future<AreaRef?> pickPlanArea(BuildContext context, AreaRef? chosen) =>
    context.push<AreaRef>(AppRouter.areaPickerPath, extra: chosen);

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
  });

  /// Fills the caller's saved area (a button while no area is chosen); null
  /// when there is none to offer.
  final VoidCallback? onUseMine;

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
              AppIconButton(
                key: const ValueKey('plan-area-clear'),
                icon: Icons.close,
                tooltip: kPlanAreaClear,
                onPressed: enabled ? onClear : null,
              )
            else if (onUseMine != null)
              AppPillButton(
                key: const ValueKey('plan-area-use-mine'),
                label: kPlanAreaUseMine,
                variant: AppButtonVariant.text,
                onPressed: enabled ? onUseMine : null,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          kPlanAreaHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md, bottom: 6),
          child: Text(kPlanAreaTitle, style: planFieldLabelStyle(theme)),
        ),
        body,
      ],
    );
  }
}

/// Why the last save or post did not go through.
class PlanFormError extends StatelessWidget {
  const PlanFormError(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Text(
        message,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.error,
        ),
      ),
    );
  }
}

/// A quiet note over the form.
class PlanFormNotice extends StatelessWidget {
  const PlanFormNotice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.tealTint,
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.smd,
          children: [
            Icon(
              Icons.info_outline,
              size: AppIconSize.md,
              color: colors.accentText,
            ),
            Expanded(
              child: Text(
                message,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Can't make it?": the way to cancel the plan from its form.
class PlanCancelCard extends StatelessWidget {
  const PlanCancelCard({super.key, required this.onCancel});

  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) => ContextPaneCard(
    title: "Can't make it?",
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          Text(kPlanCancelNote, style: Theme.of(context).textTheme.bodyMedium),
          AppPillButton(
            label: 'Cancel plan',
            variant: AppButtonVariant.danger,
            compact: true,
            onPressed: onCancel,
          ),
        ],
      ),
    ),
  );
}

const kPlanCancelNote = 'People who joined will get a notification.';

/// Asks before a plan is cancelled. True to cancel it.
Future<bool> confirmCancelPlan(BuildContext context) => showAppAlertConfirm(
  context,
  title: 'Cancel this plan?',
  message: kPlanCancelNote,
  confirmLabel: 'Cancel plan',
  cancelLabel: 'Keep',
  destructive: true,
);
