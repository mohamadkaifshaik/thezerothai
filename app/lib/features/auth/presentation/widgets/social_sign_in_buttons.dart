import 'sign_in_provider_mark.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/app_config.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';

/// Whether Apple is offered: on macOS, configured web builds, and iOS builds
/// with [onIos].
///
/// Web needs an Apple Services ID (`APPLE_SERVICE_ID`), otherwise the button
/// can only fail. Checked before the platform because on web
/// `defaultTargetPlatform` reports the browser's OS (macOS/iOS on Apple devices).
bool _appleAvailable({bool onIos = AppConfig.appleSignInIosEnabled}) {
  if (kIsWeb) return AppConfig.appleSignInOnWebConfigured;
  return (defaultTargetPlatform == TargetPlatform.iOS && onIos) ||
      defaultTargetPlatform == TargetPlatform.macOS;
}

/// Google and Apple side by side under the email form. Where Apple is not
/// available, only Google is offered.
class SocialSignInButtons extends StatelessWidget {
  const SocialSignInButtons({
    super.key,
    required this.isSubmitting,
    required this.onGoogleTap,
    required this.onAppleTap,
    this.googleBusy = false,
    this.appleBusy = false,
    this.appleOnIosEnabled = AppConfig.appleSignInIosEnabled,
  });

  final bool isSubmitting;
  final VoidCallback onGoogleTap;
  final VoidCallback onAppleTap;
  final bool googleBusy;
  final bool appleBusy;

  /// Defaults to [AppConfig.appleSignInIosEnabled]; overridable in tests.
  final bool appleOnIosEnabled;

  @override
  Widget build(BuildContext context) => Row(
    spacing: AppAuthLayout.socialGap,
    children: [
      Expanded(
        child: _SocialPill(
          label: 'Google',
          semanticsLabel: 'Continue with Google',
          onPressed: isSubmitting ? null : onGoogleTap,
          busy: googleBusy,
          mark: const SignInProviderMark('google.com'),
        ),
      ),
      if (_appleAvailable(onIos: appleOnIosEnabled))
        Expanded(
          child: _SocialPill(
            label: 'Apple',
            semanticsLabel: 'Continue with Apple',
            onPressed: isSubmitting ? null : onAppleTap,
            busy: appleBusy,
            mark: const SignInProviderMark('apple.com'),
          ),
        ),
    ],
  );
}

/// Welcome's ways in: Google filled, then Apple beside email, or email alone.
class WelcomeSignInButtons extends StatelessWidget {
  const WelcomeSignInButtons({
    super.key,
    required this.isSubmitting,
    required this.onGoogleTap,
    required this.onAppleTap,
    required this.onEmailTap,
    this.googleBusy = false,
    this.appleBusy = false,
  });

  final bool isSubmitting;
  final VoidCallback onGoogleTap;
  final VoidCallback onAppleTap;
  final VoidCallback onEmailTap;
  final bool googleBusy;
  final bool appleBusy;

  @override
  Widget build(BuildContext context) {
    final apple = _appleAvailable();
    final ink = Theme.of(context).colorScheme.onSurface;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        _SocialPill(
          label: 'Continue with Google',
          semanticsLabel: 'Continue with Google',
          onPressed: isSubmitting ? null : onGoogleTap,
          busy: googleBusy,
          mark: const SignInProviderMark('google.com'),
          filled: true,
        ),
        Row(
          spacing: AppAuthLayout.socialGap,
          children: [
            if (apple)
              Expanded(
                child: _SocialPill(
                  label: 'Apple',
                  semanticsLabel: 'Continue with Apple',
                  onPressed: isSubmitting ? null : onAppleTap,
                  busy: appleBusy,
                  mark: const SignInProviderMark('apple.com'),
                ),
              ),
            Expanded(
              child: _SocialPill(
                label: apple ? 'Email' : 'Continue with email',
                semanticsLabel: 'Continue with email',
                onPressed: isSubmitting ? null : onEmailTap,
                mark: DzIcon(DzIcons.mail, size: 20, color: ink),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// An outline pill with the provider's mark, or the [filled] one.
class _SocialPill extends StatelessWidget {
  const _SocialPill({
    required this.label,
    required this.semanticsLabel,
    required this.onPressed,
    required this.mark,
    this.busy = false,
    this.filled = false,
  });

  final String label;
  final String semanticsLabel;
  final VoidCallback? onPressed;
  final Widget mark;
  final bool busy;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = filled ? colors.onSecondary : colors.onSurface;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      liveRegion: busy,
      label: semanticsLabel,
      onTap: onPressed,
      excludeSemantics: true,
      child: OutlinedButton(
        onPressed: onPressed,
        // The ring of the theme makes it clip its own border otherwise.
        clipBehavior: Clip.none,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(AppAuthLayout.socialHeight),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          foregroundColor: ink,
          backgroundColor: filled ? colors.secondary : null,
          disabledForegroundColor: filled ? ink : null,
          disabledBackgroundColor: filled
              ? colors.secondary.withValues(alpha: .7)
              : null,
          side: filled
              ? BorderSide.none
              : BorderSide(color: colors.outline, width: 1.5),
          shape: const StadiumBorder(),
          textStyle: theme.textTheme.labelLarge,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: AppSpacing.smd,
          children: [
            SizedBox.square(
              dimension: AppAuthLayout.socialMarkSize + 2,
              child: busy ? AppSpinner(color: ink) : mark,
            ),
            Flexible(child: Text(label, textAlign: TextAlign.center)),
          ],
        ),
      ),
    );
  }
}
