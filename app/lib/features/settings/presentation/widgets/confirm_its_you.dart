import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../account/presentation/widgets/password_prompt_dialog.dart';
import '../../../auth/data/auth_repository.dart';
import '../../../auth/domain/auth_failure.dart';
import '../../../messages/presentation/e2ee/encryption_copy.dart';

/// Human-readable label for a Firebase sign-in provider id.
String signInProviderLabel(String providerId) => switch (providerId) {
  'google.com' => 'Google',
  'apple.com' => 'Apple',
  'password' => 'Email & password',
  _ => providerId,
};

/// Icon for a Firebase sign-in provider id.
IconData signInProviderIcon(String providerId) => switch (providerId) {
  'google.com' => Icons.g_mobiledata,
  'apple.com' => Icons.apple,
  'password' => Icons.email_outlined,
  _ => Icons.key_outlined,
};

List<String> _safeLinkedProviders(AuthRepository auth) {
  try {
    return auth.linkedSignInProviders;
  } catch (_) {
    // Test mocks that only stub `reauthUsesPassword` + `reauthenticate`.
    return const [];
  }
}

/// "Confirm it's you" before a sensitive action (REMOTE device removal,
/// confirming or removing a sign-in method): the user signs in again so the
/// call that follows is inside the server's recent-sign-in window.
///
/// When multiple providers are linked (or supplied in [allowedProviders]),
/// shows a picker so the user chooses which confirmed method to re-authenticate
/// with (preventing a thief-linked Google provider from hijacking a password
/// owner's re-auth).
///
/// - A single password-only account goes straight to the password prompt
///   unless [again] is true.
/// - A single Google or Apple account shows the confirmation dialog whose
///   Continue starts the provider sign-in inside the tap (web popup safe).
///
/// [again]: the call answered REAUTH_REQUIRED (missed the window) and the same
/// prompt is asked again, with the "expired" text. True only when the sign-in
/// succeeded; cancel is false; any other failure shows its text and is false.
Future<bool> confirmItsYou(
  BuildContext context,
  AuthRepository auth, {
  bool again = false,
  String? body,
  List<String>? allowedProviders,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final promptBody = again ? kConfirmItsYouAgainBody : (body ?? kConfirmItsYouBody);

  Future<String?> promptPassword() => context.mounted
      ? showPasswordPromptDialog(context)
      : Future<String?>.value();

  Future<bool> runReauth(Future<ReauthResult> Function() call) async {
    try {
      await call();
      return true;
    } on AuthCancelled {
      return false;
    } on AuthFailure catch (failure) {
      if (failure.message.isNotEmpty) {
        messenger?.showAppSnack(failure.message);
      }
      return false;
    }
  }

  final providers = allowedProviders ?? _safeLinkedProviders(auth);

  if (providers.length > 1) {
    final started = await showAppMaterialDialog<Future<bool>>(
      context: context,
      builder: (_) => _ReauthMethodPickerDialog(
        body: promptBody,
        providers: providers,
        onSelect: (providerId) {
          Future<bool> start() => runReauth(
            () => auth.reauthenticateWithProvider(
              providerId,
              promptPassword: promptPassword,
            ),
          );
          // Password opens a Flutter dialog; defer to a microtask so the picker
          // dialog finishes popping before the password dialog is pushed.
          // Google/Apple start synchronously inside the tap (web popup safe).
          return providerId == 'password' ? Future.microtask(start) : start();
        },
      ),
    );
    return started == null ? false : await started;
  }

  if (providers.length == 1 && allowedProviders != null) {
    final providerId = providers.first;
    Future<bool> signIn() => runReauth(
      () => auth.reauthenticateWithProvider(
        providerId,
        promptPassword: promptPassword,
      ),
    );
    if (providerId == 'password' && !again) return signIn();
    final started = await showAppMaterialDialog<Future<bool>>(
      context: context,
      builder: (_) => _ConfirmItsYouDialog(
        body: promptBody,
        onContinue: signIn,
      ),
    );
    return started == null ? false : await started;
  }

  // Single linked provider (or legacy mock without linkedSignInProviders):
  // preserve the exact existing order and reauthenticate() call.
  final password = auth.reauthUsesPassword;
  Future<bool> signIn() =>
      runReauth(() => auth.reauthenticate(promptPassword: promptPassword));

  // N6: asked again, a password account sees why (the expired text) before
  // its password prompt, like every other account.
  if (password && !again) return signIn();
  final started = await showAppMaterialDialog<Future<bool>>(
    context: context,
    builder: (_) => _ConfirmItsYouDialog(
      body: promptBody,
      onContinue: signIn,
    ),
  );
  return started == null ? false : await started;
}

class _ReauthMethodPickerDialog extends StatefulWidget {
  const _ReauthMethodPickerDialog({
    required this.body,
    required this.providers,
    required this.onSelect,
  });

  final String body;
  final List<String> providers;
  final Future<bool> Function(String providerId) onSelect;

  @override
  State<_ReauthMethodPickerDialog> createState() =>
      _ReauthMethodPickerDialogState();
}

class _ReauthMethodPickerDialogState extends State<_ReauthMethodPickerDialog> {
  bool _started = false;

  void _pick(String providerId) {
    if (_started) return;
    _started = true;
    // Started inside the tap (a web popup needs the gesture); the dialog
    // closes with the sign-in's future.
    Navigator.of(context).pop(widget.onSelect(providerId));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(kConfirmItsYouTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.body),
          const SizedBox(height: AppSpacing.md),
          for (final providerId in widget.providers)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: OutlinedButton.icon(
                onPressed: () => _pick(providerId),
                icon: Icon(signInProviderIcon(providerId)),
                label: Text(signInProviderLabel(providerId)),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

class _ConfirmItsYouDialog extends StatefulWidget {
  const _ConfirmItsYouDialog({required this.body, required this.onContinue});

  final String body;
  final Future<bool> Function() onContinue;

  @override
  State<_ConfirmItsYouDialog> createState() => _ConfirmItsYouDialogState();
}

class _ConfirmItsYouDialogState extends State<_ConfirmItsYouDialog> {
  /// SA Info: one sign-in per dialog, whatever the taps.
  bool _started = false;

  void _continue() {
    if (_started) return;
    _started = true;
    // Started inside the tap (a web popup needs the gesture); the dialog
    // closes with the sign-in's future.
    Navigator.of(context).pop(widget.onContinue());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text(kConfirmItsYouTitle),
      content: Text(widget.body),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _continue,
          child: const Text(kConfirmItsYouAction),
        ),
      ],
    );
  }
}
