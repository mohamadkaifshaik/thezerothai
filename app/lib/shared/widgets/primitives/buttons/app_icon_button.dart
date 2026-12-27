import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import '../feedback/app_spinner.dart';
import 'app_focus_ring.dart';

/// The one icon button: 44 dp with a 22 dp glyph and nothing behind it, inside
/// a 48 dp tap area. A [tooltip] is required: it is the spoken name and the
/// long-press hint. A null [onPressed] dims it.
///
/// [onCover] puts it on a disc of the page's colour, for a drawing or a photo
/// behind it; [overMedia] is the 48 dp one of the photo and video viewers.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.onCover = false,
    this.overMedia = false,
    this.outlined = false,
    this.color,
    this.background,
    this.fill = 0,
    double? glyphSize,
    double? dimension,
    this.busy = false,
  }) : glyphSize = glyphSize ?? (overMedia ? AppIconSize.lg : iconSize),
       dimension = dimension ?? (overMedia ? AppSpacing.minTapTarget : size);

  final DzIconData icon;

  /// 1 fills the glyph: what it does is on (saved).
  final double fill;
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

  /// A disc of this colour behind it: a button that stands on a picture or a
  /// video by itself.
  final Color? background;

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
      child: AppFocusRing(
        onPicture: onCover || background != null,
        child: IconButton(
          icon: busy
              ? const AppSpinner()
              : DzIcon(icon, size: glyphSize, fill: fill),
          tooltip: tooltip,
          onPressed: busy ? null : onPressed,
          style: IconButton.styleFrom(
            minimumSize: box,
            fixedSize: box,
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: const CircleBorder(),
            side: outlined ? BorderSide(color: _outline(context)) : null,
            backgroundColor:
                background ??
                (onCover ? Theme.of(context).colorScheme.surface : null),
            disabledBackgroundColor: background,
            foregroundColor: color ?? Theme.of(context).colorScheme.onSurface,
            disabledForegroundColor: context.appColors.disabledPillLabel,
          ),
        ),
      ),
    );
  }
}
