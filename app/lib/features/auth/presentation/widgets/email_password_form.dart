import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../domain/password_policy.dart';
import 'password_reset_dialog.dart';

/// Lays out the form's two parts on the page.
typedef EmailPasswordFormBuilder = Widget Function(
  BuildContext context,
  Widget fields,
  Widget submit,
);

/// Shared email + password input used by both the sign-in and sign-up
/// screens (one form, not two near-copies).
class EmailPasswordForm extends StatefulWidget {
  const EmailPasswordForm({
    super.key,
    required this.submitLabel,
    required this.onSubmit,
    required this.isSubmitting,
    this.showSubmitSpinner = true,
    this.newPassword = false,
    this.initialEmail,
    required this.builder,
    this.notice,
    this.formError,
  });

  final String submitLabel;
  final bool isSubmitting;
  final bool showSubmitSpinner;

  /// The password is chosen here, not an existing one. It is typed once: it can
  /// be shown to check it, and there is a reset for the day it is forgotten.
  final bool newPassword;
  final String? initialEmail;
  final void Function(String email, String password) onSubmit;

  final EmailPasswordFormBuilder builder;

  /// An inline message above the fields (the sign-up "account exists" note).
  final Widget? notice;

  /// A request error (wrong credentials, no network, rate limit) shown in
  /// the reserved line above the submit button, so the page does not jump
  /// when it appears. Null hides it.
  final String? formError;

  @override
  State<EmailPasswordForm> createState() => _EmailPasswordFormState();
}

enum _Entry { email, password }

class _EmailPasswordFormState extends State<EmailPasswordForm> {
  late final _emailController = TextEditingController(
    text: widget.initialEmail,
  );
  final _passwordController = TextEditingController();
  late final _emailFocus = _left(_Entry.email, _emailController);
  late final _passwordFocus = _left(_Entry.password, _passwordController);

  /// A field says what is wrong with it once the person has left it with
  /// something in it, or tried to send: never while they are still typing it
  /// for the first time. From then on it follows the typing.
  final _checked = ValueNotifier(const <_Entry>{});

  FocusNode _left(_Entry entry, TextEditingController text) {
    final node = FocusNode();
    return node..addListener(() {
      if (!node.hasFocus && text.text.isNotEmpty) _check(entry);
    });
  }

  @override
  void didUpdateWidget(EmailPasswordForm old) {
    super.didUpdateWidget(old);
    // Another rule for the password: what was typed is not wrong yet.
    if (old.newPassword != widget.newPassword) {
      _checked.value = {..._checked.value}..remove(_Entry.password);
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _checked.dispose();
    super.dispose();
  }

  String? _wrong(_Entry entry) => switch (entry) {
    _Entry.email => emailFieldError(_emailController.text),
    _Entry.password when _passwordController.text.isEmpty =>
      'Enter your password',
    _Entry.password
        when widget.newPassword &&
            !meetsPasswordMinimum(_passwordController.text) =>
      'Use at least $kMinNewPasswordLength characters',
    _ => null,
  };

  String? _error(_Entry entry) =>
      _checked.value.contains(entry) ? _wrong(entry) : null;

  void _check(_Entry entry) => _checked.value = {..._checked.value, entry};

  void _submit() {
    if (widget.isSubmitting) return;
    _checked.value = _Entry.values.toSet();
    if (_Entry.values.any((entry) => _wrong(entry) != null)) return;
    widget.onSubmit(_emailController.text.trim(), _passwordController.text);
  }

  /// The error line under each field is reserved, so this is all the space
  /// there is between two of them.
  static const double _gap = 2;

  Widget _fields(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.notice case final notice?) ...[
          notice,
          const SizedBox(height: AppSpacing.md),
        ],
        AppTextField(
          label: 'Email address',
          kind: AppFieldKind.email,
          controller: _emailController,
          focusNode: _emailFocus,
          enabled: !widget.isSubmitting,
          textInputAction: TextInputAction.next,
          hint: 'you@example.com',
          prefixIcon: DzIcons.mail,
          error: _error(_Entry.email),
          keepsMessageLine: true,
        ),
        const SizedBox(height: _gap),
        AppTextField(
          label: widget.newPassword ? 'Create a password' : 'Password',
          kind: widget.newPassword
              ? AppFieldKind.newPassword
              : AppFieldKind.currentPassword,
          controller: _passwordController,
          focusNode: _passwordFocus,
          enabled: !widget.isSubmitting,
          textInputAction: TextInputAction.done,
          prefixIcon: DzIcons.lock,
          error: _error(_Entry.password),
          keepsMessageLine: widget.newPassword,
          onSubmitted: (_) => _submit(),
        ),
        if (widget.newPassword)
          PasswordMeter(password: _passwordController)
        else
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: AppTextAction(
                label: 'Forgot password?',
                onPressed: widget.isSubmitting
                    ? null
                    : () => showPasswordResetDialog(
                        context,
                        _emailController.text.trim(),
                      ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Only the fields follow the typing, not the page around them.
    final fields = ListenableBuilder(
      listenable: Listenable.merge([
        _emailController,
        _passwordController,
        _checked,
      ]),
      builder: (context, _) => _fields(context),
    );
    final submit = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthFormError(message: widget.formError),
        AppPillButton(
          label: widget.submitLabel,
          busy: widget.isSubmitting && widget.showSubmitSpinner,
          size: AppButtonSize.large,
          onPressed: widget.isSubmitting ? null : _submit,
        ),
      ],
    );
    // One group: a password manager fills and saves both together.
    return AutofillGroup(
      child: Builder(
        builder: (context) => widget.builder(context, fields, submit),
      ),
    );
  }
}

/// The reserved line above an auth submit button: empty until a request
/// fails, then the reason with an error glyph, announced once. It keeps a
/// fixed minimum height either way, so a message appearing does not move the
/// button or anything under it.
class AuthFormError extends StatelessWidget {
  const AuthFormError({super.key, required this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final message = this.message;
    final color = theme.colorScheme.error;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppAuthLayout.formErrorSlot),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: message == null || message.isEmpty
            ? const SizedBox.shrink()
            : Semantics(
                liveRegion: true,
                container: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: DzIcon(
                          DzIcons.warning,
                          size: AppIconSize.sm,
                          color: color,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          message,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: color,
                            fontWeight: AppTypeTokens.weightLabel,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

/// How strong the new password is, as it is typed: four bars and a word, over
/// the one rule there is, with a way to meet it.
class PasswordMeter extends StatelessWidget {
  const PasswordMeter({super.key, required this.password});

  final TextEditingController password;

  /// How many bars each strength fills.
  static const _bars = [0, 1, 3, 4];

  /// 0 (empty) to 3 (strong). Length is the only requirement; variety only
  /// raises the hint.
  static int strength(String value) {
    if (value.isEmpty) return 0;
    if (!meetsPasswordMinimum(value)) return 1;
    var kinds = 0;
    if (RegExp('[a-z]').hasMatch(value)) kinds++;
    if (RegExp('[A-Z]').hasMatch(value)) kinds++;
    if (RegExp('[0-9]').hasMatch(value)) kinds++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(value)) kinds++;
    return value.runes.length >= 20 || kinds >= 3 ? 3 : 2;
  }

  static const _rule =
      '$kMinNewPasswordLength characters or more. A few words work well.';
  static const _words = ['', 'Too short', 'Good', 'Strong'];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: password,
    builder: (context, _) {
      final theme = Theme.of(context);
      final level = strength(password.text);
      // Not red while it is still being typed.
      final fill = level == 1
          ? theme.colorScheme.onSurfaceVariant
          : context.appColors.accentText;
      return Semantics(
        label: [
          if (level > 0) 'Password strength: ${_words[level]}',
          _rule,
        ].join('. '),
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Row(
              spacing: 6,
              children: [
                for (var i = 1; i <= 4; i++)
                  Expanded(
                    child: AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 160),
                      height: 4,
                      decoration: BoxDecoration(
                        color: i <= _bars[level]
                            ? fill
                            : theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                  ),
                // Keeps the line's height while there is no word.
                Text(
                  _words[level],
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: fill,
                    fontWeight: AppTypeTokens.weightUi,
                  ),
                ),
              ],
            ),
            Text(
              _rule,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// What is wrong with an email address typed on the entry pages.
String? emailFieldError(String text) {
  final email = text.trim();
  if (email.isEmpty) return 'Enter your email';
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)
      ? null
      : 'Enter a valid email';
}
