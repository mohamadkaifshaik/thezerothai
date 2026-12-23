import 'package:material_ui/material_ui.dart';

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

/// The frame of New plan and Edit plan: a cross and the title, the form, and
/// the action, pinned under the form on a phone and in the header elsewhere.
///
/// Where there is room the finished card stands beside the form, with the
/// Preview of the whole page and [side] under it. Elsewhere both follow the
/// form.
class PlanFormPage extends StatelessWidget {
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
    this.side = const [],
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
  final List<Widget> side;

  /// The narrowest page with the card beside the form.
  static const double _besideMin = 840;
  static const double _side = 340;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: LayoutBuilder(
        builder: (context, box) {
          final phone =
              MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
          final beside = box.maxWidth >= _besideMin;
          return ValueListenableBuilder<pb.Beacon?>(
            valueListenable: draft,
            builder: (context, plan, _) {
              final main = _main(
                context,
                plan,
                phone: phone,
                beside: beside,
                width: box.maxWidth,
              );
              // The same shape at every width, so the fields keep their focus.
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: main),
                  if (beside && plan != null)
                    Container(
                      width: _side,
                      padding: const EdgeInsetsDirectional.only(
                        end: AppSpacing.md,
                      ),
                      child: SingleChildScrollView(
                        padding:
                            const EdgeInsets.symmetric(
                              vertical: AppSpacing.md,
                            ) +
                            shellBottomInsets(context),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ContextPaneCard(
                              title: 'How people will see it',
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.sm,
                                  0,
                                  AppSpacing.sm,
                                  AppSpacing.sm,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  spacing: AppSpacing.xs,
                                  children: [
                                    PlanDraftCard(plan: plan),
                                    _preview(context, AppButtonVariant.text),
                                  ],
                                ),
                              ),
                            ),
                            ...side,
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          );
        },
      ),
    ),
  );

  Widget _main(
    BuildContext context,
    pb.Beacon? plan, {
    required bool phone,
    required bool beside,
    required double width,
  }) {
    final action = AppPillButton(
      label: actionLabel,
      onPressed: onAction,
      busy: busy,
      busySemanticsLabel: busyLabel,
      compact: !phone,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppBackHeader(
          title: title,
          namesRoute: true,
          backTooltip: 'Close',
          backIcon: Icons.close,
          onBack: busy ? null : onClose,
          actions: [
            if (!phone && plan != null)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
                child: action,
              ),
          ],
        ),
        Expanded(
          child: plan == null
              ? form
              : SingleChildScrollView(
                  padding:
                      EdgeInsets.symmetric(
                        vertical: AppSpacing.sm,
                        horizontal: beside
                            ? 0
                            : ShellGeometry.readableInset(context, width),
                      ) +
                      (phone ? EdgeInsets.zero : shellBottomInsets(context)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      form,
                      if (!beside)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: AppSpacing.smd,
                            children: [
                              _preview(context, AppButtonVariant.outline),
                              ...side,
                              const SizedBox(height: AppSpacing.md),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
        ),
        if (phone && plan != null) ...[
          const Divider(height: 1),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.smd,
              ),
              child: action,
            ),
          ),
        ],
      ],
    );
  }

  Widget _preview(BuildContext context, AppButtonVariant variant) =>
      AppPillButton(
        label: kPlanPreviewTitle,
        variant: variant,
        onPressed: busy ? null : () => _peek(context),
      );

  /// The plan page as it will read; it follows the form while it is open.
  void _peek(BuildContext context) => showAppDialog<void>(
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
}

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

/// "Tips for a good plan" as a box of the side.
class PlanTipsCard extends StatelessWidget {
  const PlanTipsCard({super.key});

  @override
  Widget build(BuildContext context) => const ContextPaneCard(
    title: kPlanTipsTitle,
    margin: EdgeInsets.zero,
    child: PlanTipsList(),
  );
}
