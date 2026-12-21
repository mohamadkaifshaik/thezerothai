import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../domain/enforcement_copy.dart';
import 'console_copy.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';

/// What the resolve dialog answers.
typedef ResolveChoice = ({pb.CaseAction action, String ruleCode, String note});

/// What the enforce dialog answers.
typedef EnforceChoice = ({
  pb.EnforcementKind kind,
  int durationDays,
  String ruleCode,
  String note,
});

/// Asks how to close a case. Take down is offered for posts only (the server
/// supports no other target yet: group messages go through `opsctl`).
Future<ResolveChoice?> showResolveDialog(
  BuildContext context, {
  required pb.ReportTargetType targetType,
}) => showAppMaterialDialog<ResolveChoice>(
  context: context,
  maxWidth: AppSize.dialogMax,
  builder: (_) => _ResolveDialog(
    takedown: targetType == pb.ReportTargetType.REPORT_TARGET_TYPE_POST,
  ),
);

/// Asks what to enforce against the account behind a case.
Future<EnforceChoice?> showEnforceDialog(BuildContext context) =>
    showAppMaterialDialog<EnforceChoice>(
      context: context,
      maxWidth: AppSize.dialogMax,
      builder: (_) => const _EnforceDialog(),
    );

/// Asks for an optional note before deciding an appeal.
Future<String?> showAppealDecisionDialog(
  BuildContext context, {
  required pb.AppealDecision decision,
}) => showAppMaterialDialog<String>(
  context: context,
  maxWidth: AppSize.dialogMax,
  builder: (_) => _NoteDialog(
    title: decision == pb.AppealDecision.APPEAL_DECISION_OVERTURN
        ? 'Overturn and lift the decision?'
        : 'Keep the decision?',
    confirm: decision == pb.AppealDecision.APPEAL_DECISION_OVERTURN
        ? 'Overturn'
        : 'Uphold',
  ),
);

String? _ruleCodeError(String code) => code.isEmpty
    ? null
    : kRuleCodePattern.hasMatch(code)
    ? null
    : 'Capital letters, digits and _ only (at most 64)';

int _noteLength(String note) => note.trim().runes.length;

class _RuleAndNote extends StatelessWidget {
  const _RuleAndNote({
    required this.rule,
    required this.note,
    required this.onChanged,
  });

  final TextEditingController rule;
  final TextEditingController note;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final remaining = kMaxStaffNoteCodePoints - _noteLength(note.text);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const ValueKey('console-rule-code'),
          controller: rule,
          textCapitalization: TextCapitalization.characters,
          onChanged: (_) => onChanged(),
          decoration: InputDecoration(
            labelText: 'Rule code',
            hintText: 'SPAM_LINKS',
            errorText: _ruleCodeError(rule.text),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          key: const ValueKey('console-note'),
          controller: note,
          minLines: 2,
          maxLines: 4,
          onChanged: (_) => onChanged(),
          decoration: InputDecoration(
            labelText: 'Internal note (optional)',
            helperText: 'Kept in the audit log. Never shown to the user.',
            counterText: '$remaining',
            errorText: remaining < 0 ? 'Too long' : null,
          ),
        ),
      ],
    );
  }
}

bool _validRuleAndNote(String rule, String note) =>
    kRuleCodePattern.hasMatch(rule) &&
    _noteLength(note) <= kMaxStaffNoteCodePoints;

class _ResolveDialog extends StatefulWidget {
  const _ResolveDialog({required this.takedown});

  final bool takedown;

  @override
  State<_ResolveDialog> createState() => _ResolveDialogState();
}

class _ResolveDialogState extends State<_ResolveDialog> {
  pb.CaseAction _action = pb.CaseAction.CASE_ACTION_DISMISS;
  final _rule = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _rule.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = _validRuleAndNote(_rule.text.trim(), _note.text);
    return AlertDialog(
      title: const Text('Resolve case'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioGroup<pb.CaseAction>(
              groupValue: _action,
              onChanged: (a) => setState(() => _action = a ?? _action),
              child: Column(
                children: [
                  const RadioListTile<pb.CaseAction>(
                    key: ValueKey('resolve-dismiss'),
                    value: pb.CaseAction.CASE_ACTION_DISMISS,
                    title: Text('Dismiss: no violation'),
                  ),
                  if (widget.takedown)
                    const RadioListTile<pb.CaseAction>(
                      key: ValueKey('resolve-takedown'),
                      value: pb.CaseAction.CASE_ACTION_TAKEDOWN_CONTENT,
                      title: Text('Take the post down'),
                    ),
                ],
              ),
            ),
            _RuleAndNote(
              rule: _rule,
              note: _note,
              onChanged: () => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('resolve-confirm'),
          onPressed: valid
              ? () => Navigator.pop(context, (
                  action: _action,
                  ruleCode: _rule.text.trim(),
                  note: _note.text.trim(),
                ))
              : null,
          child: const Text('Resolve'),
        ),
      ],
    );
  }
}

class _EnforceDialog extends StatefulWidget {
  const _EnforceDialog();

  @override
  State<_EnforceDialog> createState() => _EnforceDialogState();
}

class _EnforceDialogState extends State<_EnforceDialog> {
  pb.EnforcementKind _kind = pb.EnforcementKind.ENFORCEMENT_KIND_WARN;
  int _days = 0;
  final _rule = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _rule.dispose();
    _note.dispose();
    super.dispose();
  }

  void _pick(pb.EnforcementKind kind) {
    final durations = enforcementDurations(kind);
    setState(() {
      _kind = kind;
      _days = durations.isEmpty
          ? 0
          : (durations.contains(_days) ? _days : durations.first);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final durations = enforcementDurations(_kind);
    final valid = _validRuleAndNote(_rule.text.trim(), _note.text);
    return AlertDialog(
      title: const Text('Enforce on the account'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<pb.EnforcementKind>(
              key: const ValueKey('enforce-kind'),
              initialValue: _kind,
              decoration: const InputDecoration(labelText: 'Decision'),
              items: [
                for (final k in kConsoleEnforcements)
                  DropdownMenuItem(value: k, child: Text(enforcementTitle(k))),
              ],
              onChanged: (k) => k == null ? null : _pick(k),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              enforcementEffect(_kind),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (durations.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final d in durations)
                    ChoiceChip(
                      key: ValueKey('enforce-days-$d'),
                      label: Text('$d day${d == 1 ? '' : 's'}'),
                      selected: _days == d,
                      onSelected: (_) => setState(() => _days = d),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            _RuleAndNote(
              rule: _rule,
              note: _note,
              onChanged: () => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('enforce-confirm'),
          onPressed: valid
              ? () => Navigator.pop(context, (
                  kind: _kind,
                  durationDays: _days,
                  ruleCode: _rule.text.trim(),
                  note: _note.text.trim(),
                ))
              : null,
          child: const Text('Enforce'),
        ),
      ],
    );
  }
}

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.title, required this.confirm});

  final String title;
  final String confirm;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remaining = kMaxStaffNoteCodePoints - _noteLength(_note.text);
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        key: const ValueKey('console-note'),
        controller: _note,
        minLines: 2,
        maxLines: 4,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: 'Internal note (optional)',
          counterText: '$remaining',
          errorText: remaining < 0 ? 'Too long' : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const ValueKey('appeal-decision-confirm'),
          onPressed: remaining < 0
              ? null
              : () => Navigator.pop(context, _note.text.trim()),
          child: Text(widget.confirm),
        ),
      ],
    );
  }
}
