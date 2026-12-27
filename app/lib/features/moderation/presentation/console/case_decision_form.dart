import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../../shared/widgets/primitives/inputs/app_choice_field.dart';
import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../../shared/widgets/primitives/layout/settings_group.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet_form.dart';
import '../../domain/case_decision.dart';
import '../../domain/community_rules.dart';
import 'console_copy.dart';
import 'console_cubits.dart';
import 'console_widgets.dart';

/// The label of the measures beyond the usual ones.
const kOtherMeasure = 'Another measure';

/// Opens the decision on the open case in a sheet (a phone).
Future<void> showDecisionSheet(BuildContext context) {
  final cubit = context.read<CaseDetailCubit>();
  return showAppSheet<void>(
    context: context,
    semanticLabel: 'Decision',
    tabletDialogMaxWidth: AppSize.sheetDialog,
    builder: (_) => BlocProvider.value(
      value: cubit,
      child: const CaseDecisionForm(inSheet: true),
    ),
  );
}

/// What to do with a case the moderator holds: the usual decisions, the rule,
/// and two texts that never mix: one the person reads, one that stays with
/// the moderators.
class CaseDecisionForm extends StatefulWidget {
  const CaseDecisionForm({super.key, this.inSheet = false});

  /// In a sheet of its own; else beside the evidence, with Release under it.
  final bool inSheet;

  @override
  State<CaseDecisionForm> createState() => _CaseDecisionFormState();
}

class _CaseDecisionFormState extends State<CaseDecisionForm> {
  late final pb.ModerationCase _case = context
      .read<CaseDetailCubit>()
      .state
      .moderationCase!;
  late final List<(CaseDecision, String)> _usual = usualDecisions(
    _case.targetType,
  );
  late CaseDecision _decision = _usual.first.$1;
  late String _rule = ruleFor(
    caseReasons(_case).firstOrNull?.reason ??
        pb.ReportReason.REPORT_REASON_UNSPECIFIED,
  );
  bool _other = false;
  final _message = TextEditingController();
  final _note = TextEditingController();

  bool get _canRemove => _usual.any((d) => d.$1.remove);

  @override
  void dispose() {
    _message.dispose();
    _note.dispose();
    super.dispose();
  }

  void _choose(CaseDecision decision, {bool other = false}) => setState(() {
    _decision = decision;
    _other = other;
  });

  void _measure(pb.EnforcementKind kind) {
    final days = measureDays(kind);
    _choose(
      CaseDecision(
        remove: _decision.remove,
        kind: kind,
        days: days.isEmpty
            ? 0
            : days.contains(_decision.days)
            ? _decision.days
            : days.first,
      ),
      other: true,
    );
  }

  static int _left(TextEditingController text) =>
      kMaxStaffNoteCodePoints - text.text.trim().runes.length;

  void _apply() {
    final cubit = context.read<CaseDetailCubit>();
    if (widget.inSheet) Navigator.of(context).pop();
    unawaited(
      cubit.decide(
        _decision,
        ruleCode: _rule,
        note: _note.text.trim(),
        // Written for a decision that has a reader, then another one chosen:
        // it is not sent.
        message: _decision.reachesAuthor ? _message.text.trim() : '',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final busy = context.select((CaseDetailCubit c) => c.state.busy);
    final fits =
        _left(_note) >= 0 && (!_decision.reachesAuthor || _left(_message) >= 0);
    final apply = AppPillButton(
      key: const ValueKey('case-apply'),
      label: 'Apply decision',
      size: AppButtonSize.large,
      busy: busy,
      onPressed: fits ? _apply : null,
    );
    if (widget.inSheet) {
      return AppSheetForm(
        title: 'Decision',
        action: apply,
        children: [
          const SizedBox(height: AppSpacing.md),
          ..._fields(busy),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ConsoleTitle('Decision'),
        const SizedBox(height: 14),
        ..._fields(busy),
        const SizedBox(height: AppSpacing.md),
        apply,
        const SizedBox(height: AppSpacing.sm),
        AppPillButton(
          key: const ValueKey('case-release'),
          label: 'Release case',
          variant: AppButtonVariant.text,
          onPressed: busy ? null : context.read<CaseDetailCubit>().release,
        ),
      ],
    );
  }

  List<Widget> _fields(bool busy) => [
    for (final (decision, label) in _usual) ...[
      // The other measures come before "No rule broken", the last one.
      if (decision.breaksNoRule) _otherMeasure(busy),
      _ChoiceCard(
        key: ValueKey('decision-$label'),
        label: label,
        chosen: !_other && _decision == decision,
        onTap: busy ? null : () => _choose(decision),
      ),
    ],
    if (!_decision.breaksNoRule)
      Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: AppChoiceField<String>(
          key: const ValueKey('decision-rule'),
          label: 'Rule',
          values: kCommunityRules.keys.toList(),
          selected: _rule,
          text: ruleCodeLabel,
          enabled: !busy,
          onSelected: (rule) => setState(() => _rule = rule),
        ),
      ),
    if (_decision.reachesAuthor)
      _text('Note for the author', 'They will see this', _message, busy),
    _text('Note for moderators', 'Never shown to the author', _note, busy),
  ];

  Widget _text(
    String label,
    String helper,
    TextEditingController controller,
    bool busy,
  ) => AppTextField(
    label: label,
    helper: helper,
    controller: controller,
    enabled: !busy,
    minLines: 2,
    maxLines: 5,
    textCapitalization: TextCapitalization.sentences,
    limit: _left(controller) <= 100 ? kMaxStaffNoteCodePoints : null,
    remaining: _left(controller),
    onChanged: (_) => setState(() {}),
    gapAbove: AppSpacing.md,
  );

  Widget _otherMeasure(bool busy) {
    final theme = Theme.of(context);
    final kind = _decision.kind ?? kAccountMeasures.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ChoiceCard(
          key: const ValueKey('decision-other'),
          label: kOtherMeasure,
          chosen: _other,
          onTap: busy ? null : () => _measure(kind),
        ),
        if (_other)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.smd),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppChoiceField<pb.EnforcementKind>(
                  key: const ValueKey('decision-measure'),
                  label: 'Measure',
                  values: kAccountMeasures,
                  selected: kind,
                  text: measureLabel,
                  enabled: !busy,
                  onSelected: _measure,
                ),
                const SizedBox(height: 6),
                Text(
                  measureEffect(kind),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (measureDays(kind).isNotEmpty)
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final d in measureDays(kind))
                        AppFilterPill(
                          key: ValueKey('decision-days-$d'),
                          label: '$d day${d == 1 ? '' : 's'}',
                          selected: _decision.days == d,
                          onPressed: busy
                              ? null
                              : () => _choose(
                                  CaseDecision(
                                    remove: _decision.remove,
                                    kind: kind,
                                    days: d,
                                  ),
                                  other: true,
                                ),
                        ),
                    ],
                  ),
                if (_canRemove)
                  SettingsRow(
                    icon: null,
                    title: 'Remove the post too',
                    toggled: _decision.remove,
                    onTap: busy
                        ? null
                        : () => _choose(
                            CaseDecision(
                              remove: !_decision.remove,
                              kind: kind,
                              days: _decision.days,
                            ),
                            other: true,
                          ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// One decision: a ring and its words on a card of its own.
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    super.key,
    required this.label,
    required this.chosen,
    required this.onTap,
  });

  final String label;
  final bool chosen;

  /// Null: disabled.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final radius = BorderRadius.circular(AppRadius.field);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.smd),
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: chosen,
        enabled: onTap != null,
        label: label,
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: chosen ? colors.tealTint : theme.colorScheme.surfaceContainer,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: chosen
                ? BorderSide(color: colors.accentText, width: 2)
                : BorderSide(color: colors.hairline),
          ),
          child: AppInkWell(
            onTap: onTap,
            focusOutset: AppFocusEdge.insideBorder,
            borderRadius: radius,
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                minHeight: AppSpacing.minTapTarget,
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 11,
                ),
                child: Row(
                  spacing: 12,
                  children: [
                    SettingsRing(chosen: chosen),
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: AppFontSize.body,
                          fontWeight: AppTypeTokens.weightLabel,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
