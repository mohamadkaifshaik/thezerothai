import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';

/// What the photo viewer's hold sheet was asked to do.
enum PhotoSheetAction { post, save, share }

/// The sheet a hold on a photo opens (X's phone app): Post Photo, Save Photo
/// and Share, each only where it is allowed. Returns the chosen action, or
/// null when the sheet is dismissed.
///
/// The sheet is dark: its surface and drag handle take the theme found at
/// [context] (the viewer passes one under `appDarkTheme`), and its rows are
/// drawn in `appDarkTheme` either way.
Future<PhotoSheetAction?> showPhotoActionsSheet(
  BuildContext context, {
  required bool canPost,
  required bool canSave,
  required bool canShare,
}) {
  final rows = <(PhotoSheetAction, String, DzIconData)>[
    if (canPost) (PhotoSheetAction.post, 'Post Photo', DzIcons.compose),
    if (canSave) (PhotoSheetAction.save, 'Save Photo', DzIcons.download),
    if (canShare) (PhotoSheetAction.share, 'Share', DzIcons.share),
  ];
  return showModalBottomSheet<PhotoSheetAction>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: appDarkTheme.bottomSheetTheme.backgroundColor,
    builder: (sheetContext) => Theme(
      data: appDarkTheme,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // X's rows: 56 dp apart, the icons further in.
            for (final (action, label, icon) in rows)
              ListTile(
                minTileHeight: AppPhotoPanel.sheetRowHeight,
                contentPadding: const EdgeInsetsDirectional.only(
                  start: AppPhotoPanel.sheetIconInset,
                  end: AppSpacing.md,
                ),
                leading: DzIcon(icon),
                title: Text(label),
                onTap: () => Navigator.of(sheetContext).pop(action),
              ),
          ],
        ),
      ),
    ),
  );
}
