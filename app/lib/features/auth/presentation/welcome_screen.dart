import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../domain/auth_failure.dart';
import 'bloc/auth_bloc.dart';
import 'bloc/auth_event.dart';
import 'bloc/auth_state.dart';
import 'widgets/email_password_form.dart';
import 'widgets/entry_help.dart';
import 'widgets/entry_page.dart';
import 'widgets/session_ended_notice.dart';
import 'widgets/social_sign_in_buttons.dart';

/// The signed-out front door: a plan that says what the app is for, one
/// headline and one way in at a time. From [AppBreakpoints.expanded] up the
/// plan and the headline are on the dark panel beside the ways in; below that
/// the whole page is that panel, with the ways in at its foot.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  // A provider sign-in error, inline above the ways in.
  String? _error;

  void _provider(AuthEvent event) {
    if (_error != null) setState(() => _error = null);
    context.read<AuthBloc>().add(event);
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<AuthBloc, AuthState>(
    listenWhen: (previous, current) => current.failure != null,
    listener: (context, state) {
      final failure = state.failure;
      if (failure == null || failure.message.isEmpty) return;
      setState(() => _error = failure.message);
      context.read<AuthBloc>().add(const AuthFailureDismissed());
    },
    builder: (context, state) =>
        EntryPage.isSplit(context) ? _split(context, state) : _single(state),
  );

  /// Google, Apple where it is offered, then email.
  Widget _ways(AuthState state, {required bool onDark}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      SocialSignInButtons(
        stacked: true,
        onDark: onDark,
        isSubmitting: state.isSubmitting,
        googleBusy:
            state.isSubmitting &&
            state.submittingAction == AuthSubmitAction.google,
        appleBusy:
            state.isSubmitting &&
            state.submittingAction == AuthSubmitAction.apple,
        onGoogleTap: () => _provider(const AuthGoogleSignInRequested()),
        onAppleTap: () => _provider(const AuthAppleSignInRequested()),
      ),
      AppPillButton(
        label: 'Continue with email',
        icon: DzIcons.mail,
        variant: onDark ? AppButtonVariant.outline : AppButtonVariant.primary,
        size: AppButtonSize.large,
        onDark: onDark,
        onPressed: state.isSubmitting
            ? null
            : () => context.go(AppRouter.signUpPath),
      ),
    ],
  );

  VoidCallback? _signIn(AuthState state) =>
      state.isSubmitting ? null : () => context.go(AppRouter.signInPath);

  Widget _split(BuildContext context, AuthState state) {
    final theme = Theme.of(context);
    return EntryPage(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Welcome to DZEROTH',
              style: AppTextStyles.dzEntryTitle(context),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'No ads. Private messages are end-to-end encrypted.',
            style: AppTextStyles.dzLead(theme),
          ),
          if (state.showsSessionEndNotice) ...[
            const SizedBox(height: AppSpacing.md),
            SessionEndedNotice.of(state),
          ],
          AuthFormError(message: _error),
        ],
      ),
      actions: _ways(state, onDark: false),
      after: Column(
        children: [
          const SizedBox(height: AppSpacing.lg),
          const EntryLegalLine(),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            alignment: WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Already have an account?',
                style: AppTextStyles.dzBody(theme),
              ),
              AppPillButton(
                label: 'Sign in',
                variant: AppButtonVariant.text,
                onPressed: _signIn(state),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _single(AuthState state) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light,
    child: Theme(
      data: appDarkTheme,
      child: Scaffold(
        backgroundColor: AppPalette.navy,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: EntryFill(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                children: [
                  Row(
                    children: [
                      const Expanded(child: EntryBrand(onDark: true)),
                      AppPillButton(
                        label: 'Sign in',
                        variant: AppButtonVariant.text,
                        onDark: true,
                        onPressed: _signIn(state),
                      ),
                    ],
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                    child: EntryPlanCard(coverHeight: 150),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const EntryPitch(size: 42),
                      if (state.showsSessionEndNotice) ...[
                        const SizedBox(height: AppSpacing.md),
                        SessionEndedNotice.of(state),
                      ],
                      AuthFormError(message: _error),
                      _ways(state, onDark: true),
                      const SizedBox(height: AppSpacing.md),
                      const EntryLegalLine(),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
