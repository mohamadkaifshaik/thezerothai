import 'package:material_ui/material_ui.dart';

import '../primitives/overlays/app_dialog.dart';

/// Asks "Cancel your follow request?" before a REQUESTED follow is withdrawn
/// (Unfollow of a REQUESTED target withdraws it; there is no undo, the person can ask again).
/// Returns `true` only if the user chose to cancel.
Future<bool> showCancelFollowRequestDialog(BuildContext context) async {
  final confirmed = await showAppMaterialDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Cancel your follow request?'),
      content: const Text(
        "They won't see your request anymore. You can send a new one later.",
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Keep request'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Cancel request'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
