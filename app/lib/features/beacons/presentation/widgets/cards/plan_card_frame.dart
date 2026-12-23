import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/states/app_tap_area.dart';

/// The box of a plan card on a phone: a surface, one border, one corner, the
/// whole of it tappable. The caller names the action for a screen reader.
class PlanCardFrame extends StatelessWidget {
  const PlanCardFrame({super.key, required this.onTap, required this.child});

  final VoidCallback? onTap;
  final Widget child;

  static const EdgeInsets padding = EdgeInsets.all(15);
  static final BorderRadius _radius = BorderRadius.circular(
    AppRadius.cardSmall,
  );

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: Theme.of(context).brightness == Brightness.light
          ? AppPalette.white
          : colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: _radius,
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        onTap: onTap,
        excludeFromSemantics: true,
        borderRadius: _radius,
        child: AppTapAreaHost(child: child),
      ),
    );
  }
}
