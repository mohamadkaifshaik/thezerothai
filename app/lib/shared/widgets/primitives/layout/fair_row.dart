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
    super.children,
  });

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
  );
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
  });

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
