import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';

/// Whether sheets and pages that sit over the app open as a dialog or a menu
/// in [context]: from 600 dp. A phone gets a sheet or a whole page.
bool opensAsDialog(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile;

/// The `insetPadding` of a dialog shown without a `SafeArea`: it stands in the
/// middle of the window, whatever the page under it shows, at most [maxWidth]
/// wide and 24 dp clear of the window's edges (or of the safe area, where that
/// is more). `Dialog` adds the keyboard itself.
///
/// The room is the same on both sides, so a landscape notch does not push the
/// dialog off the middle.
EdgeInsets dialogInsets(BuildContext context, {double? maxWidth}) {
  const margin = AppSpacing.lg;
  final padding = MediaQuery.paddingOf(context);
  var side = math.max(padding.left, padding.right) + margin;
  if (maxWidth != null) {
    side = math.max(side, (MediaQuery.sizeOf(context).width - maxWidth) / 2);
  }
  return EdgeInsets.fromLTRB(
    side,
    math.max(padding.top, margin),
    side,
    math.max(padding.bottom, margin),
  );
}
