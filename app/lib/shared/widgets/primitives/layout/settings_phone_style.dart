import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// The colours of the phone pages of Settings that still have a look of their
/// own (data usage, download and delete account).
abstract final class SettingsPhoneStyle {
  static const radius = BorderRadius.all(Radius.circular(AppRadius.card));

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color background(BuildContext context) => isDark(context)
      ? Theme.of(context).scaffoldBackgroundColor
      : AppPalette.pearl;

  static Color card(BuildContext context) => isDark(context)
      ? Theme.of(context).colorScheme.surfaceContainer
      : AppPalette.white;

  static Color ink(BuildContext context) => isDark(context)
      ? Theme.of(context).colorScheme.onSurface
      : AppPalette.navy;

  static Color muted(BuildContext context) => isDark(context)
      ? Theme.of(context).colorScheme.onSurfaceVariant
      : AppPalette.mutedOnLight;

  static TextStyle title(BuildContext context, {Color? color}) => TextStyle(
    fontFamily: AppFonts.body,
    fontSize: AppFontSize.row,
    height: 19 / 16,
    fontWeight: FontWeight.w700,
    color: color ?? ink(context),
  );

  static TextStyle subtitle(BuildContext context) => TextStyle(
    fontFamily: AppFonts.body,
    fontSize: AppFontSize.label,
    height: 19 / 14,
    color: muted(context),
  );
}
