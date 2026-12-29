import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/inputs/app_text_field.dart';
import '../../domain/password_policy.dart';
import 'password_reset_dialog.dart';

/// Lays out the form's two parts; the page decides where the submit button
/// sits (pinned to the bottom on phones, under the fields on wider screens).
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
    this.confirmPassword = false,
    required this.builder,
    this.notice,
    this.formError,
  });

  final String submitLabel;
  final bool isSubmitting;
  final bool showSubmitSpinner;
  final bool confirmPassword;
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

enum _Entry { email, password, confirm }

class _EmailPasswordFormState extends State<EmailPasswordForm> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  /// A field says what is wrong with it once the person has typed in it or
  /// tried to send, so an untouched one never shows an error early.
  final _checked = ValueNotifier(const <_Entry>{});

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    _checked.dispose();
    super.dispose();
  }

  String? _wrong(_Entry entry) => switch (entry) {
    _Entry.email => emailFieldError(_emailController.text),
    _Entry.password when _passwordController.text.isEmpty =>
      'Enter your password',
    _Entry.password
        when widget.confirmPassword &&
            !meetsPasswordMinimum(_passwordController.text) =>
      'Use at least $kMinNewPasswordLength characters',
    _Entry.confirm
        when widget.confirmPassword &&
            _confirmController.text != _passwordController.text =>
      'Passwords do not match',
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
    final match =
        _confirmController.text.isNotEmpty &&
        _confirmController.text == _passwordController.text;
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
          enabled: !widget.isSubmitting,
          textInputAction: TextInputAction.next,
          hint: 'you@example.com',
          prefixIcon: DzIcons.mail,
          error: _error(_Entry.email),
          keepsMessageLine: true,
          onChanged: (_) => _check(_Entry.email),
        ),
        const SizedBox(height: _gap),
        AppTextField(
          label: widget.confirmPassword ? 'Create a password' : 'Password',
          kind: widget.confirmPassword
              ? AppFieldKind.newPassword
              : AppFieldKind.currentPassword,
          controller: _passwordController,
          enabled: !widget.isSubmitting,
          textInputAction: widget.confirmPassword
              ? TextInputAction.next
              : TextInputAction.done,
          prefixIcon: DzIcons.lock,
          error: _error(_Entry.password),
          onChanged: (_) => _check(_Entry.password),
          onSubmitted: widget.confirmPassword ? null : (_) => _submit(),
        ),
        if (widget.confirmPassword) ...[
          const SizedBox(height: AppSpacing.sm),
          PasswordMeter(password: _passwordController),
        ],
        if (!widget.confirmPassword)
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
        if (widget.confirmPassword) ...[
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Confirm password',
            kind: AppFieldKind.newPassword,
            controller: _confirmController,
            enabled: !widget.isSubmitting,
            textInputAction: TextInputAction.done,
            prefixIcon: DzIcons.lock,
            error: _error(_Entry.confirm),
            helper: match ? 'Passwords match' : null,
            helperColor: context.appColors.accentText,
            keepsMessageLine: true,
            onChanged: (_) => _check(_Entry.confirm),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Only the fields follow the typing, not the page around them. The second
    // password is checked again as the first one changes.
    final fields = ListenableBuilder(
      listenable: Listenable.merge([
        _emailController,
        _passwordController,
        _confirmController,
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

/// How strong the new password is, as it is typed: four bars and a word.
/// Until it is long enough the word is the one rule there is (the same
/// minimum the form validates), so the line never changes height.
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

  static const _short = 'At least $kMinNewPasswordLength characters';
  static const _labels = [_short, _short, 'Good', 'Strong'];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: password,
    builder: (context, _) {
      final theme = Theme.of(context);
      final level = strength(password.text);
      final fill = level == 1
          ? theme.colorScheme.error
          : context.appColors.accentText;
      return Semantics(
        label: 'Password strength: ${_labels[level]}',
        excludeSemantics: true,
        child: LayoutBuilder(
          builder: (context, box) => Row(
            spacing: 10,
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
              // Large text wraps before it takes the bars' room.
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: box.maxWidth * .5),
                child: Text(
                  _labels[level],
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: level >= 2
                        ? context.appColors.accentText
                        : theme.colorScheme.onSurfaceVariant,
                    fontWeight: level >= 2 ? AppTypeTokens.weightUi : null,
                  ),
                ),
              ),
            ],
          ),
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
