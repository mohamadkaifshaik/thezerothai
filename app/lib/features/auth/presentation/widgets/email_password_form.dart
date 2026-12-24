import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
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

  /// The error line under each field is reserved, so this is all the space
  /// there is between two of them.
  static const double _gap = 2;

  Widget _icon(DzIconData icon) => Align(
    widthFactor: 1,
    heightFactor: 1,
    child: Padding(
      padding: const EdgeInsetsDirectional.only(start: 14, end: 10),
      child: DzIcon(
        icon,
        size: 20,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _field(String label, Widget field) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // The field carries the same label for screen readers.
      ExcludeSemantics(
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurface),
        ),
      ),
      const SizedBox(height: AppAuthLayout.fieldLabelGap),
      Semantics(label: label, child: field),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fields = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.notice case final notice?) ...[
          notice,
          const SizedBox(height: AppSpacing.md),
        ],
        _field(
          'Email address',
          TextFormField(
            controller: _emailController,
            enabled: !widget.isSubmitting,
            autocorrect: false,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            decoration: InputDecoration(
              hintText: 'you@example.com',
              prefixIcon: _icon(DzIcons.mail),
              // Reserves the error line, so a validation message does not
              // push the fields below it.
              helperText: ' ',
              errorMaxLines: 2,
            ),
            validator: _validateEmail,
            autovalidateMode: AutovalidateMode.onUserInteraction,
          ),
        ),
        const SizedBox(height: _gap),
        _field(
          widget.confirmPassword ? 'Create a password' : 'Password',
          TextFormField(
            controller: _passwordController,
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
              // Sign-up has the meter under the field instead.
              helperText: widget.confirmPassword ? null : ' ',
              errorMaxLines: 2,
              prefixIcon: _icon(DzIcons.lock),
              suffixIcon: IconButton(
                tooltip: _obscure ? 'Show password' : 'Hide password',
                icon: _obscure
                    ? DzIcon(
                        DzIcons.eye,
                        color: theme.colorScheme.onSurfaceVariant,
                        size: 20,
                      )
                    : const Icon(
                        Icons.visibility_off_outlined,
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
          PasswordMeter(password: _passwordController),
        ],
        if (!widget.confirmPassword)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: AppPillButton(
              label: 'Forgot password?',
              variant: AppButtonVariant.text,
              onPressed: widget.isSubmitting
                  ? null
                  : () => showPasswordResetDialog(
                      context,
                      _emailController.text.trim(),
                    ),
            ),
          ),
        if (widget.confirmPassword) ...[
          const SizedBox(height: AppSpacing.md),
          _field(
            'Confirm password',
            ListenableBuilder(
              listenable: Listenable.merge([
                _passwordController,
                _confirmController,
              ]),
              builder: (context, _) {
                final match =
                    _confirmController.text.isNotEmpty &&
                    _confirmController.text == _passwordController.text;
                final accent = context.appColors.accentText;
                return TextFormField(
                  controller: _confirmController,
                  enabled: !widget.isSubmitting,
                  obscureText: _obscure,
                  autocorrect: false,
                  enableSuggestions: false,
                  autofillHints: const [AutofillHints.newPassword],
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    prefixIcon: _icon(DzIcons.lock),
                    helperText: match ? 'Passwords match' : ' ',
                    helperStyle: match
                        ? theme.textTheme.bodySmall?.copyWith(color: accent)
                        : null,
                    suffixIcon: match
                        ? ExcludeSemantics(
                            child: Icon(
                              Icons.check,
                              size: AppIconSize.md,
                              color: accent,
                            ),
                          )
                        : null,
                    errorMaxLines: 2,
                  ),
                  validator: _validateConfirm,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  onFieldSubmitted: (_) => _submit(),
                );
              },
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
          busy: widget.isSubmitting && widget.showSubmitSpinner,
          size: AppButtonSize.large,
          onPressed: widget.isSubmitting ? null : _submit,
        ),
      ],
    );
    return AutofillGroup(
      child: Form(
        key: _formKey,
        // Each field checks itself once the person has typed in it, so an
        // untouched field (the confirmation) never shows an error early.
        child: Builder(
          builder: (context) => widget.builder(context, fields, submit),
        ),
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

/// How strong the new password is, as it is typed: three bars and a word.
/// Until it is long enough the word is the one rule there is (the same
/// 8-character minimum the form validates), so the line never changes height.
class PasswordMeter extends StatelessWidget {
  const PasswordMeter({super.key, required this.password});

  final TextEditingController password;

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

  static const _short = 'At least 8 characters';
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
        child: Row(
          spacing: AppSpacing.sm,
          children: [
            for (var i = 1; i <= 3; i++)
              Expanded(
                child: AnimatedContainer(
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 160),
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= level ? fill : theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                ),
              ),
            Flexible(
              flex: 3,
              child: Text(
                _labels[level],
                style: theme.textTheme.bodySmall?.copyWith(
                  color: level >= 2
                      ? context.appColors.accentText
                      : theme.colorScheme.onSurfaceVariant,
                  fontWeight: AppTypeTokens.weightLabel,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
