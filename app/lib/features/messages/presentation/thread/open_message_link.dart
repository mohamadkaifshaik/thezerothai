import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/post/card/post_card_link_preview.dart'
    show launchPostLink;

/// Opens a link of a message in the browser, and says when it can't.
Future<void> openMessageLink(BuildContext context, Uri uri) async {
  final messenger = ScaffoldMessenger.of(context);
  if (!await launchPostLink(uri)) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text("Couldn't open link.")));
  }
}
