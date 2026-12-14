import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/primitives/display/app_rings.dart';
import '../../../shared/widgets/primitives/display/dz_mark.dart';
import '../../theme/app_theme.dart';

/// Shown while Firebase reports the initial session. Routing owns the exit;
/// this presentation never adds a delay or changes authentication state.
///
/// Deep Navy in both appearances, with the white mark centred on the window
/// at [AppAuthLayout.splashMark]: exactly where the Android, iOS and web
/// launch screens drew it, so the first Flutter frame continues the native
/// splash with no colour jump or blink. The radial wash, teal rings and
/// wordmark then fade in (instantly under reduced motion), and the pill
/// loader appears only when the start is slow.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _reveal = AnimationController(
    vsync: this,
    duration: AppAuthLayout.splashReveal,
  );
  late final CurvedAnimation _fade = CurvedAnimation(
    parent: _reveal,
    curve: Curves.easeOutCubic,
  );
  Timer? _loaderTimer;
  bool _showLoader = false;

  @override
  void initState() {
    super.initState();
    _loaderTimer = Timer(AppAuthLayout.splashLoaderDelay, () {
      if (mounted) setState(() => _showLoader = true);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _reveal.value = 1;
    } else if (_reveal.isDismissed) {
      _reveal.forward();
    }
  }

  @override
  void dispose() {
    _loaderTimer?.cancel();
    _fade.dispose();
    _reveal.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final phone = size.width < AppBreakpoints.mobile;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final fade = _fade;
    const mark = AppAuthLayout.splashMark;
    final rings = phone
        ? AppAuthLayout.splashPhoneRings
        : AppAuthLayout.splashWideRings;
    final wordmarkSize = phone
        ? AppAuthLayout.splashWordmarkPhone
        : AppAuthLayout.splashWordmarkWide;

    // Always the dark theme: the splash is navy in both appearances, like
    // the launch screens before it.
    return Theme(
      data: appDarkTheme,
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          final teal = context.appColors.accentText;
          return Scaffold(
            backgroundColor: AppPalette.navy,
            body: Stack(
              fit: StackFit.expand,
              children: [
                FadeTransition(
                  opacity: fade,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(gradient: AppGradients.splash),
                  ),
                ),
                FadeTransition(
                  opacity: fade,
                  child: Center(
                    child: OverflowBox(
                      maxWidth: double.infinity,
                      maxHeight: double.infinity,
                      child: SizedBox.square(
                        dimension: rings.last.$1,
                        child: AppRings(
                          rings: rings,
                          color: teal,
                          centre: (box) => box.center(Offset.zero),
                        ),
                      ),
                    ),
                  ),
                ),
                const Center(child: DzMark(size: mark)),
                // The words sit under the mark without moving it.
                Positioned(
                  left: AppSpacing.lg,
                  right: AppSpacing.lg,
                  top:
                      size.height / 2 +
                      mark / 2 +
                      (size.height <= 360
                          ? AppSpacing.sm
                          : AppAuthLayout.splashGap),
                  child: FadeTransition(
                    opacity: fade,
                    child: SlideTransition(
                      position: Tween(
                        begin: Offset(0, reduceMotion ? 0 : .25),
                        end: Offset.zero,
                      ).animate(fade),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Semantics(
                            header: true,
                            child: Text(
                              'DZEROTH',
                              textAlign: TextAlign.center,
                              style: AppTextStyles.wordmark(theme).copyWith(
                                fontSize: wordmarkSize,
                                letterSpacing:
                                    (phone ? .2 : .24) * wordmarkSize,
                              ),
                            ),
                          ),
                          if (size.height > 360) ...[
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'Zero distance.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom:
                      AppAuthLayout.splashLoaderBottom +
                      MediaQuery.paddingOf(context).bottom,
                  child: AnimatedOpacity(
                    opacity: _showLoader ? 1 : 0,
                    duration: reduceMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    child: Center(child: _PillLoader(active: _showLoader)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Three slanted teal pills (the mark's -44° slash), the bright one stepping
/// along (a still row under reduced motion). One live region names the wait.
class _PillLoader extends StatefulWidget {
  const _PillLoader({required this.active});

  /// Hidden loaders do not tick.
  final bool active;

  @override
  State<_PillLoader> createState() => _PillLoaderState();
}

class _PillLoaderState extends State<_PillLoader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  void _sync() {
    if (!widget.active || MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(_PillLoader oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final teal = context.appColors.accentText;
    const alphas = [1.0, .45, .18];
    return Semantics(
      container: true,
      liveRegion: widget.active,
      label: 'Loading DZEROTH',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final lead = MediaQuery.disableAnimationsOf(context)
              ? 0
              : (_controller.value * alphas.length).floor() % alphas.length;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < alphas.length; i++) ...[
                if (i > 0) const SizedBox(width: AppAuthLayout.splashPillGap),
                Transform.rotate(
                  angle: -0.768, // -44deg
                  child: Container(
                    width: AppAuthLayout.splashPill.width,
                    height: AppAuthLayout.splashPill.height,
                    decoration: BoxDecoration(
                      color: teal.withValues(
                        alpha: alphas[(i - lead) % alphas.length],
                      ),
                      borderRadius: BorderRadius.circular(
                        AppAuthLayout.splashPill.height,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
