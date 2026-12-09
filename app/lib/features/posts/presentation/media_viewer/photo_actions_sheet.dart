import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/primitives/overlays/sheet_option_row.dart';

/// What the photo viewer's hold sheet was asked to do.
enum PhotoSheetAction { post, save, share }

/// The sheet a hold on a photo opens (X's phone app): Post Photo, Save Photo
/// and Share, each only where it is allowed. Returns the chosen action, or
/// null when the sheet is dismissed.
///
/// The app's sheet and rows ([SheetOptionRow]) in the theme found at
/// [context]: the viewer passes one under `appViewerTheme`, so the sheet is
/// the viewers' black, as the video viewer's More sheet.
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
  return showAppSheet<PhotoSheetAction>(
    context: context,
    semanticLabel: 'Photo options',
    material: const MaterialSheetOptions(
      showDragHandle: true,
      useSafeArea: true,
    ),
    builder: (sheetContext) => SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (action, label, icon) in rows)
            SheetOptionRow(
              leading: DzIcon(icon),
              label: label,
              onTap: () => Navigator.of(sheetContext).pop(action),
            ),
        ],
      ),
    ),
  );
}
