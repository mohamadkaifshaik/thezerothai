import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icon.dart';

import 'package:material_ui/material_ui.dart';

/// An icon on a filled circle, the shape of an avatar for something that is
/// not a person (a group with no photo, a banner's subject). Decorative.
class AppIconDisc extends StatelessWidget {
  const AppIconDisc({
    super.key,
    required this.icon,
    required this.size,
    this.iconSize,
    this.fill,
    this.ink,
  });

  final DzIconData icon;

  /// The diameter.
  final double size;

  /// Half of [size] when null.
  final double? iconSize;

  /// The theme's primary container pair when null.
  final Color? fill;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill ?? colors.primaryContainer,
      ),
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: DzIcon(
            icon,
            size: iconSize ?? size / 2,
            color: ink ?? colors.onPrimaryContainer,
          ),
        ),
      ),
    );
  }
}
