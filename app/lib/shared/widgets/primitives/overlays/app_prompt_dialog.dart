import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../buttons/app_pill_button.dart';
import '../inputs/app_text_field.dart';
import 'app_dialog.dart';

/// Asks for one line or one paragraph of text: a password, a new name, a
/// caption. The text as typed when confirmed ([trim] cuts the space around
/// it), null when cancelled.
///
/// [allowEmpty] false keeps the confirm button off until something is typed.
/// A [multiline] field starts at three lines and Enter breaks the line;
/// otherwise Enter confirms.
Future<String?> showAppPrompt(
  BuildContext context, {
  required String title,
  required String label,
  required String confirmLabel,
  String initialText = '',
  String? helperText,
  int? maxLength,
  bool multiline = false,
  bool allowEmpty = true,
  AppFieldKind kind = AppFieldKind.plain,
  bool trim = true,
}) => showAppDialog<String>(
  context: context,
  maxWidth: AppSize.alertDialogMax,
  builder: (_) => _AppPromptDialog(
    title: title,
    label: label,
    confirmLabel: confirmLabel,
    initialText: initialText,
    helperText: helperText,
    maxLength: maxLength,
    multiline: multiline,
    allowEmpty: allowEmpty,
    kind: kind,
    trim: trim,
  ),
);

/// Owns its controller, so the field is never built with a disposed one while
/// the dialog animates out.
class _AppPromptDialog extends StatefulWidget {
  const _AppPromptDialog({
    required this.title,
    required this.label,
    required this.confirmLabel,
    required this.initialText,
    required this.helperText,
    required this.maxLength,
    required this.multiline,
    required this.allowEmpty,
    required this.kind,
    required this.trim,
  });

  final String title;
  final String label;
  final String confirmLabel;
  final String initialText;
  final String? helperText;
  final int? maxLength;
  final bool multiline;
  final bool allowEmpty;
  final AppFieldKind kind;
  final bool trim;

  @override
  State<_AppPromptDialog> createState() => _AppPromptDialogState();
}

class _AppPromptDialogState extends State<_AppPromptDialog> {
  late final _controller = TextEditingController(text: widget.initialText);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _text => widget.trim ? _controller.text.trim() : _controller.text;

  bool get _ready => widget.allowEmpty || _text.isNotEmpty;

  void _submit() {
    if (_ready) Navigator.of(context).pop(_text);
  }

  @override
  Widget build(BuildContext context) {
    return AppDialog(
      title: widget.title,
      body: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) => AppTextField(
          label: widget.label,
          kind: widget.kind,
          controller: _controller,
          autofocus: true,
          minLines: widget.multiline ? 3 : 1,
          maxLines: widget.multiline ? 6 : 1,
          textInputAction: widget.multiline ? null : TextInputAction.done,
          onSubmitted: widget.multiline ? null : (_) => _submit(),
          helper: widget.helperText,
          inputFormatters: [
            if (widget.maxLength case final max?)
              LengthLimitingTextInputFormatter(max),
          ],
          limit: widget.maxLength,
          remaining: switch (widget.maxLength) {
            final max? => max - _controller.text.characters.length,
            null => null,
          },
        ),
      ),
      actions: [
        AppPillButton(
          label: 'Cancel',
          variant: AppButtonVariant.outline,
          onPressed: () => Navigator.of(context).pop(),
        ),
        ListenableBuilder(
          listenable: _controller,
          builder: (context, _) => AppPillButton(
            label: widget.confirmLabel,
            onPressed: _ready ? _submit : null,
          ),
        ),
      ],
    );
  }
}
