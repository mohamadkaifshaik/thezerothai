import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../account/presentation/widgets/delete_account_link.dart';
import '../../domain/auth_failure.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';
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
///
/// "Resend email" confirms a resend that went through and then waits
/// [kVerificationResendCooldown] before it can be pressed again (audit
/// P3-11). That state lives here, not in [AuthState], because it only
/// matters to this one view.
class VerifyEmailView extends StatefulWidget {
  const VerifyEmailView({super.key, this.banner, this.onBack});

  /// Optional context-specific note shown above the standard instructions,
  /// e.g. why the caller landed here from somewhere other than sign-up.
  final String? banner;

  /// When set, a "Go back" action (instead of relying on the navigator,
  /// since this view is swapped in in place, not pushed) returns to whatever
  /// screen showed this view; sign-out stays available alongside it.
  final VoidCallback? onBack;

  @override
  State<VerifyEmailView> createState() => _VerifyEmailViewState();
}

/// How long "Resend email" stays disabled after a resend went through.
const kVerificationResendCooldown = Duration(seconds: 60);

/// Shown once a resend went through.
const kVerificationResentMessage =
    'Email sent. It can take a few minutes, so check your spam folder too.';

class _VerifyEmailViewState extends State<VerifyEmailView> {
  /// True from the tap on "Resend email" until the bloc finishes that request.
  bool _resendPending = false;

  /// True once a resend went through, until the next one starts.
  bool _resent = false;

  /// Seconds left before "Resend email" can be pressed again.
  int _cooldownLeft = 0;
  Timer? _cooldown;

  @override
  void dispose() {
    _cooldown?.cancel();
    super.dispose();
  }

  void _resend() {
    setState(() {
      _resendPending = true;
      _resent = false;
    });
    context.read<AuthBloc>().add(const AuthEmailVerificationResendRequested());
  }

  void _onRequestFinished(BuildContext context, AuthState state) {
    if (!_resendPending) return;
    setState(() {
      _resendPending = false;
      if (state.failure == null) {
        _resent = true;
        _startCooldown();
      }
    });
  }

  void _startCooldown() {
    _cooldown?.cancel();
    _cooldownLeft = kVerificationResendCooldown.inSeconds;
    _cooldown = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _cooldownLeft -= 1;
        if (_cooldownLeft <= 0) {
          _cooldownLeft = 0;
          timer.cancel();
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<VerificationDeliveryCubit, VerificationDelivery>(
      bloc: context.watch<AuthBloc>().verificationDelivery,
      builder: _build,
    );
  }

  Widget _build(BuildContext context, VerificationDelivery delivery) {
    final banner = widget.banner;
    final onBack = widget.onBack;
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
    final coolingDown = _cooldownLeft > 0;
    final resendLabel = coolingDown
        ? 'Resend email in ${_cooldownLeft}s'
        : 'Resend email';
    return BlocListener<AuthBloc, AuthState>(
      listenWhen: (previous, current) =>
          previous.isSubmitting && !current.isSubmitting,
      listener: _onRequestFinished,
      child: AuthFrame(
        eyebrow: 'One more step',
        headline: 'Check your ',
        accent: 'inbox',
        heroEyebrow: 'Good things start with a plan',
        heroHeadline: 'Your plans\ndeserve ',
        heroAccent: 'company',
        phoneAction: AppIconButton(
          icon: Icons.logout,
          tooltip: 'Sign out',
          onPressed: signOut,
        ),
        wideFooter: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: Center(
            child: AppPillButton(
              label: 'Sign out',
              variant: AppButtonVariant.text,
              onPressed: signOut,
            ),
          ),
        ),
        actions: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppPillButton(
              label: "I've verified",
              size: AppButtonSize.large,
              busy: busy,
              onPressed: busy
                  ? null
                  : () => context.read<AuthBloc>().add(
                      const AuthEmailVerificationCheckRequested(),
                    ),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppPillButton(
              label: resendLabel,
              variant: AppButtonVariant.text,
              onPressed: busy || coolingDown ? null : _resend,
            ),
            if (onBack != null)
              AppPillButton(
                label: 'Go back',
                variant: AppButtonVariant.text,
                icon: Icons.arrow_back,
                onPressed: onBack,
              ),
            const DeleteAccountLink(),
          ],
        ),
        children: [
          if (banner != null && banner.isNotEmpty)
            Text(banner, style: theme.textTheme.titleSmall),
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
            )
          else if (_resent)
            Semantics(
              liveRegion: true,
              child: Text(
                kVerificationResentMessage,
                style: theme.textTheme.bodyMedium,
              ),
            ),
        ],
      ),
    );
  }
}
