import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../shared/widgets/primitives/layout/app_board_page.dart';
import '../domain/auth_failure.dart';
import 'bloc/auth_bloc.dart';
import 'bloc/auth_event.dart';
import 'bloc/auth_state.dart';
import 'widgets/email_password_form.dart';
import 'widgets/entry_help.dart';
import 'widgets/entry_page.dart';
import 'widgets/session_ended_notice.dart';
import 'widgets/social_sign_in_buttons.dart';

/// The signed-out front door, and the first screen of the website carried into
/// the app: its headline on the teal band, its board of sample plans, then the
/// ways in. From [AppBreakpoints.expanded] up the ways in are on a card beside
/// the board.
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
    builder: (context, state) => EntryPage.isSplit(context)
        ? _split(context, state)
        : _single(context, state),
  );

  /// Google, then Apple where it is offered and email.
  Widget _ways(AuthState state) => WelcomeSignInButtons(
    isSubmitting: state.isSubmitting,
    googleBusy:
        state.isSubmitting && state.submittingAction == AuthSubmitAction.google,
    appleBusy:
        state.isSubmitting && state.submittingAction == AuthSubmitAction.apple,
    onGoogleTap: () => _provider(const AuthGoogleSignInRequested()),
    onAppleTap: () => _provider(const AuthAppleSignInRequested()),
    onEmailTap: () => context.go(AppRouter.signUpPath),
  );

  VoidCallback? _signIn(AuthState state) =>
      state.isSubmitting ? null : () => context.go(AppRouter.signInPath);

  /// What a session that ended, or a refused request, has to say.
  List<Widget> _notices(AuthState state) => [
    if (state.showsSessionEndNotice) ...[
      const SizedBox(height: AppSpacing.sm),
      SessionEndedNotice.of(state),
    ],
    AuthFormError(message: _error),
  ];

  Widget _split(BuildContext context, AuthState state) {
    final theme = Theme.of(context);
    return EntryPage(
      title: 'Welcome to DZEROTH',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'No ads. Private messages are end-to-end encrypted.',
            style: AppTextStyles.dzLead(theme),
          ),
          ..._notices(state),
          _ways(state),
        ],
      ),
      below: const EntryLegalLine(),
      bottom: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        children: [
          Text('Already have an account?', style: AppTextStyles.dzBody(theme)),
          AppTextAction(
            label: 'Sign in',
            tall: true,
            onPressed: _signIn(state),
          ),
        ],
      ),
    );
  }

  Widget _single(BuildContext context, AuthState state) {
    final width = MediaQuery.sizeOf(context).width;
    final phone = width < AppBreakpoints.mobile;
    final ways = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._notices(state),
        _ways(state),
        const SizedBox(height: 14),
        const EntryLegalLine(),
      ],
    );
    return AppBoardPage(
      top: Row(
        children: [
          const Expanded(child: EntryBrand()),
          AppPillButton(
            label: 'Sign in',
            variant: AppButtonVariant.outline,
            onPressed: _signIn(state),
          ),
        ],
      ),
      title: kEntryHeadline,
      titleSize: switch (width) {
        < 360 => 38,
        < AppBreakpoints.mobile => 46,
        _ => 60,
      },
      cardPadding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
      card: const EntryBoard(bare: true),
      // Within a thumb's reach on a phone.
      below: phone ? null : ways,
      bottom: phone ? ways : null,
    );
  }
}
