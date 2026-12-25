import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../feedback/app_spinner.dart';

/// The one icon button: 44 dp with a 22 dp glyph and nothing behind it, inside
/// a 48 dp tap area. [AppIconButton.dz] takes a Dz glyph instead of a Material
/// one. A [tooltip] is required: it is the spoken name and the long-press
/// hint. A null [onPressed] dims it.
///
/// [onCover] puts it on a disc of the page's colour, for a drawing or a photo
/// behind it; [overMedia] is the 48 dp one of the photo and video viewers.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required IconData this.icon,
    required this.tooltip,
    required this.onPressed,
    this.onCover = false,
    this.overMedia = false,
    this.color,
    this.busy = false,
  }) : dzIcon = null,
       outlined = false,
       glyphSize = overMedia ? AppIconSize.lg : iconSize,
       dimension = overMedia ? AppSpacing.minTapTarget : size;

  const AppIconButton.dz({
    super.key,
    required DzIconData icon,
    required this.tooltip,
    required this.onPressed,
    this.onCover = false,
    this.outlined = false,
    this.color,
    this.glyphSize = iconSize,
    this.dimension = size,
    this.busy = false,
  }) : dzIcon = icon,
       icon = null,
       overMedia = false;

  final IconData? icon;
  final DzIconData? dzIcon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool onCover;

  /// With a line around it: a button that stands alone (fewer, more).
  final bool outlined;
  final bool overMedia;
  final double glyphSize;

  /// Its side; the taps have 48 whatever it is.
  final double dimension;

  /// The glyph's colour when it is not the theme's (red for Delete, white on
  /// a photo).
  final Color? color;

  /// Shows a spinner in place of the glyph and ignores taps.
  final bool busy;

  static const double size = 44;
  static const double iconSize = 22;

  Color _outline(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
      ? AppPalette.uiBorderOnDark
      : AppPalette.uiBorderOnLight;

  @override
  Widget build(BuildContext context) {
    final box = Size.square(dimension);
    return AppTapArea(
      child: IconButton(
        icon: busy
            ? const AppSpinner()
            : dzIcon == null
            ? Icon(icon, size: glyphSize)
            : DzIcon(dzIcon!, size: glyphSize),
        tooltip: tooltip,
        onPressed: busy ? null : onPressed,
        style: IconButton.styleFrom(
          minimumSize: box,
          fixedSize: box,
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: const CircleBorder(),
          side: outlined ? BorderSide(color: _outline(context)) : null,
          backgroundColor: onCover
              ? Theme.of(context).colorScheme.surface
              : null,
          foregroundColor: color ?? Theme.of(context).colorScheme.onSurface,
          disabledForegroundColor: context.appColors.disabledPillLabel,
        ),
      ),
    );
  }
}
