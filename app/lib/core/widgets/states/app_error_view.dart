import 'package:material_ui/material_ui.dart';

import '../../icons/dz_icon.dart';
import '../../icons/dz_icons.dart';
import '../../../shared/format/rate_limited_message.dart';
import '../../network/app_exception.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../theme/app_theme.dart';
import '../../../shared/format/restriction_message.dart';

// Existing screens import the helper from here.
export '../../../shared/format/rate_limited_message.dart';

/// Friendly, typed rendering of an [AppException] (project rule: "Handle
/// RESOURCE_EXHAUSTED and degraded mode with clear, friendly UI").
///
/// Never shows a raw exception message from an unrecognized source; always
/// branches on the exception type, not on its text.
class AppErrorView extends StatelessWidget {
  const AppErrorView({
    super.key,
    required this.error,
    this.onRetry,
    this.retrying = false,
  });

  final AppException error;
  final VoidCallback? onRetry;

  /// A retry is running: Retry shows its busy state and ignores taps.
  final bool retrying;

  @override
  Widget build(BuildContext context) {
    final (icon, title, canRetry) = switch (error) {
      DegradedModeException() => (
        DzIcons.warning,
        'DZEROTH is in a limited mode right now. Some actions are paused '
            'to keep the service healthy. Please try again shortly.',
        false,
      ),
      QuotaExceededException() => (
        DzIcons.clock,
        "You've hit today's limit for this action. It resets tomorrow.",
        false,
      ),
      final RateLimitedException e => (
        DzIcons.clock,
        rateLimitedMessage(e),
        false,
      ),
      // Provider-not-allowed / unverified-password gates reuse these codes
      //EMAIL_NOT_VERIFIED on exempt RPCs.
      EmailNotVerifiedException() => (
        DzIcons.mail,
        'Please verify your email address to continue.',
        false,
      ),
      NetworkException() => (DzIcons.warning, kNetworkFailureMessage, true),
      UnauthenticatedException() => (
        DzIcons.lock,
        'Your session expired. Please sign in again.',
        false,
      ),
      AccountRestrictedException(:final restriction?, :final until) => (
        DzIcons.ban,
        restrictionMessage(restriction, until),
        false,
      ),
      AccountRestrictedException() => (
        DzIcons.ban,
        'This account is restricted.',
        false,
      ),
      SignInMethodUnconfirmedException() => (
        DzIcons.shield,
        SignInMethodUnconfirmedException.userMessage,
        false,
      ),
      // Byte-identical wording for "missing" and "blocked me":
      // never let the UI hint at which one it actually was.
      NotFoundException() => (
        DzIcons.personRemove,
        "This account doesn't exist.",
        false,
      ),
      TargetBlockedException() => (
        DzIcons.ban,
        'You blocked this account. Unblock them first to do that.',
        false,
      ),
      FeatureDisabledException() => (
        DzIcons.clock,
        "This feature isn't available yet.",
        false,
      ),
      _ => (DzIcons.warning, error.message, true),
    };

    return Semantics(
      liveRegion: true,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: DzIcon(
                  icon,
                  size: 40,
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (canRetry && onRetry != null) ...[
                const SizedBox(height: AppSpacing.md),
                AppPillButton(
                  label: 'Retry',
                  variant: AppButtonVariant.outline,
                  onPressed: onRetry,
                  busy: retrying,
                  busySemanticsLabel: 'Retrying',
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
