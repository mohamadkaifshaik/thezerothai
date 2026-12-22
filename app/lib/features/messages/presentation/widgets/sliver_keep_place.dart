import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keeps what is being read where it is while rows before it come, go or change
/// height: in a reversed thread that is scrolled up, a new message at the
/// newest end does not push the text on the screen.
///
/// [child] is a lazy list (`SliverList`) whose rows have keys and whose
/// delegate finds them again (`findChildIndexCallback`). Up to [slack] from the
/// newest end nothing is kept: new messages push the old ones up there.
class SliverKeepPlace extends SingleChildRenderObjectWidget {
  const SliverKeepPlace({super.key, this.slack = 0, required Widget child})
    : super(child: child);

  final double slack;

  @override
  RenderSliverKeepPlace createRenderObject(BuildContext context) =>
      RenderSliverKeepPlace(slack);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderSliverKeepPlace renderObject,
  ) => renderObject.slack = slack;
}

class RenderSliverKeepPlace extends RenderProxySliver {
  RenderSliverKeepPlace(this.slack);

  /// Read at the next layout, which a new message brings.
  double slack;

  /// The rows on the screen after the last layout and where they were, nearest
  /// the newest end first.
  List<(RenderBox, double)> _rows = const [];

  @override
  void performLayout() {
    super.performLayout();
    final list = child! as RenderSliverMultiBoxAdaptor;
    if (geometry!.scrollOffsetCorrection != null) {
      // The list moved its own rows: another layout follows.
      _rows = const [];
      return;
    }
    final moved = constraints.scrollOffset > slack ? _moved(list) : 0.0;
    _rows = _onScreen(list, moved);
    // Any row that is still there tells how far all of them went.
    if (moved != 0) geometry = SliverGeometry(scrollOffsetCorrection: moved);
  }

  double _moved(RenderSliverMultiBoxAdaptor list) {
    for (final (row, before) in _rows) {
      if (row.parent != list) continue;
      final data = row.parentData! as SliverMultiBoxAdaptorParentData;
      final now = data.layoutOffset;
      if (data.keptAlive || now == null) continue;
      final by = now - before;
      return by.abs() < precisionErrorTolerance ? 0 : by;
    }
    return 0;
  }

  List<(RenderBox, double)> _onScreen(
    RenderSliverMultiBoxAdaptor list,
    double moved,
  ) {
    final from = constraints.scrollOffset + moved;
    final to = from + constraints.remainingPaintExtent;
    final rows = <(RenderBox, double)>[];
    RenderBox? next;
    for (var row = list.firstChild; row != null; row = next) {
      next = list.childAfter(row);
      final at = list.childScrollOffset(row);
      if (at == null) continue;
      if (at >= to) break;
      final end = next == null ? null : list.childScrollOffset(next);
      if (end == null || end > from) rows.add((row, at));
    }
    return rows;
  }
}
