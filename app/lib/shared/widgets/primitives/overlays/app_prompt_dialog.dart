import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../buttons/app_pill_button.dart';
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
  bool obscureText = false,
  bool trim = true,
  Iterable<String>? autofillHints,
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
    obscureText: obscureText,
    trim: trim,
    autofillHints: autofillHints,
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
    required this.obscureText,
    required this.trim,
    required this.autofillHints,
  });

  final String title;
  final String label;
  final String confirmLabel;
  final String initialText;
  final String? helperText;
  final int? maxLength;
  final bool multiline;
  final bool allowEmpty;
  final bool obscureText;
  final bool trim;
  final Iterable<String>? autofillHints;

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
      body: TextField(
        controller: _controller,
        autofocus: true,
        obscureText: widget.obscureText,
        autofillHints: widget.autofillHints,
        maxLength: widget.maxLength,
        minLines: widget.multiline ? 3 : 1,
        maxLines: widget.multiline ? 6 : 1,
        keyboardType: widget.multiline ? TextInputType.multiline : null,
        textInputAction: widget.multiline ? null : TextInputAction.done,
        onSubmitted: widget.multiline ? null : (_) => _submit(),
        decoration: InputDecoration(
          labelText: widget.label,
          helperText: widget.helperText,
          helperMaxLines: 3,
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
