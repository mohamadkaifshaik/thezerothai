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
        mark: const CustomPaint(painter: _GoogleMark()),
        white: onDark,
      ),
      if (_appleAvailable)
        _SocialPill(
          label: stacked ? 'Continue with Apple' : 'Apple',
          semanticsLabel: 'Continue with Apple',
          onPressed: isSubmitting ? null : onAppleTap,
          busy: appleBusy,
          mark: const Icon(Icons.apple, size: AppAuthLayout.socialMarkSize + 2),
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

/// The reference's four Google SVG paths, translated to native Canvas paths.
class _GoogleMark extends CustomPainter {
  const _GoogleMark();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    final paint = Paint();
    canvas.drawPath(
      Path()
        ..moveTo(21.6, 12.23)
        ..relativeCubicTo(0, -.71, -.06, -1.39, -.18, -2.05)
        ..lineTo(12, 10.18)
        ..relativeLineTo(0, 3.88)
        ..relativeLineTo(5.38, 0)
        ..relativeArcToPoint(
          const Offset(-1.99, 3.02),
          radius: const Radius.circular(4.6),
        )
        ..relativeLineTo(0, 2.52)
        ..relativeLineTo(3.23, 0)
        ..relativeCubicTo(1.89, -1.74, 2.98, -4.3, 2.98, -7.37)
        ..close(),
      paint..color = AppAuthPalette.googleBlue,
    );
    canvas.drawPath(
      Path()
        ..moveTo(12, 22)
        ..relativeCubicTo(2.7, 0, 4.96, -.9, 6.62, -2.4)
        ..relativeLineTo(-3.23, -2.52)
        ..relativeCubicTo(-.9, .6, -2.05, .97, -3.39, .97)
        ..relativeCubicTo(-2.6, 0, -4.8, -1.76, -5.59, -4.12)
        ..lineTo(3.07, 13.93)
        ..relativeLineTo(0, 2.6)
        ..arcToPoint(
          const Offset(12, 22),
          radius: const Radius.circular(10),
          clockwise: false,
        )
        ..close(),
      paint..color = AppAuthPalette.googleGreen,
    );
    canvas.drawPath(
      Path()
        ..moveTo(6.41, 13.93)
        ..relativeArcToPoint(
          const Offset(0, -3.86),
          radius: const Radius.circular(6),
        )
        ..relativeLineTo(0, -2.6)
        ..lineTo(3.07, 7.47)
        ..relativeArcToPoint(
          const Offset(0, 9.06),
          radius: const Radius.circular(10),
          clockwise: false,
        )
        ..relativeLineTo(3.34, -2.6)
        ..close(),
      paint..color = AppAuthPalette.googleYellow,
    );
    canvas.drawPath(
      Path()
        ..moveTo(12, 5.95)
        ..relativeCubicTo(1.47, 0, 2.79, .5, 3.83, 1.5)
        ..lineTo(18.7, 4.6)
        ..arcToPoint(
          const Offset(12, 2),
          radius: const Radius.circular(9.6),
          clockwise: false,
        )
        ..relativeArcToPoint(
          const Offset(-8.93, 5.47),
          radius: const Radius.circular(10),
          clockwise: false,
        )
        ..relativeLineTo(3.34, 2.6)
        ..arcToPoint(
          const Offset(12, 5.95),
          radius: const Radius.circular(5.98),
        )
        ..close(),
      paint..color = AppAuthPalette.googleRed,
    );
  }

  @override
  bool shouldRepaint(_GoogleMark oldDelegate) => false;
}
