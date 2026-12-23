import 'package:material_ui/material_ui.dart';

import '../primitives/overlays/app_alert_confirm.dart';

/// Asks "Cancel your follow request?" before a REQUESTED follow is withdrawn
/// (Unfollow of a REQUESTED target withdraws it; there is no undo, the person can ask again).
/// Returns `true` only if the user chose to cancel.
Future<bool> showCancelFollowRequestDialog(BuildContext context) async {
  return showAppAlertConfirm(
    context,
    title: 'Cancel your follow request?',
    message:
        "They won't see your request anymore. You can send a new one later.",
    confirmLabel: 'Cancel request',
    cancelLabel: 'Keep request',
    destructive: true,
  );
}
