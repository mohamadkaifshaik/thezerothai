import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'email_password_form.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../data/auth_repository.dart';
import '../bloc/password_reset_cubit.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet_form.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';

/// Asks for the email and sends a link to choose a new password: a sheet on a
/// phone, a dialog on wider windows. It never says whether an account uses the
/// address.
Future<void> showPasswordResetDialog(BuildContext context, String email) {
  final repository = context.read<AuthRepository>();
  return showAppSheet<void>(
    context: context,
    semanticLabel: 'Reset your password',
    tabletDialogMaxWidth: 440,
    builder: (_) => BlocProvider(
      create: (_) => PasswordResetCubit(repository),
      child: _PasswordResetDialog(email: email),
    ),
  );
}

class _PasswordResetDialog extends StatefulWidget {
  const _PasswordResetDialog({required this.email});
  final String email;
  @override
  State<_PasswordResetDialog> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends State<_PasswordResetDialog> {
  String? _error;
  late final _email = TextEditingController(text: widget.email);
  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _send() {
    // Whatever is wrong with it, this page asks for the same thing.
    final error = emailFieldError(_email.text) == null
        ? null
        : 'Enter a valid email';
    setState(() => _error = error);
    if (error == null) {
      context.read<PasswordResetCubit>().send(_email.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return BlocBuilder<PasswordResetCubit, PasswordResetState>(
      builder: (context, state) => state.sent
          ? AppSheetForm(
              large: true,
              title: 'Check your email',
              note:
                  'If an account uses ${_email.text.trim()}, you’ll receive a '
                  'password reset link. Check your inbox and spam folder.',
              cancel: false,
              action: AppPillButton(
                label: 'Done',
                variant: AppButtonVariant.outline,
                size: AppButtonSize.large,
                onPressed: () => Navigator.of(context).pop(),
              ),
            )
          : AppSheetForm(
              large: true,
              title: 'Reset your password',
              note: 'We’ll email a link to choose a new one.',
              action: AppPillButton(
                label: 'Send reset link',
                size: AppButtonSize.large,
                busy: state.busy,
                onPressed: _send,
              ),
              secondary: AppPillButton(
                label: 'Cancel',
                variant: phone
                    ? AppButtonVariant.text
                    : AppButtonVariant.outline,
                size: AppButtonSize.large,
                onPressed: () => Navigator.of(context).pop(),
              ),
              children: [
                const SizedBox(height: 20),
                AppTextField(
                  label: 'Email address',
                  kind: AppFieldKind.email,
                  controller: _email,
                  enabled: !state.busy,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  prefixIcon: DzIcons.mail,
                  error: _error,
                  onSubmitted: (_) => _send(),
                ),
                if (state.error != null) ...[
                  const SizedBox(height: AppSpacing.smd),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      state.error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
