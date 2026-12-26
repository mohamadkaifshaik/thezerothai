import 'package:material_ui/material_ui.dart';

import '../shell/shell_geometry.dart';

export '../shell/shell_geometry.dart'
    show ShellBand, ShellGeometry, ShellGeometryData;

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
    return _buildFor(context, ShellBand.of(MediaQuery.sizeOf(context).width));
  }
}
