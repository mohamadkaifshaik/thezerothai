import 'sign_in_provider_mark.dart';
import '../../../../core/theme/app_theme.dart';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/app_config.dart';
import '../../../../shared/widgets/primitives/feedback/app_spinner.dart';

/// Google + Apple sign-in buttons. Apple is available on macOS, configured
/// web builds, and iOS builds with [AppConfig.appleSignInIosEnabled]; where it
/// is not, only Google is offered.
class SocialSignInButtons extends StatelessWidget {
  const SocialSignInButtons({
    super.key,
    required this.isSubmitting,
    required this.onGoogleTap,
    required this.onAppleTap,
    this.googleBusy = false,
    this.appleBusy = false,
    this.stacked = false,
    this.onDark = false,
    this.appleOnIosEnabled = AppConfig.appleSignInIosEnabled,
  });

  final bool isSubmitting;
  final VoidCallback onGoogleTap;
  final VoidCallback onAppleTap;
  final bool googleBusy;
  final bool appleBusy;

  /// Welcome's full-width "Continue with ..." pills, one under the other,
  /// instead of the forms' two side by side.
  final bool stacked;

  /// On Welcome's navy page: Google is the white pill.
  final bool onDark;

  /// Defaults to [AppConfig.appleSignInIosEnabled]; overridable in tests.
  final bool appleOnIosEnabled;

  /// Web needs an Apple Services ID (`APPLE_SERVICE_ID`), otherwise the button
  /// can only fail. Checked before the platform because on web
  /// `defaultTargetPlatform` reports the browser's OS (macOS/iOS on Apple devices).
  bool get _appleAvailable {
    if (kIsWeb) return AppConfig.appleSignInOnWebConfigured;
    return (defaultTargetPlatform == TargetPlatform.iOS && appleOnIosEnabled) ||
        defaultTargetPlatform == TargetPlatform.macOS;
  }

  @override
  Widget build(BuildContext context) {
    final pills = [
      _SocialPill(
        label: stacked ? 'Continue with Google' : 'Google',
        semanticsLabel: 'Continue with Google',
        onPressed: isSubmitting ? null : onGoogleTap,
        busy: googleBusy,
        mark: const SignInProviderMark('google.com'),
        white: onDark,
      ),
      if (_appleAvailable)
        _SocialPill(
          label: stacked ? 'Continue with Apple' : 'Apple',
          semanticsLabel: 'Continue with Apple',
          onPressed: isSubmitting ? null : onAppleTap,
          busy: appleBusy,
          mark: const SignInProviderMark('apple.com'),
        ),
    ];
    return stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: AppAuthLayout.socialGap,
            children: pills,
          )
        : Row(
            spacing: AppAuthLayout.socialGap,
            children: [for (final pill in pills) Expanded(child: pill)],
          );
  }
}

/// An outline pill with the provider's mark, or the [white] one.
class _SocialPill extends StatelessWidget {
  const _SocialPill({
    required this.label,
    required this.semanticsLabel,
    required this.onPressed,
    required this.mark,
    this.busy = false,
    this.white = false,
  });

  final String label;
  final String semanticsLabel;
  final VoidCallback? onPressed;
  final Widget mark;
  final bool busy;
  final bool white;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ink = white ? AppPalette.navy : colors.onSurface;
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
          backgroundColor: white ? AppPalette.white : null,
          disabledForegroundColor: white ? ink : null,
          disabledBackgroundColor: white
              ? AppPalette.white.withValues(alpha: .7)
              : null,
          side: white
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
