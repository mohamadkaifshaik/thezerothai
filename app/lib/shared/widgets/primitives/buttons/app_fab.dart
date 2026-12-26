import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/theme/app_theme.dart';
import 'app_focus_ring.dart';

/// The phone's floating button: a 56 dp teal circle with a navy glyph. The
/// shell places it above the bar.
class AppFab extends StatelessWidget {
  const AppFab({
    super.key,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
  });

  final String tooltip;
  final DzIconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return AppFocusRing(
      child: DecoratedBox(
        decoration: const ShapeDecoration(
          shape: CircleBorder(),
          shadows: AppShadows.fab,
        ),
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          style: IconButton.styleFrom(
            fixedSize: const Size.square(AppSize.fab),
            minimumSize: const Size.square(AppSize.fab),
            padding: EdgeInsets.zero,
            shape: const CircleBorder(),
            backgroundColor: colors.primaryFill,
            foregroundColor: colors.primaryFillLabel,
          ),
          icon: DzIcon(icon, size: 25, strokeWidth: 2.2),
        ),
      ),
    );
  }
}
