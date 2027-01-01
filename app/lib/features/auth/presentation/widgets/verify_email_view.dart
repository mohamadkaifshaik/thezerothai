import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../account/presentation/widgets/delete_account_link.dart';
import '../../domain/auth_failure.dart';
import '../bloc/auth_bloc.dart';
import '../bloc/auth_event.dart';
import '../bloc/auth_state.dart';
import '../bloc/verification_delivery_cubit.dart';
import '../request_sign_out.dart';
import 'entry_gate.dart';

/// Shown instead of the app once the user has signed up with email/password
/// but not yet verified their address (posting/following/uploading all require a verified email).
/// Not a separate route — it's rendered by
/// whichever screen is on top of the [AuthBloc] when `status ==
/// AuthStatus.needsEmailVerification`, so it works from sign-up without
/// adding a new URL. `CreateProfileScreen` reuses it the same way for
/// `OnboardingStatus.emailVerificationRequired` (passing [banner] and
/// [onBack]), when `CreateProfile` finds the caller's ID token stale.
///
/// The page moves on by itself: the link is often opened on another device, so
/// it looks every [kVerificationPollEvery] for up to [kVerificationPollFor],
/// and again whenever the app is opened.
///
/// A wrong address has a way out: "Use a different email" signs out, on to
/// Create account with the address still there to correct.
///
/// "Send it again" confirms a resend that went through and then waits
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

/// How often, and for how long, the page looks whether the link was opened.
const kVerificationPollEvery = Duration(seconds: 5);
const kVerificationPollFor = Duration(minutes: 10);

/// How long "Send it again" stays disabled after a resend went through.
const kVerificationResendCooldown = Duration(seconds: 60);

class _VerifyEmailViewState extends State<VerifyEmailView> {
  /// Seconds left before "Send it again" can be pressed again.
  int _cooldownLeft = 0;
  Timer? _cooldown;

  Timer? _poll;
  late final AppLifecycleListener _lifecycle;

  /// With [VerifyEmailView.onBack] the address is verified or not by the
  /// server's word, and the page it covers decides what is next.
  bool get _movesOn => widget.onBack == null;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => _poll?.cancel(),
      onShow: () {
        _look();
        _startPolling();
      },
    );
    _startPolling();
  }

  void _startPolling() {
    _poll?.cancel();
    if (!_movesOn) return;
    _poll = Timer.periodic(kVerificationPollEvery, (timer) {
      if (kVerificationPollEvery * timer.tick >= kVerificationPollFor) {
        timer.cancel();
      }
      _look();
    });
  }

  void _look() {
    if (!mounted || !_movesOn) return;
    final auth = context.read<AuthBloc>();
    if (auth.state.status == AuthStatus.needsEmailVerification) {
      auth.add(const AuthEmailVerificationCheckRequested(silent: true));
    }
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _poll?.cancel();
    _cooldown?.cancel();
    super.dispose();
  }

  void _onDelivery(BuildContext context, VerificationDelivery delivery) {
    if (delivery == VerificationDelivery.accepted) {
      setState(_startCooldown);
      _startPolling();
    }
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
    return BlocConsumer<VerificationDeliveryCubit, VerificationDelivery>(
      bloc: context.watch<AuthBloc>().verificationDelivery,
      listener: _onDelivery,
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
      VerificationDelivery.unverified =>
        "Your email isn't verified yet. Open the link we sent, then try "
            'again.',
      VerificationDelivery.sending => 'Requesting a verification email…',
      VerificationDelivery.accepted =>
        'Verification email requested. Check your inbox and spam folder.',
      VerificationDelivery.failed => 'We couldn’t request a verification email. Choose “Send it again” to try again.',
      VerificationDelivery.throttled =>
        const AuthFailure.tooManyRequests().message,
    };
    final failure = state.failure?.message ?? '';
    final coolingDown = _cooldownLeft > 0;
    final resendLabel = coolingDown
        ? 'Send it again in ${_cooldownLeft}s'
        : 'Send it again';
    final small = theme.textTheme.bodyMedium?.copyWith(color: muted);
    return EntryGate(
      title: "One link and you're in",
      message: 'Open the link we sent to',
      actions: [
        AppPillButton(
          label: 'I opened the link',
          size: AppButtonSize.large,
          busy: busy,
          onPressed: busy
              ? null
              : () => context.read<AuthBloc>().add(
                  const AuthEmailVerificationCheckRequested(),
                ),
        ),
        AppPillButton(
          label: resendLabel,
          variant: AppButtonVariant.outline,
          size: AppButtonSize.large,
          onPressed: busy || coolingDown
              ? null
              : () => context.read<AuthBloc>().add(
                  const AuthEmailVerificationResendRequested(),
                ),
        ),
        if (onBack != null)
          AppPillButton(
            label: 'Go back',
            variant: AppButtonVariant.text,
            icon: DzIcons.back,
            onPressed: onBack,
          ),
      ],
      bottom: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'It can take a few minutes, so check your spam folder too.',
            style: small,
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            children: [
              AppTextAction(
                label: 'Use a different email',
                tall: true,
                onPressed: () =>
                    unawaited(requestSignOut(context, replacesEmail: true)),
              ),
              const DeleteAccountLink(),
            ],
          ),
        ],
      ),
      children: [
        // On its own line, so that a typo is easy to see.
        Text(
          state.user?.email ?? 'your email',
          style: AppTextStyles.dzHeading(theme)
              .copyWith(height: 26 / 18, fontWeight: AppTypeTokens.weightUi),
        ),
        if (_movesOn)
          Text(
            'Any device is fine. This page moves on by itself.',
            style: small,
          ),
        if (banner != null && banner.isNotEmpty)
          Text(banner, style: theme.textTheme.titleSmall),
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
