import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_focus_edge.dart';

/// One choice of a [ViewerMenu]; [state] stands after the label ("On").
typedef ViewerMenuEntry = ({
  String label,
  Widget icon,
  String? state,
  VoidCallback onTap,
});

/// The photo and video viewers' "More options": X's round grey ⋮ button with
/// a near-black menu dropping below it, no border and regular-weight labels.
class ViewerMenu extends StatelessWidget {
  const ViewerMenu({super.key, required this.entries});

  final List<ViewerMenuEntry> entries;

  @override
  Widget build(BuildContext context) {
    final dark = appViewerTheme;
    return Theme(
      // This menu only: the app's other menus keep their navy and border.
      data: dark.copyWith(
        popupMenuTheme: dark.popupMenuTheme.copyWith(
          color: AppPhotoPanel.menu,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.field),
          ),
          position: PopupMenuPosition.under,
          labelTextStyle: WidgetStatePropertyAll(
            dark.textTheme.bodyLarge?.copyWith(
              fontWeight: AppTypeTokens.weightBody,
              color: AppColors.onPhotoBackground,
            ),
          ),
        ),
      ),
      // The chosen entry brings its own action, so the menu runs what was
      // shown even if the entries changed while it was open.
      child: PopupMenuButton<VoidCallback>(
        tooltip: 'More options',
        onSelected: (run) => run(),
        // The circle is 44 dp from its minimum size either way; with no
        // padding the menu hangs from the 48 dp tap box's bottom, and the
        // offset lifts it to the circle's (X: flush under the button).
        padding: EdgeInsets.zero,
        offset: const Offset(
          0,
          -(AppSpacing.minTapTarget - AppPostsLayout.photoButton) / 2,
        ),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppPostsLayout.photoButton),
          backgroundColor: AppPhotoPanel.pill,
          foregroundColor: AppColors.onPhotoBackground,
        ),
        icon: const DzIcon(
          DzIcons.moreVertical,
          color: AppColors.onPhotoBackground,
        ),
        itemBuilder: (_) => [
          for (final entry in entries)
            PopupMenuItem<VoidCallback>(
              value: entry.onTap,
              child: AppFocusEdge(
                outset: AppFocusEdge.menuEntry,
                child: Row(
                  children: [
                    entry.icon,
                    const SizedBox(width: AppSpacing.smd),
                    Flexible(child: Text(entry.label)),
                    if (entry.state case final state?) ...[
                      const SizedBox(width: AppSpacing.md),
                      Text(
                        state,
                        style: dark.textTheme.bodyMedium?.copyWith(
                          fontWeight: AppTypeTokens.weightUi,
                          color: AppPhotoPanel.accent,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
