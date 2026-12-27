import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/inputs/app_segmented_choice.dart';
import '../domain/auth_failure.dart';
import 'bloc/auth_bloc.dart';
import 'bloc/auth_event.dart';
import 'bloc/auth_state.dart';
import 'widgets/email_password_form.dart';
import 'widgets/entry_help.dart';
import 'widgets/entry_page.dart';
import 'widgets/link_pending_notice.dart';
import 'widgets/session_ended_notice.dart';
import 'widgets/social_sign_in_buttons.dart';

/// Sign in and Create account: one form with a switch at the top, on the real
/// auth BLoC.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.signUp});
  final bool signUp;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  // "An account with this email already exists": shown inline, with a way
  // to sign in, instead of a snackbar that is gone before it is read. Cleared
  // by the next submit.
  bool _accountExists = false;

  // The last request error, shown inline above the submit button (no
  // snackbar that disappears before it is read, no layout jump). Cleared by
  // the next submit or provider tap.
  String? _formError;

  void _clearErrors() {
    if (_accountExists || _formError != null) {
      setState(() {
        _accountExists = false;
        _formError = null;
      });
    }
  }

  bool get signUp => widget.signUp;

  void _switchMode(bool signUp) {
    if (signUp == widget.signUp) return;
    context.go(signUp ? AppRouter.signUpPath : AppRouter.signInPath);
  }

  void _provider(AuthEvent event) {
    _clearErrors();
    context.read<AuthBloc>().add(event);
  }

  // The two routes share this state, so what was typed is still there after a
  // switch; what the last request said is not.
  @override
  void didUpdateWidget(AuthScreen old) {
    super.didUpdateWidget(old);
    if (old.signUp != widget.signUp) {
      _accountExists = false;
      _formError = null;
    }
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<AuthBloc, AuthState>(
    listenWhen: (previous, current) => current.failure != null,
    listener: (context, state) {
      final failure = state.failure;
      if (failure == null || failure.message.isEmpty) return;
      // The pending-link note explains this one (state.linkPending).
      if (failure is AuthAccountExistsWithDifferentMethod) {
        context.read<AuthBloc>().add(const AuthFailureDismissed());
        return;
      }
      if (signUp && failure is AuthEmailAlreadyInUse) {
        setState(() => _accountExists = true);
        context.read<AuthBloc>().add(const AuthFailureDismissed());
        return;
      }
      setState(() => _formError = failure.message);
      context.read<AuthBloc>().add(const AuthFailureDismissed());
    },
    builder: (context, state) {
      final bloc = context.read<AuthBloc>();
      final busy = state.isSubmitting;
      return EmailPasswordForm(
        submitLabel: signUp ? 'Create account' : 'Sign in',
        isSubmitting: busy,
        showSubmitSpinner:
            state.submittingAction == null ||
            state.submittingAction == AuthSubmitAction.email,
        confirmPassword: signUp,
        builder: (context, fields, submit) =>
            _page(context, state, fields: fields, submit: submit),
        formError: _formError,
        notice: state.linkPending
            ? LinkPendingNotice(
                onSignIn: signUp && !busy ? () => _switchMode(false) : null,
                onDismiss: busy
                    ? null
                    : () => bloc.add(const AuthPendingLinkDismissed()),
              )
            : signUp && _accountExists
            ? _AccountExistsNotice(
                onSignIn: busy ? null : () => _switchMode(false),
              )
            : !signUp && state.showsSessionEndNotice
            ? SessionEndedNotice.of(state)
            : null,
        onSubmit: (email, password) {
          _clearErrors();
          bloc.add(
            signUp
                ? AuthEmailSignUpRequested(email: email, password: password)
                : AuthEmailSignInRequested(email: email, password: password),
          );
        },
      );
    },
  );

  Widget _page(
    BuildContext context,
    AuthState state, {
    required Widget fields,
    required Widget submit,
  }) {
    final theme = Theme.of(context);
    final busy = state.isSubmitting;
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final providers = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AuthOrDivider(),
        SocialSignInButtons(
          isSubmitting: busy,
          googleBusy: busy && state.submittingAction == AuthSubmitAction.google,
          appleBusy: busy && state.submittingAction == AuthSubmitAction.apple,
          onGoogleTap: () => _provider(const AuthGoogleSignInRequested()),
          onAppleTap: () => _provider(const AuthAppleSignInRequested()),
        ),
      ],
    );
    return EntryPage(
      showBack: true,
      onBack: busy ? null : () => context.go(AppRouter.welcomePath),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              signUp ? 'Create an account' : 'Good to see you again',
              style: AppTextStyles.dzEntryTitle(context)
                  .copyWith(fontSize: 30, height: 35 / 30, letterSpacing: -.9),
            ),
          ),
          if (phone) ...[
            const SizedBox(height: 6),
            Text(
              signUp
                  ? 'Meet people nearby through real plans.'
                  : 'Sign in with the email you used to join.',
              style: AppTextStyles.dzLead(theme),
            ),
          ],
          SizedBox(height: phone ? 22 : 20),
          AppSegmentedChoice<bool>(
            large: true,
            label: 'Sign in or create an account',
            choices: const [(false, 'Sign in'), (true, 'Create account')],
            selected: signUp,
            onChanged: busy ? null : (value) => _switchMode(value),
          ),
          SizedBox(height: phone ? 22 : 20),
          fields,
          // On a phone the button is pinned under the page, so the other ways
          // in come before it.
          if (phone) providers,
        ],
      ),
      actions: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (signUp && phone) ...[
            const SizedBox(height: AppSpacing.smd),
            const EntryLegalLine.signUp(),
          ],
          submit,
        ],
      ),
      after: phone
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                providers,
                if (signUp) ...[
                  const SizedBox(height: 20),
                  const EntryLegalLine.signUp(),
                ],
              ],
            ),
    );
  }
}

/// The sign-up note for an address that already has an account.
class _AccountExistsNotice extends StatelessWidget {
  const _AccountExistsNotice({required this.onSignIn});

  final VoidCallback? onSignIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'An account with this email already exists.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
          AppPillButton(
            label: 'Sign in instead',
            variant: AppButtonVariant.text,
            onPressed: onSignIn,
          ),
        ],
      ),
    );
  }
}
