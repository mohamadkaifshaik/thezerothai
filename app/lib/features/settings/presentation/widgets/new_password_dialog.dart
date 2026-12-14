import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';

/// The shortest password the app accepts (the sign-up rule and the weak
/// password message).
const kMinNewPasswordLength = 8;

/// Asks for a new password twice. Returns it when both fields match and it is
/// at least [kMinNewPasswordLength] characters, or null when the user cancels.
/// Firebase can still refuse it as weak; the caller shows that.
Future<String?> showNewPasswordDialog(BuildContext context) {
  return showAppMaterialDialog<String>(
    context: context,
    builder: (_) => const _NewPasswordDialog(),
  );
}

class _NewPasswordDialog extends StatefulWidget {
  const _NewPasswordDialog();

  @override
  State<_NewPasswordDialog> createState() => _NewPasswordDialogState();
}

class _NewPasswordDialogState extends State<_NewPasswordDialog> {
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _password.text;
    if (value.length < kMinNewPasswordLength) {
      setState(
        () => _error = 'Use at least $kMinNewPasswordLength characters.',
      );
      return;
    }
    if (value != _repeat.text) {
      setState(() => _error = "The passwords don't match.");
      return;
    }
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Change password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _password,
            autofocus: true,
            obscureText: true,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(labelText: 'New password'),
          ),
          TextField(
            controller: _repeat,
            obscureText: true,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.newPassword],
            decoration: InputDecoration(
              labelText: 'Repeat new password',
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Change')),
      ],
    );
  }
}
