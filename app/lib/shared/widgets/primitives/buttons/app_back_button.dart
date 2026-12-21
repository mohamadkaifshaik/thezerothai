import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';

/// The compact Back control of a page header that the Dz artboards draw at
/// [AppSize.dzHeaderAction] (44 dp): the button keeps that drawn size, and an
/// [AppTapArea] grows its tap target (and its accessibility node) to the
/// 48 dp minimum, so the header row keeps the design's numbers.
///
/// [icon] is the caller's glyph (a `DzIcon` back arrow, a painted chevron),
/// so the header looks exactly as before. [tooltip] is the semantics label
/// and the long-press hint. Null [onPressed] disables it.
class AppBackButton extends StatelessWidget {
  const AppBackButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip = 'Back',
    this.foregroundColor,
    this.padding = EdgeInsets.zero,
  });

  final Widget icon;
  final VoidCallback? onPressed;
  final String tooltip;
  final Color? foregroundColor;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return AppTapArea(
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          fixedSize: const Size.square(AppSize.dzHeaderAction),
          minimumSize: const Size.square(AppSize.dzHeaderAction),
          padding: padding,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: foregroundColor,
        ),
        icon: icon,
      ),
    );
  }
}
