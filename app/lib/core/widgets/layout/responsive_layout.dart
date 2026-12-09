import 'package:material_ui/material_ui.dart';

import '../shell/shell_geometry.dart';

export '../shell/shell_geometry.dart' show ShellBand, ShellGeometry, ShellGeometryData;

/// Centralized viewport-band queries on [BuildContext].
///
/// Uses [MediaQuery.sizeOf] so widgets only rebuild when the window size
/// changes (not on keyboard insets, text scale, or padding changes).
///
/// Breakpoints (defined in [AppBreakpoints] and [ShellBand]):
/// - Mobile (`phone`): `< 600 dp`
/// - Tablet compact (`medium`, band A): `600–839 dp`
/// - Tablet expanded (`expanded`, band B): `840–1199 dp`
/// - Desktop (`desktop`): `>= 1200 dp`
extension ResponsiveContext on BuildContext {
  /// The active [ShellBand] for the current window width.
  ShellBand get screenBand => ShellBand.of(MediaQuery.sizeOf(this).width);

  /// True below `600 dp` (mobile layout — untouched).
  bool get isMobile => screenBand == ShellBand.phone;

  /// True on `600–1199 dp` (tablet band A or B).
  bool get isTablet => screenBand.isTablet;

  /// True on `600–839 dp` (tablet band A: rail + single fluid column).
  bool get isTabletMedium => screenBand == ShellBand.medium;

  /// True on `840–1199 dp` (tablet band B: rail + two panes).
  bool get isTabletExpanded => screenBand == ShellBand.expanded;

  /// True at `>= 1200 dp` (desktop persistent sidebar + multi-column).
  bool get isDesktop => screenBand == ShellBand.desktop;

  /// True at `>= 600 dp` (any tablet or desktop viewport).
  bool get isWide => screenBand != ShellBand.phone;
}

/// Centralized column-count scaling for grids across viewports.
///
/// Mobile (`< 600 dp`) always preserves the exact mobile column count.
abstract final class ResponsiveGrid {
  /// Column count for dense media grids (Explore feed, Profile Media tab).
  ///
  /// - Mobile (`< 600 dp`): [mobile] (default 3)
  /// - Tablet compact (`600–839 dp`): [tabletMedium] (default 4)
  /// - Tablet expanded (`840–1199 dp`): [tabletExpanded] (default 4)
  /// - Desktop (`>= 1200 dp`): [desktop] (default 5)
  static int mediaColumns(
    double width, {
    int mobile = 3,
    int tabletMedium = 4,
    int tabletExpanded = 4,
    int desktop = 5,
  }) {
    return switch (ShellBand.of(width)) {
      ShellBand.phone => mobile,
      ShellBand.medium => tabletMedium,
      ShellBand.expanded => tabletExpanded,
      ShellBand.desktop => desktop,
    };
  }

  /// Column count for directory/discovery card grids on wide screens.
  ///
  /// - Mobile (`< 600 dp`): [mobile] (default 1)
  /// - Tablet compact (`600–839 dp`): [tabletMedium] (default 2)
  /// - Tablet expanded (`840–1199 dp`): [tabletExpanded] (default 2)
  /// - Desktop (`>= 1200 dp`): [desktop] (default 2)
  static int cardColumns(
    double width, {
    int mobile = 1,
    int tabletMedium = 2,
    int tabletExpanded = 2,
    int desktop = 2,
  }) {
    return switch (ShellBand.of(width)) {
      ShellBand.phone => mobile,
      ShellBand.medium => tabletMedium,
      ShellBand.expanded => tabletExpanded,
      ShellBand.desktop => desktop,
    };
  }
}

/// Switches UI cleanly by [ShellBand] while sharing state/controllers above it.
///
/// Falls back gracefully: if [desktop] is omitted, desktop uses [tablet] (or
/// [mobile]); if [tablet] is omitted, tablet uses [mobile].
class ResponsiveBuilder extends StatelessWidget {
  const ResponsiveBuilder({
    super.key,
    required this.mobile,
    this.tablet,
    this.desktop,
    this.useConstraints = false,
  });

  final WidgetBuilder mobile;
  final WidgetBuilder? tablet;
  final WidgetBuilder? desktop;

  /// When true, classifies using the parent [BoxConstraints.maxWidth] via
  /// [LayoutBuilder] instead of the full window width.
  final bool useConstraints;

  Widget _buildFor(BuildContext context, ShellBand band) {
    return switch (band) {
      ShellBand.phone => mobile(context),
      ShellBand.medium || ShellBand.expanded => (tablet ?? mobile)(context),
      ShellBand.desktop => (desktop ?? tablet ?? mobile)(context),
    };
  }

  @override
  Widget build(BuildContext context) {
    if (useConstraints) {
      return LayoutBuilder(
        builder: (context, constraints) =>
            _buildFor(context, ShellBand.of(constraints.maxWidth)),
      );
    }
    return _buildFor(context, context.screenBand);
  }
}
