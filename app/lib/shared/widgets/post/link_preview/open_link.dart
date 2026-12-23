import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../primitives/feedback/app_snack.dart';

/// Opens an HTTP(S) link in the external browser (a new tab on web). False
/// when it could not.
Future<bool> launchExternalLink(Uri uri) async {
  try {
    return await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
  } catch (_) {
    return false;
  }
}

/// [launchExternalLink], and says so when the link did not open.
Future<void> openExternalLink(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (await launchExternalLink(uri)) return;
  if (messenger != null && messenger.mounted) {
    messenger.showAppSnack("Couldn't open link.");
  }
}
