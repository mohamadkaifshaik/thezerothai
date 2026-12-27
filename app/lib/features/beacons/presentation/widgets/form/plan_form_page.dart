import 'package:material_ui/material_ui.dart';

import '../../../../../core/widgets/shell/shell_side_column.dart';
import '../../../../../core/widgets/shell/context_pane_slots.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/shell/context_pane.dart';
import '../../../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../../../core/widgets/shell/shell_geometry.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../cards/plan_card.dart';
import '../detail/plan_preview.dart';
import '../detail/plan_tips.dart';
import 'plan_form_fields.dart';

/// The frame of New plan and Edit plan: a cross and the title, the form, and
/// the action, pinned under the form on a phone and in the header elsewhere.
///
/// Where the shell has a side column the finished card stands there, over the
/// [tips] or the way to cancel the plan ([onCancelPlan]). Elsewhere the latter
/// is beside the action (a phone) or after the form.
class PlanFormPage extends StatefulWidget {
  const PlanFormPage({
    super.key,
    required this.title,
    required this.onClose,
    required this.actionLabel,
    required this.onAction,
    required this.busy,
    required this.busyLabel,
    required this.draft,
    required this.form,
    this.tips = false,
    this.onCancelPlan,
  });

  final String title;
  final VoidCallback onClose;
  final String actionLabel;
  final VoidCallback? onAction;
  final bool busy;
  final String busyLabel;

  /// The plan as the form has it; null until there is one, and then neither
  /// a card nor an action shows.
  final ValueNotifier<pb.Beacon?> draft;
  final Widget form;

  /// "Tips for a good plan" under the card.
  final bool tips;

  /// Cancels the plan; null where there is none to cancel. It does nothing
  /// itself while the plan is being saved: the column is not built with the
  /// page.
  final VoidCallback? onCancelPlan;

  @override
  State<PlanFormPage> createState() => _PlanFormPageState();
}

class _PlanFormPageState extends State<PlanFormPage> {
  final _side = ShellSideColumnLease();

  @override
  void dispose() {
    _side.dispose();
    super.dispose();
  }

  Widget _boxes(BuildContext context) => ValueListenableBuilder<pb.Beacon?>(
    valueListenable: widget.draft,
    builder: (context, plan, _) => plan == null
        ? const SizedBox.shrink()
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ContextPaneCard(
                title: 'How people will see it',
                child: PlanDraftCard(plan: plan),
              ),
              if (widget.tips)
                const ContextPaneCard(
                  title: kPlanTipsTitle,
                  child: PlanTipsList(),
                ),
              if (widget.onCancelPlan case final cancel?)
                PlanCancelCard(onCancel: cancel),
            ],
          ),
  );

  @override
  Widget build(BuildContext context) {
    _side.set(context, active: true, builder: _boxes);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final beside = shellSideColumnBeside(context);
    final action = AppPillButton(
      label: widget.actionLabel,
      onPressed: widget.onAction,
      busy: widget.busy,
      busySemanticsLabel: widget.busyLabel,
      size: phone ? AppButtonSize.large : AppButtonSize.regular,
      compact: !phone,
    );
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, box) => ValueListenableBuilder<pb.Beacon?>(
            valueListenable: widget.draft,
            builder: (context, plan, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppBackHeader(
                  title: widget.title,
                  namesRoute: true,
                  close: true,
                  line: false,
                  onBack: widget.busy ? null : widget.onClose,
                  actions: [if (!phone && plan != null) action],
                ),
                Expanded(
                  child: plan == null
                      ? widget.form
                      : SingleChildScrollView(
                          padding:
                              EdgeInsets.symmetric(
                                horizontal: ShellGeometry.readableInset(
                                  context,
                                  box.maxWidth,
                                ),
                              ) +
                              (phone
                                  ? EdgeInsets.zero
                                  : shellBottomInsets(context)),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              widget.form,
                              if (widget.onCancelPlan != null &&
                                  !phone &&
                                  !beside)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    0,
                                    20,
                                    20,
                                  ),
                                  child: PlanCancelCard(
                                    onCancel: widget.onCancelPlan!,
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
                if (phone && plan != null) _foot(context, action),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The action, after "Cancel plan" where there is a plan to cancel. At
  /// large text they stand one over the other.
  Widget _foot(BuildContext context, Widget action) {
    final cancel = widget.onCancelPlan == null
        ? null
        : AppPillButton(
            label: 'Cancel plan',
            variant: AppButtonVariant.dangerOutline,
            size: AppButtonSize.large,
            onPressed: widget.busy ? null : widget.onCancelPlan,
          );
    final large = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: context.appColors.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.smd,
            AppSpacing.md,
            AppSpacing.md,
          ),
          child: cancel == null
              ? action
              : large
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 10,
                  children: [action, cancel],
                )
              : Row(
                  spacing: 10,
                  children: [
                    cancel,
                    Expanded(child: action),
                  ],
                ),
        ),
      ),
    );
  }
}

/// The plan page as it will read, over the form; it follows the form while it
/// is open.
Future<void> showPlanPreview(
  BuildContext context,
  ValueNotifier<pb.Beacon?> draft,
) => showAppDialog<void>(
  context: context,
  maxWidth: AppSize.dialogMax,
  builder: (context) => AppDialog(
    title: kPlanPreviewTitle,
    body: ValueListenableBuilder<pb.Beacon?>(
      valueListenable: draft,
      builder: (context, plan, _) => plan == null
          ? const SizedBox.shrink()
          : PlanPreview(beacon: plan, showOrganiser: plan.hasOrganiser()),
    ),
    actions: [
      AppPillButton(
        label: 'Close',
        variant: AppButtonVariant.text,
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  ),
);

/// The card of the plan being written. It is a picture: nothing in it can be
/// pressed.
class PlanDraftCard extends StatelessWidget {
  const PlanDraftCard({super.key, required this.plan});

  final pb.Beacon plan;

  @override
  Widget build(BuildContext context) {
    final shown = plan.deepCopy();
    if (shown.title.isEmpty) shown.title = kPlanPreviewUntitled;
    if (shown.venue.isEmpty) shown.venue = kPlanPreviewNoVenue;
    return IgnorePointer(
      child: ExcludeFocus(
        child: PlanCard(
          margin: EdgeInsets.zero,
          view: pb.BeaconView(beacon: shown),
          badge: null,
          spoken: 'Preview: ${shown.title}, ${shown.venue}',
          onOpen: null,
        ),
      ),
    );
  }
}
