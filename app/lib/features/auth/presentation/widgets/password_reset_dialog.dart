import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'email_password_form.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../data/auth_repository.dart';
import '../bloc/password_reset_cubit.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';

/// Asks for the email and sends a link to choose a new password: a sheet on a
/// phone, a dialog on wider windows. It never says whether an account uses the
/// address.
Future<void> showPasswordResetDialog(BuildContext context, String email) {
  final repository = context.read<AuthRepository>();
  Widget content(BuildContext _) => BlocProvider(
    create: (_) => PasswordResetCubit(repository),
    child: _PasswordResetDialog(email: email),
  );
  if (MediaQuery.sizeOf(context).width < AppBreakpoints.mobile) {
    return showAppSheet<void>(
      context: context,
      semanticLabel: 'Reset your password',
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: content(context),
      ),
    );
  }
  return showAppDialog<void>(context: context, maxWidth: 440, builder: content);
}

class _PasswordResetDialog extends StatefulWidget {
  const _PasswordResetDialog({required this.email});
  final String email;
  @override
  State<_PasswordResetDialog> createState() => _PasswordResetDialogState();
}

class _PasswordResetDialogState extends State<_PasswordResetDialog> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: widget.email);
  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  void _send() {
    if (_form.currentState?.validate() ?? false) {
      context.read<PasswordResetCubit>().send(_email.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final theme = Theme.of(context);
    return BlocBuilder<PasswordResetCubit, PasswordResetState>(
      builder: (context, state) => AppDialog(
        title: state.sent ? 'Check your email' : 'Reset your password',
        titleContent: Text(
          state.sent ? 'Check your email' : 'Reset your password',
          style: theme.textTheme.headlineLarge,
        ),
        body: state.sent
            ? const Text(
                'If an account uses that email, you’ll receive a password reset link. Check your inbox and spam folder.',
              )
            : Form(
                key: _form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'We’ll email a link to choose a new one.',
                      style: AppTextStyles.dzBody(theme)
                          .copyWith(color: theme.colorScheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 20),
                    EntryField(
                      label: 'Email address',
                      child: TextFormField(
                        controller: _email,
                        enabled: !state.busy,
                        autofocus: true,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          prefixIcon: entryFieldIcon(context, DzIcons.mail),
                        ),
                        validator: (value) =>
                            RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                                .hasMatch(value?.trim() ?? '')
                            ? null
                            : 'Enter a valid email',
                        onFieldSubmitted: (_) => _send(),
                      ),
                    ),
                    if (state.error != null) ...[
                      const SizedBox(height: 12),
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
              ),
        actions: [
          AppPillButton(
            label: state.sent ? 'Done' : 'Cancel',
            variant: phone && !state.sent
                ? AppButtonVariant.text
                : AppButtonVariant.outline,
            size: AppButtonSize.large,
            onPressed: () => Navigator.of(context).pop(),
          ),
          if (!state.sent)
            AppPillButton(
              label: 'Send reset link',
              size: AppButtonSize.large,
              busy: state.busy,
              onPressed: _send,
            ),
        ],
      ),
    );
  }
}
