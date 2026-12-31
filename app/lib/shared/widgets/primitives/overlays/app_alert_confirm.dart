import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'app_dialog.dart';

/// Asks a yes or no question: [title], an optional [message], and two
/// buttons. True only when confirmed; closing it any other way is a no.
///
/// Say with [destructive] that the answer loses something (Discard, Delete,
/// Leave, Remove): the confirm button is red and the cancel button takes the
/// focus, so Enter never does it.
///
/// It is an [AppConfirmDialog] at the alert width ([AppSize.alertDialogMax]).
Future<bool> showAppAlertConfirm(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  String cancelLabel = 'Cancel',
  bool destructive = false,
}) async {
  final confirmed = await showAppDialog<bool>(
    context: context,
    destructive: destructive,
    maxWidth: AppSize.alertDialogMax,
    builder: (_) => AppConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
    ),
  );
  return confirmed ?? false;
}

/// Asks before a form drops what was written in it: Discard or Keep editing.
Future<bool> showAppDiscardConfirm(
  BuildContext context, {
  String title = 'Discard your changes?',
  required String message,
}) => showAppAlertConfirm(
  context,
  title: title,
  message: message,
  confirmLabel: 'Discard',
  cancelLabel: 'Keep editing',
  destructive: true,
);
