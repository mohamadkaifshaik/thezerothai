import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/widgets/states/app_tap_area.dart';
import 'app_focus_ring.dart';
import 'app_icon_button.dart';

/// The menu of a page: three dots on the box of an [AppIconButton], on a disc
/// [onCover]. [tooltip] is also its spoken name.
class AppMoreButton<T> extends StatelessWidget {
  const AppMoreButton({
    super.key,
    required this.tooltip,
    required this.onSelected,
    required this.itemBuilder,
    this.enabled = true,
    this.onCover = false,
    this.muted = false,
  });

  final String tooltip;
  final PopupMenuItemSelected<T> onSelected;
  final PopupMenuItemBuilder<T> itemBuilder;
  final bool enabled;
  final bool onCover;

  /// At the end of a row it belongs to: quieter than the page's own.
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return AppTapArea(
      child: AppFocusRing(
        onPicture: onCover,
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: const CircleBorder(),
            color: onCover ? colors.surface : null,
          ),
          child: SizedBox.square(
            dimension: AppIconButton.size,
            child: Semantics(
              button: true,
              label: tooltip,
              child: PopupMenuButton<T>(
                tooltip: tooltip,
                enabled: enabled,
                padding: EdgeInsets.zero,
                iconColor: muted ? colors.onSurfaceVariant : colors.onSurface,
                icon: const DzIcon(DzIcons.more, size: AppIconButton.iconSize),
                onSelected: onSelected,
                itemBuilder: itemBuilder,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
