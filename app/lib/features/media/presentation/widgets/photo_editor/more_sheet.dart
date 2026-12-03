import 'package:material_ui/material_ui.dart';

import '../../../../../shared/widgets/primitives/app_sheet.dart';
import 'editor_chrome.dart';

/// The items of X's More sheet, in its order.
enum MoreAction {
  redact('Redact', Icons.visibility_off_outlined),
  enhance('Enhance Image', Icons.auto_awesome),
  filters('Show all filters', Icons.tune),
  altText('Write alt text', Icons.closed_caption_outlined),
  addPhoto('Add photo', Icons.add_photo_alternate_outlined),
  collage('Collage', Icons.grid_view),
  saveToGallery('Save to gallery', Icons.download_for_offline_outlined);

  const MoreAction(this.label, this.icon);

  final String label;
  final IconData icon;
}

/// X's More sheet: a black sheet with a drag handle listing [MoreAction]s
/// (`Save to gallery` only when [canSaveToGallery], under a divider). On the
/// tablet and desktop layouts it is a dialog, through `showAppSheet`.
/// Returns the item chosen, or null when dismissed.
Future<MoreAction?> showMoreSheet(
  BuildContext context, {
  required bool canSaveToGallery,
}) => showAppSheet<MoreAction>(
  context: context,
  semanticLabel: 'More',
  material: const MaterialSheetOptions(
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: EditorColors.background,
  ),
  tabletDialogMaxWidth: 400,
  builder: (context) => _MoreSheet(canSaveToGallery: canSaveToGallery),
);

/// The rows. A second tap while the sheet slides away reaches nothing: the
/// route ignores pointers once it is popping.
class _MoreSheet extends StatelessWidget {
  const _MoreSheet({required this.canSaveToGallery});

  final bool canSaveToGallery;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (final action in MoreAction.values)
        if (action != MoreAction.saveToGallery) _row(context, action),
      if (canSaveToGallery) ...[
        const Divider(height: 1, thickness: 1, color: EditorColors.button),
        _row(context, MoreAction.saveToGallery),
      ],
    ];
    return ColoredBox(
      color: EditorColors.background,
      child: SafeArea(
        top: false,
        // Scrolls on a short (landscape) phone and at a large text scale.
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context, MoreAction action) => Semantics(
    button: true,
    label: action.label,
    excludeSemantics: true,
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => Navigator.of(context).pop(action),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            child: Row(
              children: [
                Icon(action.icon, color: EditorColors.onButton, size: 26),
                const SizedBox(width: 24),
                Expanded(
                  child: Text(
                    action.label,
                    style: const TextStyle(
                      color: EditorColors.onButton,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
