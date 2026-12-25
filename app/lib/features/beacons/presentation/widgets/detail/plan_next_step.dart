import 'package:material_ui/material_ui.dart';

import '../../../../../shared/widgets/primitives/inputs/character_counter.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../../../shared/widgets/primitives/inputs/app_labeled_field.dart';
import '../../../domain/beacon_text_rules.dart';
import '../../../domain/beacons_feature_flag.dart';
import '../cards/plan_card_frame.dart';
import 'join_note_sheet.dart' show kJoinNoteRequiredLine;

/// Where the viewer stands with a plan and what they can do about it.
class PlanNextStep {
  const PlanNextStep({
    required this.title,
    required this.line,
    this.color,
    this.action,
    this.others = const [],
  });

  final String title;
  final String line;

  /// The title's colour, when it is a state of its own ("You're going").
  final Color? color;

  /// The one main button.
  final Widget? action;

  /// The buttons under it, where there is room for them.
  final List<Widget> others;
}

const _key = ValueKey('plan-next-step');

/// [step] pinned under the page: its words, then its main button.
class PlanStepBar extends StatelessWidget {
  const PlanStepBar(this.step, {super.key, required this.gutter});

  final PlanNextStep step;

  /// The page's side margin, so that both line up.
  final double gutter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      key: _key,
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding:
            EdgeInsets.symmetric(horizontal: gutter, vertical: AppSpacing.smd) +
            shellBottomInsets(context),
        child: LayoutBuilder(
          builder: (context, box) => Row(
            spacing: 10,
            children: [
              Expanded(child: _StepWords(step, compact: true)),
              if (step.action case final action?)
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth * .55),
                  child: action,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [step] as a card beside the page, with [note] between its words and its
/// buttons.
class PlanStepCard extends StatelessWidget {
  const PlanStepCard(this.step, {super.key, this.note});

  final PlanNextStep step;
  final Widget? note;

  @override
  Widget build(BuildContext context) => PlanCardFrame(
    key: _key,
    onTap: null,
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.smd,
        children: [_StepWords(step), ?note, ?step.action, ...step.others],
      ),
    ),
  );
}

class _StepWords extends StatelessWidget {
  const _StepWords(this.step, {this.compact = false});

  final PlanNextStep step;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = compact
        ? AppTextStyles.dzRowTitleS(theme)
        : AppTextStyles.dzCardTitle(theme);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: 2,
        children: [
          Text(step.title, style: title.copyWith(color: step.color)),
          Text(step.line, style: AppTextStyles.dzMeta(theme)),
        ],
      ),
    );
  }
}

/// The note sent with a request to join, 140 characters at most.
class PlanNoteField extends StatelessWidget {
  const PlanNoteField({
    super.key,
    required this.controller,
    required this.organiser,
    required this.needed,
    required this.enabled,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String organiser;

  /// The request is not sent without a note.
  final bool needed;
  final bool enabled;
  final ValueChanged<String> onChanged;

  int get _left => kBeaconNoteMaxLength - beaconTextLength(controller.text);

  @override
  Widget build(BuildContext context) => AppLabeledField(
    label: needed ? 'Note for $organiser' : 'Note for $organiser, optional',
    controller: controller,
    enabled: enabled,
    hint: 'Hi! I sketch on weekends too.',
    gapAbove: 0,
    helper: needed ? '$kJoinNoteRequiredLine.' : null,
    minLines: 2,
    maxLines: 4,
    textInputAction: TextInputAction.done,
    textCapitalization: TextCapitalization.sentences,
    // The count comes when it starts to matter.
    remaining: _left <= CharacterCounter.warnAt ? _left : null,
    error: beaconFieldError(
      beaconNoteIssue(controller.text),
      max: kBeaconNoteMaxLength,
    ),
    limit: kBeaconNoteMaxLength,
    onChanged: onChanged,
  );
}
