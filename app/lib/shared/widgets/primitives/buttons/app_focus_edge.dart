import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'app_focus_ring.dart';

/// The keyboard focus of the control it is the content of (the child of an
/// `InkWell`, a menu entry, a Material button): a ring just inside the edge,
/// in the accent on a band of the page's colour. One of the two stands out on
/// any fill (WCAG 1.4.11).
///
/// It shows while that control itself has the focus, moved by a keyboard: not
/// after a tap, and not on a row while a button inside the row has it. It is
/// painted over the content and takes no room. Inside an [AppFocusRing] it
/// draws nothing: that is the ring.
class AppFocusEdge extends StatefulWidget {
  const AppFocusEdge({
    super.key,
    required this.child,
    this.shape = const RoundedRectangleBorder(),
    this.outset = EdgeInsets.zero,
  });

  /// The Material buttons of the theme.
  static Widget button(BuildContext _, Set<WidgetState> _, Widget? child) =>
      AppFocusEdge(
        shape: const StadiumBorder(),
        child: child ?? const SizedBox.shrink(),
      );

  /// Whether [widget] draws a ring now.
  @visibleForTesting
  static bool isRing(Widget widget) =>
      widget is CustomPaint && widget.foregroundPainter is _EdgePainter;

  /// [outset] of a control that is only its text.
  static const aroundText = EdgeInsets.symmetric(horizontal: 6, vertical: 3);

  /// [outset] of a menu entry, whose padding is not part of its content.
  static const menuEntry = EdgeInsets.symmetric(horizontal: AppSpacing.sm);

  /// [outset] of a control with a border of 2 dp, which is painted over its
  /// content: the ring stands inside it.
  static const insideBorder = EdgeInsets.all(-3);

  static const double _width = 2;

  final Widget child;
  final ShapeBorder shape;

  /// How far the ring stands outside the content.
  final EdgeInsets outset;

  @override
  State<AppFocusEdge> createState() => _AppFocusEdgeState();
}

class _AppFocusEdgeState extends State<AppFocusEdge> {
  bool _focused = false;

  void _onMode(FocusHighlightMode _) => setState(() {});

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Again whenever the focus of the control, or inside it, changes.
    final focused = Focus.maybeOf(context)?.hasPrimaryFocus ?? false;
    if (focused == _focused) return;
    final manager = FocusManager.instance;
    focused
        ? manager.addHighlightModeListener(_onMode)
        : manager.removeHighlightModeListener(_onMode);
    _focused = focused;
  }

  @override
  void dispose() {
    if (_focused) FocusManager.instance.removeHighlightModeListener(_onMode);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shown =
        _focused &&
        FocusManager.instance.highlightMode == FocusHighlightMode.traditional &&
        context.findAncestorWidgetOfExactType<AppFocusRing>() == null &&
        // Of the same control: one ring.
        context.findAncestorStateOfType<_AppFocusEdgeState>()?._focused != true;
    final colors = Theme.of(context).colorScheme;
    return CustomPaint(
      foregroundPainter: shown
          ? _EdgePainter(
              color: colors.primary,
              band: colors.surface,
              shape: widget.shape,
              outset: widget.outset,
              direction: Directionality.of(context),
            )
          : null,
      child: widget.child,
    );
  }
}

class _EdgePainter extends CustomPainter {
  const _EdgePainter({
    required this.color,
    required this.band,
    required this.shape,
    required this.outset,
    required this.direction,
  });

  final Color color;
  final Color band;
  final ShapeBorder shape;
  final EdgeInsets outset;
  final TextDirection direction;

  @override
  void paint(Canvas canvas, Size size) {
    const width = AppFocusEdge._width;
    final edge = outset.inflateRect(Offset.zero & size);
    final paint = Paint()..style = PaintingStyle.stroke;
    void stroke(double inset, double width, Color color) => canvas.drawPath(
      shape.getOuterPath(edge.deflate(inset), textDirection: direction),
      paint
        ..color = color
        ..strokeWidth = width,
    );
    stroke(width, 2 * width, band);
    stroke(width / 2, width, color);
  }

  @override
  bool shouldRepaint(_EdgePainter old) =>
      old.color != color ||
      old.band != band ||
      old.shape != shape ||
      old.outset != outset ||
      old.direction != direction;
}
