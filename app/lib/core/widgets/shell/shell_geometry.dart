import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../theme/app_theme.dart';
import '../layout/tablet_layout.dart';

/// The width band of the window. Decided by the window
/// width only, never by the device type.
enum ShellBand {
  /// < 600 dp: the phone chrome (ADR-0034).
  phone,

  /// 600-839 dp, band A: rail + one fluid column.
  medium,

  /// 840-1199 dp, band B: rail + two panes (the primary and, where the page
  /// has one, the context pane; list-detail from T4 on).
  expanded,

  /// >= 1200 dp: the desktop composition, unchanged (ruling R-1).
  desktop;

  static ShellBand of(double width) {
    if (width < AppBreakpoints.mobile) return ShellBand.phone;
    if (width < AppBreakpoints.expanded) return ShellBand.medium;
    if (width < AppBreakpoints.desktop) return ShellBand.expanded;
    return ShellBand.desktop;
  }

  /// One of the two tablet bands (600-1199 dp).
  bool get isTablet => this == ShellBand.medium || this == ShellBand.expanded;
}

/// Whether a geometry is measured inside the shell at 600-1199 dp.
enum ShellLayout {
  /// Outside the shell (a root page, a dialog on the window): the whole
  /// window is the content.
  window,

  /// The tablet shell: the `AppNavRail` pinned to the leading edge and the
  /// panes filling the rest, each pane taking its own safe-area insets.
  tablet,
}

/// Where the shell's chrome ends and its content starts, for one window.
///
/// Only the tablet layout at 600-1199 dp is modelled ([tablet] true): the
/// rail is [AppSize.railCompact] plus the leading safe-area inset and the
/// content is the rest of the width minus the trailing inset
/// (`C = W - 80 - insets`). Phones, desktop and the window
/// layout report the whole window as [content] and a zero [railWidth]:
/// callers keep today's behaviour there (dialogs centred on the window).
///
/// [content] spans the full window height: the top and bottom insets stay
/// inside the panes (a pane pads its header by the top inset; scrollables
/// take the bottom one).
@immutable
class ShellGeometryData {
  const ShellGeometryData({
    required this.band,
    required this.layout,
    required this.railWidth,
    required this.content,
  });

  final ShellBand band;
  final ShellLayout layout;

  /// Width of the pinned rail including the leading inset; 0 where the
  /// geometry is not modelled.
  final double railWidth;

  /// The content area in window coordinates.
  final Rect content;

  /// The tablet layout is in effect: the rail is pinned and [content] is the
  /// pane area beside it.
  bool get tablet => layout == ShellLayout.tablet && band.isTablet;

  @override
  bool operator ==(Object other) =>
      other is ShellGeometryData &&
      other.band == band &&
      other.layout == layout &&
      other.railWidth == railWidth &&
      other.content == content;

  @override
  int get hashCode => Object.hash(band, layout, railWidth, content);

  @override
  String toString() =>
      'ShellGeometryData($band, $layout, rail $railWidth, content $content)';
}

/// Publishes the [ShellGeometryData] of the tablet layout to the panes below
/// `ResponsiveScaffold` (later: dialogs, sheets and snackbars centre on the
/// content). Absent outside the tablet layout, where [maybeOf] returns null and
/// callers keep today's behaviour.
class ShellGeometry extends InheritedWidget {
  const ShellGeometry({super.key, required this.data, required super.child});

  final ShellGeometryData data;

  /// The geometry of a [window] with the safe-area [padding] in [layout]
  /// (a pure function: no `BuildContext`). [textDirection] decides which
  /// side is leading: the rail and its inset sit there.
  static ShellGeometryData contentRectFor(
    Size window,
    EdgeInsets padding,
    ShellLayout layout, {
    TextDirection textDirection = TextDirection.ltr,
  }) {
    final band = ShellBand.of(window.width);
    if (layout != ShellLayout.tablet || !band.isTablet) {
      return ShellGeometryData(
        band: band,
        layout: layout,
        railWidth: 0,
        content: Offset.zero & window,
      );
    }
    final ltr = textDirection == TextDirection.ltr;
    final leading = ltr ? padding.left : padding.right;
    final trailing = ltr ? padding.right : padding.left;
    final rail = AppSize.railCompact + leading;
    final width = (window.width - rail - trailing).clamp(0.0, window.width);
    final left = ltr ? rail : trailing;
    return ShellGeometryData(
      band: band,
      layout: layout,
      railWidth: rail,
      content: Rect.fromLTWH(left, 0, width, window.height),
    );
  }

  /// The width of band B's list pane for a
  /// content area [contentWidth] (C) wide: `clamp(0.4 * C, 320, 400)`, in
  /// whole dp. The detail takes the rest after the 1 dp hairline between the
  /// two: 840 -> 320 / 439, 1024 -> 377 / 566, 1199 -> 400 / 718.
  static double listPaneWidthFor(double contentWidth) => (contentWidth * 0.4)
      .floorToDouble()
      .clamp(AppSize.listPaneMin, AppSize.listPaneMax);

  /// The width of the page on a tablet that shows a side column, for a
  /// content area [contentWidth] wide: the feed's 600 dp, growing to 680 once
  /// the column has its full width. Null where the two do not fit (below
  /// 1024 dp): the page then keeps the whole content.
  static double? tabletFeedWidthFor(double contentWidth) {
    if (contentWidth < AppSize.contentMax + AppSize.tabletSideMin) return null;
    return (contentWidth - AppSize.sideColumn - 2 * AppSize.tabletSideGutter)
        .clamp(AppSize.contentMax, AppSize.readableMax);
  }

  /// The feed column of the desktop shell (`ResponsiveScaffold` at >= 1200
  /// dp) in window coordinates, for a [window] with the safe-area [padding]
  /// (a pure function: no `BuildContext`). It mirrors that layout: inside
  /// the safe area, one centred row of the extended rail ([railWidth]), then
  /// the [master] pane (350, Settings), the column (at most 600, taking what
  /// is left) and, without a master pane, the [side] column (24 + 350).
  /// A [wide] page takes the side column's room too. [textDirection] decides
  /// which side is leading: the rail sits there. The rect spans the safe area's height.
  /// The narrowest desktop window that fits a master pane and the side
  /// column together: the extended rail, the 350 dp pane, a full 600 dp
  /// column and the 24 + 350 dp side column (1,580 dp). Messages keeps the
  /// peer's column beside its list from here; below it the list wins.
  static const double desktopFourColumnsMin =
      AppSize.railExtended +
      AppSize.railExtendedGap +
      AppSize.sideColumn +
      AppSize.contentMax +
      AppSpacing.lg +
      AppSize.sideColumn;

  static Rect desktopColumnFor(
    Size window,
    EdgeInsets padding, {
    required bool master,
    required bool side,
    bool sideBesideMaster = false,
    bool wide = false,
    TextDirection textDirection = TextDirection.ltr,
  }) {
    final inner = math.max(0.0, window.width - padding.left - padding.right);
    final before =
        AppSize.railExtended +
        AppSize.railExtendedGap +
        (master ? AppSize.sideColumn : 0.0);
    final after = side && (!master || sideBesideMaster)
        ? AppSpacing.lg + AppSize.sideColumn
        : 0.0;
    final column = (inner - before - after).clamp(
      0.0,
      wide ? AppSize.widePage : AppSize.contentMax,
    );
    // `MainAxisAlignment.center`: the free space is split on both ends.
    final lead = math.max(0.0, (inner - before - column - after) / 2);
    final left = textDirection == TextDirection.ltr
        ? padding.left + lead + before
        : window.width - padding.right - lead - before - column;
    return Rect.fromLTWH(
      left,
      padding.top,
      column,
      math.max(0.0, window.height - padding.top - padding.bottom),
    );
  }

  static ShellGeometryData? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ShellGeometry>()?.data;

  /// The reading column of [context] follows the tablet layout's rule: a pane
  /// of the tablet shell, or a full-screen root page (a thread in band A,
  /// Drafts, Scheduled, the article reader) at 600-1199 dp. Phones, desktop and
  /// a geometry outside the shell ([ShellLayout.window]): false. Registers
  /// [context]'s dependencies (call it in a build).
  static bool readableTabletAt(BuildContext context) {
    final shell = maybeOf(context);
    if (shell != null) return shell.tablet;
    return tabletLayoutAt(context);
  }

  /// The widest a reading column may be in [context]:
  /// [AppSize.readableMax] (680) on the tablet layout
  /// ([readableTabletAt]), [otherwise] everywhere else (today's cap of the
  /// caller, 600 by default, so phones and desktop do not change).
  static double readableMaxWidth(
    BuildContext context, {
    double otherwise = AppSize.contentMax,
  }) => readableTabletAt(context) ? AppSize.readableMax : otherwise;

  /// The side inset that centres a reading column in a pane [width] wide: on
  /// the tablet layout the column grows to [AppSize.readableMax]; everywhere
  /// else it stays [AppBreakpoints.mobile] wide, as before.
  static double readableInset(BuildContext context, double width) {
    final column = readableMaxWidth(context, otherwise: AppBreakpoints.mobile);
    return math.max(0.0, (width - column) / 2);
  }

  @override
  bool updateShouldNotify(ShellGeometry oldWidget) => data != oldWidget.data;
}
