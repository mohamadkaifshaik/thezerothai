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
            fontSize: 16,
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
            ),
            validator: _validateEmail,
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
              helperText: widget.confirmPassword
                  ? 'At least 8 characters'
                  : null,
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
            onFieldSubmitted: widget.confirmPassword ? null : (_) => _submit(),
          ),
        ),
        if (!widget.confirmPassword) ...[
          if (_phoneSignIn) const SizedBox(height: 8),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              style: TextButton.styleFrom(
                foregroundColor: context.appColors.accentText,
                padding: _phoneSignIn ? EdgeInsets.zero : null,
                minimumSize: _phoneSignIn ? const Size(0, 44) : null,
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
              ),
              validator: _validateConfirm,
              onFieldSubmitted: (_) => _submit(),
            ),
          ),
        ],
      ],
    );
    final submit = SizedBox(
      width: double.infinity,
      child: AppPillButton(
        label: widget.submitLabel,
        variant: _phoneSignIn
            ? AppButtonVariant.navy
            : AppButtonVariant.primary,
        busy: widget.isSubmitting && widget.showSubmitSpinner,
        size: _phoneSignIn ? AppButtonSize.authSubmit : AppButtonSize.large,
        onPressed: widget.isSubmitting ||
                (_phoneSignIn &&
                    (_validateEmail(_emailController.text) != null ||
                        _passwordController.text.isEmpty))
            ? null
            : _submit,
      ),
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
        autovalidateMode: AutovalidateMode.onUserInteraction,
        child: Builder(builder: (context) => builder(context, fields, submit)),
      ),
    );
  }
}
