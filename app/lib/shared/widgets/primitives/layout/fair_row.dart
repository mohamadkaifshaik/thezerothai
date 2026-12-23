import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// A [Row] whose [Flexible] children lend each other the room they do not
/// need. A plain row gives every one an equal share, so a long name is cut
/// next to a short handle although the line has space left. Here none is cut
/// while they all fit; when they do not, the short ones stay whole and the
/// long ones split what is left.
class FairRow extends Row {
  const FairRow({
    super.key,
    super.crossAxisAlignment,
    super.textBaseline,
    this.keep = const {},
    super.children,
  });

  /// Which [Flexible] children (counted among themselves, from 0) keep their
  /// full width before the others get any, in this order, each up to a part
  /// (0 to 1) of what is still free.
  final Map<int, double> keep;

  @override
  RenderFlex createRenderObject(BuildContext context) => _RenderFairRow(
    mainAxisAlignment: mainAxisAlignment,
    mainAxisSize: mainAxisSize,
    crossAxisAlignment: crossAxisAlignment,
    textDirection: getEffectiveTextDirection(context),
    verticalDirection: verticalDirection,
    textBaseline: textBaseline,
    clipBehavior: clipBehavior,
    spacing: spacing,
    keep: keep,
  );

  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderFlex renderObject,
  ) {
    super.updateRenderObject(context, renderObject);
    (renderObject as _RenderFairRow).keep = keep;
  }
}

class _RenderFairRow extends RenderFlex {
  _RenderFairRow({
    super.mainAxisAlignment,
    super.mainAxisSize,
    super.crossAxisAlignment,
    super.textDirection,
    super.verticalDirection,
    super.textBaseline,
    super.clipBehavior,
    super.spacing,
    required Map<int, double> keep,
  }) : _keep = keep;

  Map<int, double> _keep;
  set keep(Map<int, double> value) {
    if (mapEquals(value, _keep)) return;
    _keep = value;
    markNeedsLayout();
  }

  /// Shares are whole numbers in [RenderFlex]: this many to a pixel.
  static const _sharesPerPixel = 64;

  @override
  void performLayout() {
    if (constraints.hasBoundedWidth) _share(constraints.maxWidth);
    super.performLayout();
  }

  void _share(double width) {
    final wanted = <(FlexParentData, double)>[];
    var free = width - spacing * (childCount - 1);
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final data = child.parentData! as FlexParentData;
      final natural = child.getMaxIntrinsicWidth(double.infinity);
      if ((data.flex ?? 0) == 0) {
        free -= natural;
      } else {
        // Whole pixels, so a child that fits is never a hair too narrow.
        wanted.add((data, natural.ceilToDouble() + 1));
      }
    }
    if (free <= 0) return;
    final kept = [
      for (final MapEntry(:key, :value) in _keep.entries) (wanted[key], value),
    ];
    for (final ((data, natural), part) in kept) {
      // A pixel stays for each of the rest: every share is at least that.
      final room = free - (wanted.length - 1);
      if (wanted.length == 1 || room <= 0) break;
      final most = math.min(room, free * part);
      final share = math.min(natural, most);
      data.flex = (share * _sharesPerPixel).round();
      free -= share;
      wanted.removeWhere((w) => identical(w.$1, data));
    }
    // The smallest first: what one leaves over goes to those after it.
    wanted.sort((a, b) => a.$2.compareTo(b.$2));
    var left = free;
    for (final (i, (data, natural)) in wanted.indexed) {
      final last = i == wanted.length - 1;
      final even = left / (wanted.length - i);
      final share = !last && natural < even ? natural : even;
      data.flex = (share * _sharesPerPixel).round().clamp(1, 1 << 30);
      left -= share;
    }
  }
}
