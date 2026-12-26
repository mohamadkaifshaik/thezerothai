import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../shell/shell_geometry.dart';

/// Places the floating snack bars of the `Scaffold`s below it on the tablet
/// and desktop layouts (D1): at most
/// [AppSize.dialogMax] wide and centred over [content] (window coordinates),
/// never over the rail. The tablet shell passes its content area, the
/// desktop shell its feed column; [TabletRouteSnackBars] passes the window
/// for full-screen routes.
class TabletSnackBarTheme extends StatelessWidget {
  const TabletSnackBarTheme({
    super.key,
    required this.content,
    required this.child,
  });

  final Rect content;
  final Widget child;

  static ThemeData themeFor(BuildContext context, Rect content) {
    final theme = Theme.of(context);
    final sb = theme.snackBarTheme;
    return theme.copyWith(
      snackBarTheme: SnackBarThemeData(
        backgroundColor: sb.backgroundColor,
        actionTextColor: sb.actionTextColor,
        disabledActionTextColor: sb.disabledActionTextColor,
        contentTextStyle: sb.contentTextStyle,
        elevation: sb.elevation,
        shape: sb.shape,
        behavior: sb.behavior,
        width: null,
        insetPadding: tabletSnackBarInsets(
          window: MediaQuery.sizeOf(context),
          padding: MediaQuery.paddingOf(context),
          content: content,
        ),
        showCloseIcon: sb.showCloseIcon,
        closeIconColor: sb.closeIconColor,
        actionOverflowThreshold: sb.actionOverflowThreshold,
        actionBackgroundColor: sb.actionBackgroundColor,
        disabledActionBackgroundColor: sb.disabledActionBackgroundColor,
        dismissDirection: sb.dismissDirection,
      ),
    );
  }

  @override
  Widget build(BuildContext context) =>
      Theme(data: themeFor(context, content), child: child);
}

/// The snack bars of full-screen routes (the composer, a DM thread: no rail)
/// on the tablet and desktop layouts (>= 600 dp): at most
/// [AppSize.dialogMax] wide, centred on the window. Sits above the router,
/// so it builds the same tree at every width and flag state; on phones the
/// theme is passed on unchanged, and on tablet/desktop a single cached
/// [ThemeData] with `snackBarTheme.width = AppSize.dialogMax` is reused so
/// resizing the window never invalidates [Theme.of] dependents below.
class TabletRouteSnackBars extends StatelessWidget {
  const TabletRouteSnackBars({super.key, required this.child});

  final Widget child;

  static final Expando<ThemeData> _wideThemeCache = Expando<ThemeData>(
    'tabletRouteSnackBarTheme',
  );

  static ThemeData _wideThemeFor(ThemeData base) =>
      _wideThemeCache[base] ??= base.copyWith(
        snackBarTheme: base.snackBarTheme.copyWith(width: AppSize.dialogMax),
      );

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final tablet = ShellBand.of(width) != ShellBand.phone;
    final base = Theme.of(context);
    return Theme(data: tablet ? _wideThemeFor(base) : base, child: child);
  }
}

/// The `insetPadding` that centres a floating snack bar on [content] (window
/// coordinates) at most [AppSize.dialogMax] wide, for a `Scaffold` that spans
/// the [window] with the safe-area [padding] (a floating snack bar adds the
/// left and right insets itself). Top and bottom are Material's defaults.
EdgeInsets tabletSnackBarInsets({
  required Size window,
  required EdgeInsets padding,
  required Rect content,
}) {
  // Material's floating margin is 15 on each side.
  const minSide = 15.0;
  final side = math.max(minSide, (content.width - AppSize.dialogMax) / 2);
  return EdgeInsets.fromLTRB(
    math.max(content.left - padding.left, 0) + side,
    5,
    math.max(window.width - content.right - padding.right, 0) + side,
    10,
  );
}
