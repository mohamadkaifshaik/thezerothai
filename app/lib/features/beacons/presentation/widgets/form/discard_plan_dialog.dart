import 'package:material_ui/material_ui.dart';

import '../../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';

/// Asks before a plan form is closed with edits in it. True to discard.
/// Dismissing the dialog counts as "Keep editing".
Future<bool> confirmDiscardPlan(
  BuildContext context, {
  required String title,
  required String body,
}) async {
  return showAppAlertConfirm(
    context,
    title: title,
    message: body,
    confirmLabel: 'Discard',
    cancelLabel: 'Keep editing',
    destructive: true,
  );
}
