import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// A calm, bordered panel (dz.css `.box`): [child] on white (light) or the
/// card navy (dark) with a hairline border. Purely presentational (no data, no
/// state). For the shadowed gradient card use `AppCard`.
class AppSurface extends StatelessWidget {
  const AppSurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.margin = EdgeInsets.zero,
    this.radius = AppRadius.card,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        border: Border.all(color: context.appColors.hairline),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: child,
    );
  }
}
