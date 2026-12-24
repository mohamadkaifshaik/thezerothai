import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/format/error_message_mapper.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_seats.dart';
import '../../../shared/widgets/primitives/feedback/app_spinner.dart';
import '../../../shared/widgets/primitives/layout/app_notice_page.dart';
import '../../auth/presentation/request_sign_out.dart';
import 'bloc/onboarding_bloc.dart';
import 'bloc/onboarding_event.dart';
import 'bloc/onboarding_state.dart';

/// The copy for a PROFILE_REQUIRED right after this session's CreateProfile.
const kProfileSettingUpMessage =
    'Your profile is still being set up. Try again in a moment.';

const kSessionErrorTitle = 'We couldn’t load your profile';
const kSessionErrorMessage =
    'Your account is safe. This is usually a weak connection, so try again '
    'in a moment.';
const kSessionExpiredMessage =
    'Your session expired. Sign out, then sign in again.';

/// What the page says about [error]. Never the raw server text.
String sessionErrorMessage(AppException error) => switch (error) {
  // Only reached right after this session's CreateProfile: the server has not
  // caught up yet.
  ProfileRequiredException() => kProfileSettingUpMessage,
  _ => commonActionErrorMessage(
    error,
    fallback: kSessionErrorMessage,
    networkMessage: kSessionErrorMessage,
    emailNotVerifiedMessage: 'Please verify your email address to continue.',
    accountRestrictedMessage: 'This account is restricted.',
    unauthenticatedMessage: kSessionExpiredMessage,
  ),
};

/// Full-screen state for a session whose `GetMe` failed with nothing usable to
/// show ([OnboardingStatus.error]): no cached profile, or right after this
/// session's CreateProfile before any `GetMe` answered. Opening Home then
/// would show every flagged feature as "coming soon", so the router parks the
/// user here instead. (With a cached profile the app stays usable and the
/// shell shows a non-blocking Retry banner instead.)
///
/// "Try again" always shows (whatever the error) and dispatches
/// [OnboardingRefreshRequested]; while that `GetMe` runs the words stay and
/// the button shows its progress, and the router leaves this page as soon as
/// onboarding settles. Sign out is the way out when retrying cannot help (an
/// expired session).
class SessionErrorScreen extends StatefulWidget {
  const SessionErrorScreen({super.key});

  @override
  State<SessionErrorScreen> createState() => _SessionErrorScreenState();
}

class _SessionErrorScreenState extends State<SessionErrorScreen> {
  /// The last failure, kept on screen while another try runs.
  AppException? _last;

  @override
  Widget build(BuildContext context) {
    final error = context.select<OnboardingBloc, AppException?>(
      (bloc) =>
          bloc.state.status == OnboardingStatus.error ? bloc.state.error : null,
    );
    if (error != null) _last = error;
    final shown = _last;
    if (shown == null) {
      return const Scaffold(
        body: Center(child: AppSpinner(size: AppIconSize.xl)),
      );
    }
    return AppNoticePage(
      art: const ExcludeSemantics(
        child: AppSeats(total: 3, taken: 1, size: 44),
      ),
      title: kSessionErrorTitle,
      message: sessionErrorMessage(shown),
      actions: [
        AppPillButton(
          key: const Key('session-error-retry'),
          label: 'Try again',
          size: AppButtonSize.large,
          busy: error == null,
          busySemanticsLabel: 'Trying again',
          onPressed: () => context.read<OnboardingBloc>().add(
            const OnboardingRefreshRequested(),
          ),
        ),
        AppPillButton(
          label: 'Sign out',
          variant: AppButtonVariant.text,
          onPressed: () => unawaited(requestSignOut(context)),
        ),
      ],
    );
  }
}
