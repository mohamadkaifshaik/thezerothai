import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../primitives/buttons/app_pill_button.dart';
import '../../primitives/inputs/app_text_field.dart';
import '../../primitives/overlays/app_dialog.dart';
import '../../primitives/display/app_chip.dart';

/// The most code points a moderator's reason has (the server's limit).
const kModerationReasonMaxLength = 160;

/// Asks before a moderator hides a post, bans or removes someone, and lets
/// them say why: one of the community's [rules] in a tap, or their own words.
/// Answers the reason ("" for none), or null when they changed their mind.
Future<String?> askModerationReason(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  List<String> rules = const [],
}) => showAppDialog<String>(
  context: context,
  builder: (_) => _ReasonDialog(
    title: title,
    message: message,
    confirmLabel: confirmLabel,
    rules: rules,
  ),
);

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.rules,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final List<String> rules;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    _reason.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  /// One line, as the server keeps it.
  String get _text => _reason.text.trim().replaceAll(RegExp(r'\s+'), ' ');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tooLong = _text.runes.length > kModerationReasonMaxLength;
    return AppDialog(
      title: widget.title,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.smd,
        children: [
          Text(widget.message, style: theme.textTheme.bodyMedium),
          if (widget.rules.isNotEmpty)
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final (i, rule) in widget.rules.indexed)
                  if ('Rule ${i + 1}, $rule' case final text)
                    AppFilterPill(
                      label: text,
                      maxLines: null,
                      selected: _text == text,
                      onPressed: () => _reason.text = _text == text ? '' : text,
                    ),
              ],
            ),
          AppTextField(
            label: 'Why (optional)',
            kind: AppFieldKind.plain,
            hint: 'Only the owner and moderators see this.',
            controller: _reason,
            errorText: tooLong
                ? 'At most $kModerationReasonMaxLength characters.'
                : null,
          ),
        ],
      ),
      actions: [
        AppPillButton(
          label: 'Cancel',
          variant: AppButtonVariant.text,
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppPillButton(
          label: widget.confirmLabel,
          variant: AppButtonVariant.danger,
          onPressed: tooLong ? null : () => Navigator.of(context).pop(_text),
        ),
      ],
    );
  }
}
