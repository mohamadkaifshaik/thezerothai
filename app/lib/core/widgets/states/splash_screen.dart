import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/primitives/display/app_seats.dart';
import '../../../shared/widgets/primitives/display/dz_mark.dart';
import '../../theme/app_theme.dart';

/// Shown while Firebase reports the initial session. Routing owns the exit;
/// this presentation never adds a delay or changes authentication state.
///
/// Deep Navy in both appearances, with the white mark centred on the window
/// at [AppAuthLayout.splashMark]: exactly where the Android, iOS and web
/// launch screens drew it, so the first Flutter frame continues the native
/// splash with no colour jump or blink. The wordmark then fades in (instantly
/// under reduced motion), and three seats that fill appear only when the start
/// is slow.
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
    const mark = AppAuthLayout.splashMark;
    final wordmarkSize = phone
        ? AppAuthLayout.splashWordmarkPhone
        : AppAuthLayout.splashWordmarkWide;

    // Always the dark theme: the splash is navy in both appearances, like
    // the launch screens before it.
    return Theme(
      data: appDarkTheme,
      child: Scaffold(
        backgroundColor: AppPalette.navy,
        body: Stack(
          fit: StackFit.expand,
          children: [
            const Center(child: DzMark(size: mark)),
            // The word and the seats sit under the mark without moving it,
            // and shrink together on a very low window.
            Positioned(
              left: AppSpacing.lg,
              right: AppSpacing.lg,
              top:
                  size.height / 2 +
                  mark / 2 +
                  (size.height <= 360
                      ? AppSpacing.sm
                      : AppAuthLayout.splashGap),
              bottom: 0,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FadeTransition(
                      opacity: _fade,
                      child: SlideTransition(
                        position: Tween(
                          begin: Offset(0, reduceMotion ? 0 : .25),
                          end: Offset.zero,
                        ).animate(_fade),
                        child: Semantics(
                          header: true,
                          child: Text(
                            'DZEROTH',
                            textAlign: TextAlign.center,
                            style: AppTextStyles.wordmark(appDarkTheme)
                                .copyWith(
                                  fontSize: wordmarkSize,
                                  letterSpacing:
                                      (phone ? .2 : .24) * wordmarkSize,
                                ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: AppAuthLayout.splashSeatsGap),
                    AnimatedOpacity(
                      opacity: _showLoader ? 1 : 0,
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 240),
                      child: _FillingSeats(active: _showLoader),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Three seats taken one after the other, over and over (a still row under
/// reduced motion). One live region names the wait.
class _FillingSeats extends StatefulWidget {
  const _FillingSeats({required this.active});

  /// Hidden seats do not tick.
  final bool active;

  @override
  State<_FillingSeats> createState() => _FillingSeatsState();
}

class _FillingSeatsState extends State<_FillingSeats>
    with SingleTickerProviderStateMixin {
  static const _seats = 3;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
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
  void didUpdateWidget(_FillingSeats oldWidget) {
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
    return Semantics(
      container: true,
      liveRegion: widget.active,
      label: 'Loading DZEROTH',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => AppSeats(
          total: _seats,
          // None, one, two, three, and again.
          taken: MediaQuery.disableAnimationsOf(context)
              ? _seats - 1
              : (_controller.value * (_seats + 1)).floor(),
          size: AppAuthLayout.splashSeat,
        ),
      ),
    );
  }
}
