import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// In a reversed list, keeps [child] at the TOP while everything fits on the
/// screen: a short thread starts under the header and fills down. Once it does
/// not fit it is the plain list, anchored at the newest message.
///
/// It must be the last sliver. Unlike `shrinkWrap`, the viewport keeps its size
/// and lays out only the rows near the screen.
class SliverTopWhenShort extends SingleChildRenderObjectWidget {
  const SliverTopWhenShort({super.key, required Widget child})
    : super(child: child);

  @override
  RenderSliverTopWhenShort createRenderObject(BuildContext context) =>
      RenderSliverTopWhenShort();
}

class RenderSliverTopWhenShort extends RenderProxySliver {
  /// The empty space under the child (between it and the slivers before).
  double _gap = 0;

  @override
  void performLayout() {
    assert(constraints.axisDirection == AxisDirection.up);
    _gap = 0;
    child!.layout(constraints, parentUsesSize: true);
    final list = child!.geometry!;
    geometry = list;
    if (list.scrollOffsetCorrection != null) return;
    // Exact when it matters: a list that does not fill the screen has laid out
    // every row.
    _gap = math.max(
      0,
      constraints.viewportMainAxisExtent -
          constraints.precedingScrollExtent -
          list.scrollExtent,
    );
    if (_gap == 0) return;
    final extent = list.scrollExtent + _gap;
    final painted = calculatePaintOffset(constraints, from: 0, to: extent);
    geometry = SliverGeometry(
      scrollExtent: extent,
      maxPaintExtent: extent,
      paintExtent: painted,
      cacheExtent: calculateCacheOffset(constraints, from: 0, to: extent),
      hitTestExtent: painted,
      hasVisualOverflow: list.hasVisualOverflow,
    );
  }

  Offset get _childOffset => Offset(
    0,
    _gap == 0 ? 0 : geometry!.paintExtent - _gap - child!.geometry!.paintExtent,
  );

  @override
  double childMainAxisPosition(RenderSliver child) => _gap;

  @override
  double? childScrollOffset(RenderObject child) => _gap;

  @override
  bool hitTestChildren(
    SliverHitTestResult result, {
    required double mainAxisPosition,
    required double crossAxisPosition,
  }) =>
      child!.geometry!.hitTestExtent > 0 &&
      child!.hitTest(
        result,
        mainAxisPosition: mainAxisPosition - _gap,
        crossAxisPosition: crossAxisPosition,
      );

  @override
  void applyPaintTransform(RenderObject child, Matrix4 transform) {
    final offset = _childOffset;
    transform.translateByDouble(offset.dx, offset.dy, 0, 1);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child!.geometry!.visible) {
      context.paintChild(child!, offset + _childOffset);
    }
  }
}
