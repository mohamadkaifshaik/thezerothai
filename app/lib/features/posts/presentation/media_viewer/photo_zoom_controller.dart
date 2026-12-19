part of 'post_photo_screen.dart';

/// How a photo of [aspect] (width / height) sits in a [viewport]: the whole
/// photo, never cropped (contain). An unknown aspect (0) fills the viewport
/// and lets the image widget contain it.
@visibleForTesting
Size photoFit(Size viewport, double aspect) {
  if (aspect <= 0 || viewport.isEmpty) return viewport;
  final viewportAspect = viewport.width / viewport.height;
  return aspect >= viewportAspect
      ? Size(viewport.width, viewport.width / aspect)
      : Size(viewport.height * aspect, viewport.height);
}

/// [offset] (from the viewport centre) kept so the [fitted] photo at [scale]
/// never shows a gap inside the [viewport]: on an axis where it overflows it
/// may move up to the overflow, otherwise it stays centred.
@visibleForTesting
Offset clampPhotoOffset(
  Offset offset,
  Size fitted,
  double scale,
  Size viewport,
) {
  double axis(double value, double photo, double view) {
    final limit = math.max(0.0, (photo * scale - view) / 2);
    return value.clamp(-limit, limit);
  }

  return Offset(
    axis(offset.dx, fitted.width, viewport.width),
    axis(offset.dy, fitted.height, viewport.height),
  );
}

/// One photo with its own pan and zoom, as on X. It opens whole (contain,
/// scale 1); double-tap zooms to 2.5x at the tapped point and a second
/// double-tap returns to contain; a pinch zooms 1x to 4x with the pan clamped
/// to the photo, and a pinch below contain snaps back to it. A sideways drag
/// at scale 1 is the page swipe's; an upright one is reported to
/// [onDismissDrag] and [onDismissEnd] where they are set. One tap calls
/// [onTap].
class _ZoomablePhoto extends StatefulWidget {
  const _ZoomablePhoto({
    super.key,
    required this.aspect,
    required this.child,
    required this.onTap,
    required this.onZoomed,
    this.onDismissDrag,
    this.onDismissEnd,
    this.onLongPress,
  });

  /// Width / height of the photo, 0 when unknown (the image widget contains
  /// it inside the viewport).
  final double aspect;
  final Widget child;
  final VoidCallback onTap;

  /// Whether the photo is zoomed in past contain.
  final ValueChanged<bool> onZoomed;

  /// The running vertical offset (dp, from where the finger went down) of a
  /// one-finger drag at 1x. Null: no swipe to close (tablet, desktop).
  final ValueChanged<double>? onDismissDrag;

  /// That drag let go, with its vertical velocity in dp/s.
  final ValueChanged<double>? onDismissEnd;

  /// A hold on the photo. While set, a hold never counts as a tap, and the
  /// photo's own tap and hold semantics are left to its caller's
  /// [Semantics].
  final VoidCallback? onLongPress;

  @override
  State<_ZoomablePhoto> createState() => _PhotoZoomController();
}

class _PhotoZoomController extends State<_ZoomablePhoto>
    with SingleTickerProviderStateMixin {
  static const _maxZoom = 4.0;
  static const _doubleTapZoom = 2.5;

  double _scale = 1;
  Offset _offset = Offset.zero;
  Size _viewport = Size.zero;
  Offset _doubleTapAt = Offset.zero;

  late final AnimationController _anim = AnimationController(vsync: this)
    ..addListener(_tick)
    ..addStatusListener(_onAnimStatus);
  double _fromScale = 1;
  double _toScale = 1;
  Offset _fromOffset = Offset.zero;
  Offset _toOffset = Offset.zero;
  double _startScale = 1;
  Offset _startOffset = Offset.zero;
  Offset _startFocal = Offset.zero;
  bool _reportedZoomed = false;

  Size get _fitted => photoFit(_viewport, widget.aspect);

  bool get _zoomedIn => _scale > 1.01;

  void _report() {
    final zoomed = _zoomedIn;
    if (zoomed != _reportedZoomed) {
      _reportedZoomed = zoomed;
      widget.onZoomed(zoomed);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  /// A live pinch may dip a little below contain (it snaps back on release).
  void _setLive(double scale, Offset offset) {
    final s = scale.clamp(0.7, _maxZoom);
    setState(() {
      _scale = s;
      _offset = clampPhotoOffset(offset, _fitted, s, _viewport);
    });
    _report();
  }

  /// Moves to [scale] and [offset], animated unless reduced motion. A new move
  /// replaces one in flight (the controller's one listener reads the target).
  void _goTo(double scale, Offset offset) {
    _anim.stop();
    _fromScale = _scale;
    _fromOffset = _offset;
    _toScale = scale;
    _toOffset = clampPhotoOffset(offset, _fitted, scale, _viewport);
    if (MediaQuery.disableAnimationsOf(context)) {
      _finishMove();
      return;
    }
    _anim
      ..duration = AppMotion.expoOutShort
      ..forward(from: 0);
  }

  void _tick() {
    final t = AppMotion.expoOut.transform(_anim.value);
    setState(() {
      _scale = _fromScale + (_toScale - _fromScale) * t;
      _offset = Offset.lerp(_fromOffset, _toOffset, t)!;
    });
    _report();
  }

  void _onAnimStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed) _finishMove();
  }

  void _finishMove() {
    if (!mounted) return;
    setState(() {
      _scale = _toScale;
      _offset = _toOffset;
    });
    _report();
  }

  void _onScaleStart(ScaleStartDetails d) {
    _anim.stop();
    _startScale = _scale;
    _startOffset = _offset;
    _startFocal = d.localFocalPoint - _viewport.center(Offset.zero);
  }

  /// Fingers on the photo, and the global y where a gesture that began with
  /// one finger went down (null once a second finger joins it).
  int _pointers = 0;
  double? _dismissFrom;
  bool _dismissing = false;

  void _onPointerDown(PointerDownEvent e) {
    _pointers++;
    _dismissFrom = _pointers == 1 ? e.position.dy : null;
  }

  void _onPointerGone(PointerEvent e) {
    if (_pointers > 0) _pointers--;
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    // One finger pans only a zoomed photo; at contain a sideways drag is the
    // page swipe's (it wins at touch slop) and an upright one closes.
    if (d.pointerCount < 2 && !_zoomedIn) {
      final from = _dismissFrom;
      final onDrag = widget.onDismissDrag;
      if (from != null && onDrag != null) {
        _dismissing = true;
        // In global coordinates: the photo moves with the drag.
        onDrag(d.focalPoint.dy - from);
      }
      return;
    }
    final scale = d.pointerCount < 2 ? _startScale : _startScale * d.scale;
    final focal = d.localFocalPoint - _viewport.center(Offset.zero);
    final ratio = scale.clamp(0.7, _maxZoom) / _startScale;
    _setLive(scale, focal - (_startFocal - _startOffset) * ratio);
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (_dismissing) {
      _dismissing = false;
      if (d.pointerCount == 0) {
        widget.onDismissEnd?.call(d.velocity.pixelsPerSecond.dy);
      } else {
        // A second finger joined: no closing, the photo goes back.
        widget.onDismissDrag?.call(0);
        widget.onDismissEnd?.call(0);
      }
    }
    if (_scale <= 1.01) _goTo(1, Offset.zero);
  }

  void _onDoubleTap() {
    if (_zoomedIn) {
      _goTo(1, Offset.zero);
      return;
    }
    final focal = _doubleTapAt - _viewport.center(Offset.zero);
    _goTo(
      _doubleTapZoom,
      focal - (focal - _offset) * (_doubleTapZoom / _scale),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final viewport = constraints.biggest;
      if (viewport != _viewport) {
        final first = _viewport == Size.zero;
        _viewport = viewport;
        // A new viewport (rotation, the panel changing size, a window
        // resize): the pan may now point past the photo's edge.
        if (!first && _scale > 1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            setState(
              () => _offset = clampPhotoOffset(
                _offset,
                _fitted,
                _scale,
                _viewport,
              ),
            );
          });
        }
      }
      final detector = GestureDetector(
        behavior: HitTestBehavior.opaque,
        // The caller's Semantics carries the tap and the hold on a phone.
        excludeFromSemantics: widget.onLongPress != null,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onDoubleTapDown: (d) => _doubleTapAt = d.localPosition,
        onDoubleTap: _onDoubleTap,
        onScaleStart: _onScaleStart,
        onScaleUpdate: _onScaleUpdate,
        onScaleEnd: _onScaleEnd,
        child: ClipRect(
          child: SizedBox.expand(
            child: Center(
              child: Transform.translate(
                offset: _offset,
                child: Transform.scale(
                  scale: _scale,
                  child: SizedBox.fromSize(size: _fitted, child: widget.child),
                ),
              ),
            ),
          ),
        ),
      );
      if (widget.onDismissDrag == null) return detector;
      // Where the finger went down: the scale gesture only starts past its
      // slop, and the drag is measured from the touch.
      return Listener(
        onPointerDown: _onPointerDown,
        onPointerUp: _onPointerGone,
        onPointerCancel: _onPointerGone,
        child: detector,
      );
    },
  );
}
