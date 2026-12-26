import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// The keyboard focus of the button inside [child]: a ring in the accent
/// around it. Material's own sign, a tint of the button's fill, is lost on a
/// filled pill (WCAG 2.4.7).
///
/// It shows only while the focus is moved by a keyboard
/// ([FocusManager.highlightMode]), never after a tap. It is painted over the
/// layout: the button keeps its size, its taps and its semantics.
///
/// Around a button the ring stands 2 dp clear of it. [onPicture] draws it
/// just inside the edge instead, on a band of the page's colour: a picture is
/// often clipped to its frame, and may have the accent's own colour.
class AppFocusRing extends StatefulWidget {
  const AppFocusRing({
    super.key,
    required this.child,
    this.radius = AppRadius.pill,
    this.color,
    this.onPicture = false,
  });

  final Widget child;

  /// The corners of the button; a pill or a circle by default.
  final double radius;

  /// In place of the theme's accent, on a surface with colours of its own.
  final Color? color;
  final bool onPicture;

  static const double width = 2;
  static const double gap = 2;

  @override
  State<AppFocusRing> createState() => _AppFocusRingState();
}

class _AppFocusRingState extends State<AppFocusRing> {
  bool _focused = false;

  void _onFocus(bool focused) {
    if (focused == _focused) return;
    final manager = FocusManager.instance;
    focused
        ? manager.addHighlightModeListener(_onMode)
        : manager.removeHighlightModeListener(_onMode);
    setState(() => _focused = focused);
  }

  void _onMode(FocusHighlightMode _) => setState(() {});

  @override
  void dispose() {
    if (_focused) FocusManager.instance.removeHighlightModeListener(_onMode);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final shown =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      includeSemantics: false,
      onFocusChange: _onFocus,
      child: CustomPaint(
        foregroundPainter: shown
            ? _RingPainter(
                color: widget.color ?? colors.primary,
                band: widget.onPicture ? colors.surface : null,
                radius: widget.radius,
              )
            : null,
        child: widget.child,
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  const _RingPainter({
    required this.color,
    required this.band,
    required this.radius,
  });

  final Color color;

  /// Under a ring inside the edge; null draws it around the button.
  final Color? band;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    const width = AppFocusRing.width;
    final edge = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius.clamp(0, size.shortestSide / 2)),
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    if (band case final band?) {
      canvas
        ..drawRRect(
          edge.deflate(width),
          paint
            ..color = band
            ..strokeWidth = 2 * width,
        )
        ..drawRRect(
          edge.deflate(width / 2),
          paint
            ..color = color
            ..strokeWidth = width,
        );
      return;
    }
    canvas.drawRRect(
      edge.inflate(AppFocusRing.gap + width / 2),
      paint..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.color != color || old.band != band || old.radius != radius;
}
