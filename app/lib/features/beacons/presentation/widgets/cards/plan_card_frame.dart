import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/states/app_tap_area.dart';
import '../../../../../shared/widgets/primitives/buttons/app_ink_well.dart';

/// The box of a plan card on a phone: a surface, one border, one corner, the
/// whole of it tappable. The caller names the action for a screen reader.
class PlanCardFrame extends StatelessWidget {
  const PlanCardFrame({
    super.key,
    required this.onTap,
    required this.child,
    this.radius = AppRadius.card,
  });

  final VoidCallback? onTap;
  final Widget child;
  final double radius;

  static const EdgeInsets padding = EdgeInsets.all(15);

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(this.radius);
    return Material(
      color: Theme.of(context).brightness == Brightness.light
          ? AppPalette.white
          : colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: radius,
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: AppInkWell(
        onTap: onTap,
        excludeFromSemantics: true,
        borderRadius: radius,
        child: AppTapAreaHost(child: child),
      ),
    );
  }
}
