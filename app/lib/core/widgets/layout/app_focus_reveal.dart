import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Scrolls the control that Tab or an arrow key moves to clear of what lies
/// over the page, for everything in [child] (WCAG 2.4.11).
///
/// Flutter scrolls it to the edge of its list, which on a phone is under the
/// floating bar or the reply field, and leaves one that is above the part on
/// screen where it is. The bars report their height as the bottom padding of
/// the `MediaQuery`; that is kept free here, as is a pinned header.
///
/// Only these keys do it: focus that the app gives back (a menu that closes)
/// must not pull the page to it.
class AppFocusReveal extends StatelessWidget {
  const AppFocusReveal({super.key, required this.child});

  final Widget child;

  /// Between the control and the bar: its focus ring.
  static const double _margin = 6;

  /// Lists in lists that are scrolled for one control.
  static const int _depth = 4;

  /// The new focus is known once the focus manager has run (a microtask).
  static void _afterMove() => WidgetsBinding.instance
    ..addPostFrameCallback((_) => reveal(FocusManager.instance.primaryFocus))
    ..ensureVisualUpdate();

  /// Scrolls [node] into view after the frame that shows its focus.
  static void reveal(FocusNode? node, [int depth = _depth]) {
    if (node == null || depth == 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = node.context;
      if (context == null || !context.mounted || !node.hasPrimaryFocus) return;
      // The next list around it is measured once this one has moved.
      if (_scroll(context)) return reveal(node, depth - 1);
      FocusRevealed(node.rect).dispatch(context);
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  /// Moves the nearest list that hides some of [context]; false when none
  /// does.
  static bool _scroll(BuildContext context) {
    final target = context.findRenderObject();
    if (target is! RenderBox || !target.hasSize) return false;
    RenderObject inner = target;
    var scrollable = Scrollable.maybeOf(context);
    while (scrollable != null) {
      final position = scrollable.position;
      final box = scrollable.context.findRenderObject();
      final viewport = RenderAbstractViewport.maybeOf(inner);
      // One that is on its way already (the feed's J and K) is left alone.
      if (box is RenderBox &&
          viewport != null &&
          position.hasContentDimensions &&
          !position.isScrollingNotifier.value) {
        final rect = MatrixUtils.transformRect(
          target.getTransformTo(inner),
          Offset.zero & target.size,
        );
        final over = position.axis == Axis.vertical
            ? _covered(scrollable.context, box)
            : 0.0;
        final reversed = scrollable.axisDirection == AxisDirection.up;
        // It is in view between these two.
        final most =
            viewport.getOffsetToReveal(inner, 0, rect: rect).offset -
            (reversed ? over : 0);
        final least =
            viewport.getOffsetToReveal(inner, 1, rect: rect).offset +
            (reversed ? 0 : over);
        // One larger than the list stays where Flutter puts it.
        if (least <= most) {
          final to = position.pixels
              .clamp(least, most)
              .clamp(position.minScrollExtent, position.maxScrollExtent);
          if ((to - position.pixels).abs() > 0.5) {
            position.jumpTo(to);
            return true;
          }
        }
      }
      if (box != null) inner = box;
      scrollable = Scrollable.maybeOf(scrollable.context);
    }
    return false;
  }

  /// How much of the end of the list [box] is under a bar.
  static double _covered(BuildContext context, RenderBox box) {
    final padding = MediaQuery.paddingOf(context).bottom;
    if (padding == 0) return 0;
    final end = box.localToGlobal(Offset(0, box.size.height)).dy;
    final free = MediaQuery.sizeOf(context).height - padding;
    return end <= free ? 0 : math.max(0, end - free) + _margin;
  }

  @override
  Widget build(BuildContext context) => Actions(
    actions: {
      NextFocusIntent: _Next(),
      PreviousFocusIntent: _Previous(),
      DirectionalFocusIntent: _Directional(),
    },
    child: child,
  );
}

/// A control has the focus of the keyboard and is scrolled into view, at
/// [rect] in the window: for what floats over a corner of the page and can
/// step aside.
class FocusRevealed extends Notification {
  const FocusRevealed(this.rect);

  final Rect rect;
}

class _Next extends NextFocusAction {
  @override
  bool invoke(NextFocusIntent intent) {
    final moved = super.invoke(intent);
    AppFocusReveal._afterMove();
    return moved;
  }
}

class _Previous extends PreviousFocusAction {
  @override
  bool invoke(PreviousFocusIntent intent) {
    final moved = super.invoke(intent);
    AppFocusReveal._afterMove();
    return moved;
  }
}

class _Directional extends DirectionalFocusAction {
  @override
  void invoke(DirectionalFocusIntent intent) {
    super.invoke(intent);
    AppFocusReveal._afterMove();
  }
}
