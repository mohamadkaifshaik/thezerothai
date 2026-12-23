import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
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
    this.emailFocusNode,
    this.fieldIcons = false,
    this.dense = false,
    this.builder,
    this.notice,
    this.formError,
  });

  final String submitLabel;
  final bool isSubmitting;
  final bool showSubmitSpinner;
  final bool confirmPassword;
  final FocusNode? emailFocusNode;
  final void Function(String email, String password) onSubmit;

  /// Mail and lock glyphs at the start of the fields (tablet and desktop).
  final bool fieldIcons;

  /// The phone mocks' tighter field rhythm.
  final bool dense;

  /// Defaults to the fields with the submit button under them.
  final EmailPasswordFormBuilder? builder;

  /// An inline message above the fields (the sign-up "account exists" note).
  final Widget? notice;

  /// A request error (wrong credentials, no network, rate limit) shown in
  /// the reserved line above the submit button, so the page does not jump
  /// when it appears. Null hides it.
  final String? formError;

  @override
  State<EmailPasswordForm> createState() => _EmailPasswordFormState();
}

class _EmailPasswordFormState extends State<EmailPasswordForm> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String? _validateEmail(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter your email';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) {
      return 'Enter a valid email';
    }
    return null;
  }

  String? _validatePassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Enter your password';
    if (widget.confirmPassword && v.length < 8) {
      return 'Use at least 8 characters';
    }
    return null;
  }

  String? _validateConfirm(String? value) {
    if (!widget.confirmPassword) return null;
    if (value != _passwordController.text) return 'Passwords do not match';
    return null;
  }

  void _submit() {
    if (widget.isSubmitting) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    widget.onSubmit(_emailController.text.trim(), _passwordController.text);
  }

  bool get _phoneSignIn => widget.dense && !widget.confirmPassword;

  double get _gap => _phoneSignIn
      ? 14
      : widget.dense
      ? AppAuthLayout.phoneFieldGap
      : AppAuthLayout.fieldGap;

  Widget? _icon(IconData icon) =>
      widget.fieldIcons ? Icon(icon, size: AppIconSize.md) : null;

  Widget _field(String label, Widget field) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The field carries the same label for screen readers.
        ExcludeSemantics(
          child: Text(
            label,
            style: _phoneSignIn
                ? theme.textTheme.labelMedium?.copyWith(
                    height: 20 / 14,
                    color: theme.colorScheme.onSurface,
                  )
                : theme.textTheme.bodySmall?.copyWith(
                    fontWeight: AppTypeTokens.weightLabel,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
          ),
        ),
        SizedBox(height: _phoneSignIn ? 6 : AppAuthLayout.fieldLabelGap),
        Semantics(label: label, child: field),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inputStyle = _phoneSignIn
        ? theme.textTheme.bodyLarge?.copyWith(
            fontSize: AppFontSize.row,
            fontWeight: FontWeight.w400,
            height: 1.25,
          )
        : null;
    final inputPadding = _phoneSignIn
        ? const EdgeInsets.symmetric(horizontal: 13, vertical: 16)
        : null;
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.notice case final notice?) ...[
          notice,
          SizedBox(height: _gap),
        ],
        _field(
          'Email address',
          TextFormField(
            focusNode: widget.emailFocusNode,
            controller: _emailController,
            style: inputStyle,
            enabled: !widget.isSubmitting,
            autocorrect: false,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
              hintText: widget.confirmPassword
                  ? 'Enter your email'
                  : 'you@example.com',
              prefixIcon: _icon(Icons.mail_outline),
              contentPadding: inputPadding,
              // Reserves the error line, so a validation message does not
              // push the fields below it.
              helperText: ' ',
              errorMaxLines: 2,
            ),
            validator: _validateEmail,
            autovalidateMode: AutovalidateMode.onUserInteraction,
          ),
        ),
        SizedBox(height: _gap),
        _field(
          'Password',
          TextFormField(
            controller: _passwordController,
            style: inputStyle,
            enabled: !widget.isSubmitting,
            autocorrect: false,
            enableSuggestions: false,
            obscureText: _obscure,
            textInputAction: widget.confirmPassword
                ? TextInputAction.next
                : TextInputAction.done,
            autofillHints: [
              widget.confirmPassword
                  ? AutofillHints.newPassword
                  : AutofillHints.password,
            ],
            decoration: InputDecoration(
              hintText: widget.confirmPassword
                  ? 'Create a password'
                  : 'Enter your password',
              // Sign-up lists the rules under the field instead.
              helperText: widget.confirmPassword ? null : ' ',
              errorMaxLines: 2,
              prefixIcon: _icon(Icons.lock_outline),
              contentPadding: inputPadding,
              suffixIconConstraints: _phoneSignIn
                  ? const BoxConstraints(minWidth: 52, minHeight: 52)
                  : null,
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Show password' : 'Hide password',
                icon: _phoneSignIn && _obscure
                    ? DzIcon(
                        DzIcons.eye,
                        color: theme.colorScheme.onSurfaceVariant,
                        size: 20,
                      )
                    : Icon(
                        _obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: AppIconSize.md,
                      ),
                onPressed: () => setState(() => _obscure = !_obscure),
              ),
            ),
            validator: _validatePassword,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            onFieldSubmitted: widget.confirmPassword ? null : (_) => _submit(),
          ),
        ),
        if (widget.confirmPassword) ...[
          const SizedBox(height: AppSpacing.sm),
          PasswordChecklist(
            password: _passwordController,
            confirm: _confirmController,
          ),
        ],
        if (!widget.confirmPassword) ...[
          if (_phoneSignIn) const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: context.appColors.accentText,
                padding: _phoneSignIn ? EdgeInsets.zero : null,
                minimumSize: _phoneSignIn ? const Size(0, 48) : null,
                tapTargetSize: _phoneSignIn
                    ? MaterialTapTargetSize.shrinkWrap
                    : null,
                textStyle: _phoneSignIn ? theme.textTheme.labelMedium : null,
              ),
              onPressed: widget.isSubmitting
                  ? null
                  : () => showPasswordResetDialog(
                      context,
                      _emailController.text.trim(),
                    ),
              child: const Text('Forgot password?'),
            ),
          ),
        ],
        if (widget.confirmPassword) ...[
          SizedBox(height: _gap),
          _field(
            'Confirm password',
            TextFormField(
              controller: _confirmController,
              enabled: !widget.isSubmitting,
              obscureText: _obscure,
              autocorrect: false,
              enableSuggestions: false,
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                hintText: 'Confirm your password',
                prefixIcon: _icon(Icons.lock_outline),
                helperText: ' ',
                errorMaxLines: 2,
              ),
              validator: _validateConfirm,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              onFieldSubmitted: (_) => _submit(),
            ),
          ),
        ],
      ],
    );
    final submit = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AuthFormError(message: widget.formError),
        AppPillButton(
          label: widget.submitLabel,
          variant: _phoneSignIn
              ? AppButtonVariant.navy
              : AppButtonVariant.primary,
          busy: widget.isSubmitting && widget.showSubmitSpinner,
          size: _phoneSignIn ? AppButtonSize.authSubmit : AppButtonSize.large,
          onPressed:
              widget.isSubmitting ||
                  (_phoneSignIn &&
                      (_validateEmail(_emailController.text) != null ||
                          _passwordController.text.isEmpty))
              ? null
              : _submit,
        ),
      ],
    );
    final builder =
        widget.builder ??
        (context, fields, submit) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            fields,
            const SizedBox(height: AppSpacing.lg),
            submit,
          ],
        );
    return AutofillGroup(
      child: Form(
        key: _formKey,
        onChanged: _phoneSignIn ? () => setState(() {}) : null,
        // Each field checks itself once the person has typed in it, so an
        // untouched field (the confirmation) never shows an error early.
        child: Builder(builder: (context) => builder(context, fields, submit)),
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
                        child: Icon(
                          Icons.error_outline,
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

/// Sign-up's password rules, ticked live as the person types: the required
/// length (the same 8-character minimum the form validates), a strength
/// hint, and whether the confirmation matches. Every row is always shown, so
/// the list never changes height while typing.
class PasswordChecklist extends StatelessWidget {
  const PasswordChecklist({
    super.key,
    required this.password,
    required this.confirm,
  });

  final TextEditingController password;
  final TextEditingController confirm;

  /// 0 (empty) to 3 (strong). Length is the only requirement; variety only
  /// raises the hint.
  static int strength(String value) {
    if (value.isEmpty) return 0;
    if (value.length < 8) return 1;
    var kinds = 0;
    if (RegExp('[a-z]').hasMatch(value)) kinds++;
    if (RegExp('[A-Z]').hasMatch(value)) kinds++;
    if (RegExp('[0-9]').hasMatch(value)) kinds++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(value)) kinds++;
    return value.length >= 12 || kinds >= 3 ? 3 : 2;
  }

  static const _labels = ['', 'Too short', 'Good', 'Strong'];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([password, confirm]),
    builder: (context, _) {
      final theme = Theme.of(context);
      final colors = context.appColors;
      final value = password.text;
      final level = strength(value);
      final muted = theme.colorScheme.onSurfaceVariant;
      final track = theme.colorScheme.outlineVariant;
      final fill = level <= 1 && value.isNotEmpty
          ? theme.colorScheme.error
          : colors.accentText;
      Widget rule(String label, bool met) => Semantics(
        label: '$label, ${met ? 'done' : 'not yet'}',
        excludeSemantics: true,
        child: Row(
          children: [
            Icon(
              met ? Icons.check_circle : Icons.radio_button_unchecked,
              size: AppIconSize.sm,
              color: met ? colors.accentText : muted,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: met ? theme.colorScheme.onSurface : muted,
                ),
              ),
            ),
          ],
        ),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: value.isEmpty
                ? 'Password strength'
                : 'Password strength: ${_labels[level]}',
            excludeSemantics: true,
            child: Row(
              children: [
                for (var i = 1; i <= 3; i++) ...[
                  if (i > 1) const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: AnimatedContainer(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 160),
                      height: 4,
                      decoration: BoxDecoration(
                        color: i <= level ? fill : track,
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                      ),
                    ),
                  ),
                ],
                const SizedBox(width: AppSpacing.sm),
                SizedBox(
                  width: 64,
                  child: Text(
                    _labels[level],
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelSmall?.copyWith(color: muted),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          rule('At least 8 characters', value.length >= 8),
          const SizedBox(height: AppSpacing.xs),
          rule('Passwords match', value.isNotEmpty && confirm.text == value),
        ],
      );
    },
  );
}
