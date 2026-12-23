import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';

/// "Cancel this scheduled post?", laid out like X's confirmation: a
/// centred card with a bold title, one muted sentence, a full-width RED filled
/// pill for the destructive answer and an outlined pill under it for the safe
/// one. An alert dialog (announced as one, focus kept inside). Resolves to
/// true for "Cancel post", false for "Keep" or a dismissed dialog.
Future<bool> showCancelScheduledDialog(BuildContext context) =>
    showAppAlertConfirm(
      context,
      title: 'Cancel this scheduled post?',
      message: 'It will not be sent.',
      confirmLabel: 'Cancel post',
      cancelLabel: 'Keep',
      destructive: true,
    );
