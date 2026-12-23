import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';

/// The light palette of the phone Settings artboard, with theme colors in
/// dark mode so the screen responds to its own appearance controls.
abstract final class SettingsPhoneStyle {
  static const radius = BorderRadius.all(Radius.circular(AppRadius.card));
  static const rowPadding = EdgeInsets.symmetric(horizontal: 14, vertical: 10);
  static const teal = AppPalette.tealText;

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

class SettingsPhoneIconTile extends StatelessWidget {
  const SettingsPhoneIconTile({
    super.key,
    required this.icon,
    this.destructive = false,
  });

  final IconData icon;
  final bool destructive;

  // These paths use the artboard's 24-unit grid. Other app settings share
  // the same tile and retain their existing icons.
  static final _paths = {
    Icons.person_outline:
        'M12 12a4 4 0 1 0 0-8 4 4 0 0 0 0 8zM4 21a8 8 0 0 1 16 0',
    Icons.alternate_email: 'M16 12a4 4 0 1 1-8 0 4 4 0 0 1 8 0zM16 12v1.5a2.5 2.5 0 0 0 5 0V12a9 9 0 1 0-3.5 7.1',
    Icons.email_outlined: 'M3 5h18v14H3zM3 7l9 6 9-6',
    Icons.block_outlined:
        'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM5.6 18.4L18.4 5.6',
    Icons.volume_off_outlined: 'M11 5L6 9H3v6h3l5 4zM22 9l-6 6M16 9l6 6',
    Icons.forum_outlined: 'M4 4h12v9H8l-4 3zM20 8v11l-4-3H9',
    Icons.place_outlined: 'M12 21s-7-6.2-7-12a7 7 0 0 1 14 0c0 5.8-7 12-7 12zM12 11.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5',
    Icons.done_all: 'M2 13l4 4 8-9M10 17l1 1 9-10',
    Icons.lock_outline: 'M5 11h14v10H5zM8 11V7a4 4 0 0 1 8 0v4',
    Icons.bug_report_outlined: 'M8 9a4 4 0 0 1 8 0v6a4 4 0 0 1-8 0zM4 13h4M16 13h4M5 8l3 2M19 8l-3 2M5 19l3-2M19 19l-3-2',
    Icons.notifications_none:
        'M6 8a6 6 0 0 1 12 0c0 7 3 8 3 8H3s3-1 3-8M10 21a2 2 0 0 0 4 0',
    Icons.dark_mode_outlined: 'M20 15A8 8 0 1 1 9 4a6.5 6.5 0 0 0 11 11z',
    Icons.help_outline: 'M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM9.5 9a2.5 2.5 0 1 1 3.5 2.3c-.6.3-1 .9-1 1.7M12 17h.01',
  };

  @override
  Widget build(BuildContext context) {
    final dark = SettingsPhoneStyle.isDark(context);
    final colors = Theme.of(context).colorScheme;
    final tint = destructive
        ? AppPalette.pearl
        : dark
        ? colors.onPrimaryContainer
        : SettingsPhoneStyle.teal;
    final path = _paths[icon];
    return Container(
      width: 40,
      height: 40,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: destructive
            ? colors.errorContainer
            : dark
            ? colors.primaryContainer
            : AppPalette.drawerTileTeal,
        borderRadius: BorderRadius.circular(AppRadius.thumb),
      ),
      child: icon == Icons.delete_forever_outlined
          ? DzIcon(DzIcons.trash, size: 20, color: tint)
          : path == null
          ? Icon(icon, size: 20, color: tint)
          : DzIcon(
              DzIconData([DzPathShape(path)], cap: StrokeCap.round),
              size: 20,
              color: tint,
            ),
    );
  }
}

/// The visual switch inside a tappable SettingsRow. The row supplies the
/// toggle action, focus target and accessibility state.
class SettingsPhoneSwitch extends StatelessWidget {
  const SettingsPhoneSwitch({
    super.key,
    required this.value,
    required this.enabled,
  });

  final bool value;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = SettingsPhoneStyle.isDark(context);
    final track = value
        ? dark
              ? colors.primary
              : SettingsPhoneStyle.teal
        : SettingsPhoneStyle.muted(context);
    final fill = value
        ? track
        : dark
        ? colors.surfaceContainerHighest
        : AppPalette.lightContainerHigh;
    return SizedBox(
      width: 52,
      height: 44,
      child: Center(
        child: Opacity(
          opacity: enabled ? 1 : .5,
          child: Container(
            width: 50,
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 3),
            alignment: value
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            decoration: BoxDecoration(
              color: fill,
              border: Border.all(color: track, width: 2),
              borderRadius: BorderRadius.circular(AppRadius.pill),
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: value
                    ? (dark ? colors.onPrimary : AppPalette.white)
                    : track,
              ),
              child: const SizedBox.square(dimension: 20),
            ),
          ),
        ),
      ),
    );
  }
}
