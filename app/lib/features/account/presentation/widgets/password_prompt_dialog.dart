import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../../../shared/widgets/primitives/overlays/app_prompt_dialog.dart';

/// Asks a password-account user for their password so the app can
/// re-authenticate before a sensitive account call. Returns null when the
/// user dismisses it (the account cubit treats that as "cancelled": nothing
/// is sent). Plug it into `AccountCubit`'s `PasswordPrompt`.
Future<String?> showPasswordPromptDialog(BuildContext context) => showAppPrompt(
  context,
  title: 'Confirm it is you',
  label: 'Password',
  confirmLabel: 'Continue',
  kind: AppFieldKind.currentPassword,
  allowEmpty: false,
  // A password may start or end with a space.
  trim: false,
);
