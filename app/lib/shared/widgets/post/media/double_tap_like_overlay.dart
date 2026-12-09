import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// Wraps post media so double-tapping triggers [onDoubleTapLike] with tactile
/// haptic feedback and an Instagram-style floating heart burst animation.
///
/// Respects `MediaQuery.disableAnimationsOf(context)` (skips the burst under
/// reduced motion while still firing [onDoubleTapLike]).
class DoubleTapLikeOverlay extends StatefulWidget {
  const DoubleTapLikeOverlay({
    super.key,
    required this.child,
    this.onDoubleTapLike,
  });

  final Widget child;
  final VoidCallback? onDoubleTapLike;

  @override
  State<DoubleTapLikeOverlay> createState() => _DoubleTapLikeOverlayState();
}

class _DoubleTapLikeOverlayState extends State<DoubleTapLikeOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 650),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.4,
        end: 1.18,
      ).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.18,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 25,
    ),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 20),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 0.85,
      ).chain(CurveTween(curve: Curves.easeIn)),
      weight: 20,
    ),
  ]).animate(_controller);
  late final Animation<double> _opacity = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.96), weight: 15),
    TweenSequenceItem(tween: ConstantTween(0.96), weight: 55),
    TweenSequenceItem(tween: Tween(begin: 0.96, end: 0.0), weight: 30),
  ]).animate(_controller);

  void _handleDoubleTap() {
    final cb = widget.onDoubleTapLike;
    if (cb == null) return;
    unawaited(HapticFeedback.lightImpact());
    cb();
    if (!MediaQuery.disableAnimationsOf(context)) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.onDoubleTapLike == null) return widget.child;
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onDoubleTap: _handleDoubleTap,
      child: Stack(
        alignment: Alignment.center,
        children: [
          widget.child,
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                if (!_controller.isAnimating) return const SizedBox.shrink();
                return Opacity(
                  opacity: _opacity.value,
                  child: Transform.scale(scale: _scale.value, child: child),
                );
              },
              child: Icon(
                Icons.favorite_rounded,
                key: const ValueKey('double-tap-heart-burst'),
                size: 76,
                color: AppColors.onPhotoBackground,
                shadows: [
                  Shadow(
                    color: Theme.of(context).colorScheme.scrim
                        .withValues(alpha: 0.35),
                    blurRadius: 16,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
