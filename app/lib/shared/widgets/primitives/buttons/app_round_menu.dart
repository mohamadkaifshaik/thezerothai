import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_tap_area.dart';

/// A "more" menu on the same white disc as an [AppRoundAction], for a page
/// whose actions sit on a drawing. [tooltip] is also its spoken name.
class AppRoundMenu extends StatelessWidget {
  const AppRoundMenu({
    super.key,
    required this.tooltip,
    required this.onSelected,
    required this.itemBuilder,
    this.enabled = true,
  });

  final String tooltip;
  final PopupMenuItemSelected<String> onSelected;
  final PopupMenuItemBuilder<String> itemBuilder;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final light = Theme.of(context).brightness == Brightness.light;
    return AppTapArea(
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const CircleBorder(),
          color: light
              ? AppPalette.white
              : Theme.of(context).colorScheme.surfaceContainerHigh,
          shadows: light ? AppShadows.softRaised : null,
        ),
        child: SizedBox.square(
          dimension: AppHeaderTokens.action,
          child: Semantics(
            button: true,
            label: tooltip,
            child: PopupMenuButton<String>(
              tooltip: tooltip,
              enabled: enabled,
              padding: EdgeInsets.zero,
              iconColor: Theme.of(context).colorScheme.onSurface,
              icon: const Icon(Icons.more_horiz, size: AppIconSize.lg),
              onSelected: onSelected,
              itemBuilder: itemBuilder,
            ),
          ),
        ),
      ),
    );
  }
}
