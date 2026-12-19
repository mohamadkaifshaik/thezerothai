import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../account/presentation/widgets/delete_account_link.dart';
import '../../domain/auth_failure.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/verification_delivery_cubit.dart';
import '../request_sign_out.dart';
import 'auth_page_layout.dart';

/// Shown instead of the app once the user has signed up with email/password
/// but not yet verified their address (posting/following/uploading all require a verified email).
/// Not a separate route — it's rendered by
/// whichever screen is on top of the [AuthBloc] when `status ==
/// AuthStatus.needsEmailVerification`, so it works from sign-up without
/// adding a new URL. `CreateProfileScreen` reuses it the same way for
/// `OnboardingStatus.emailVerificationRequired` (passing [banner] and
/// [onBack]), when `CreateProfile` finds the caller's ID token stale.
///
/// Drawn in the sign-up pages' [AuthFrame], so it looks like the step it is.
class VerifyEmailView extends StatelessWidget {
  const VerifyEmailView({super.key, this.banner, this.onBack});

  /// Optional context-specific note shown above the standard instructions,
  /// e.g. why the caller landed here from somewhere other than sign-up.
  final String? banner;

  /// When set, a "Go back" action (instead of relying on the navigator,
  /// since this view is swapped in in place, not pushed) returns to whatever
  /// screen showed this view; sign-out stays available alongside it.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<VerificationDeliveryCubit, VerificationDelivery>(
      bloc: context.watch<AuthBloc>().verificationDelivery,
      builder: _build,
    );
  }

  Widget _build(BuildContext context, VerificationDelivery delivery) {
    final state = context.read<AuthBloc>().state;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final busy =
        state.isSubmitting ||
        state.isSigningOut ||
        delivery == VerificationDelivery.sending;
    final feedback = switch (delivery) {
      VerificationDelivery.idle => '',
      VerificationDelivery.sending => 'Requesting a verification email…',
      VerificationDelivery.accepted =>
        'Verification email requested. Check your inbox and spam folder.',
      VerificationDelivery.failed => 'We couldn’t request a verification email. Choose “Resend email” to try again.',
      VerificationDelivery.throttled =>
        const AuthFailure.tooManyRequests().message,
    };
    void signOut() => unawaited(requestSignOut(context));
    final failure = state.failure?.message ?? '';
    // The same frame as the other sign-up pages (Create profile, Account
    // deleted): it used to be a bare AppBar page with a full-width button.
    return AuthFrame(
      eyebrow: 'One more step',
      headline: 'Check your ',
      accent: 'inbox',
      heroEyebrow: 'Good things start with a plan',
      heroHeadline: 'Your plans\ndeserve ',
      heroAccent: 'company',
      phoneAction: IconButton(
        tooltip: 'Sign out',
        icon: const Icon(Icons.logout),
        onPressed: signOut,
      ),
      wideFooter: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Center(
          child: TextButton(onPressed: signOut, child: const Text('Sign out')),
        ),
      ),
      actions: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppPillButton(
            label: "I've verified",
            size: AppButtonSize.large,
            busy: state.isSubmitting,
            onPressed: busy
                ? null
                : () => context.read<AuthBloc>().add(
                    const AuthEmailVerificationCheckRequested(),
                  ),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            onPressed: busy
                ? null
                : () => context.read<AuthBloc>().add(
                    const AuthEmailVerificationResendRequested(),
                  ),
            child: const Text('Resend email'),
          ),
          if (onBack != null)
            TextButton.icon(
              onPressed: onBack,
              icon: const BackButtonIcon(),
              label: const Text('Go back'),
            ),
          const DeleteAccountLink(),
        ],
      ),
      children: [
        if (banner != null && banner!.isNotEmpty)
          Text(banner!, style: theme.textTheme.titleSmall),
        Text(
          'Open the verification link for '
          '${state.user?.email ?? 'your email'}. Then come back and '
          "choose \"I've verified\".",
          style: theme.textTheme.bodyLarge?.copyWith(color: muted),
        ),
        if (failure.isNotEmpty || feedback.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: Text(
              failure.isNotEmpty ? failure : feedback,
              style:
                  failure.isNotEmpty ||
                      delivery == VerificationDelivery.failed ||
                      delivery == VerificationDelivery.throttled
                  ? TextStyle(color: theme.colorScheme.error)
                  : null,
            ),
          ),
      ],
    );
  }
}
