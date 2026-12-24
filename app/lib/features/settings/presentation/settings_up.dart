import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../domain/settings_categories.dart';

// "Up" for the Settings pages: when there is nothing to pop (a deep link, a
// page opened beside the list, after a resize), a leaf page goes up to its
// category (`/settings?c=<id>`) and a category page to `/settings`.

/// The parent of the Settings page at [path]: the category of a leaf, else
/// `/settings`.
String settingsUpLocation(String path) {
  final category = settingsCategoryOfLeaf(path);
  return category == null
      ? AppRouter.settingsPath
      : settingsCategoryLocation(category);
}

/// Leaves the Settings page at [leafPath]: back where the reader came from,
/// or, with nothing to pop (a typed URL, or a leaf opened with `go` beside the
/// categories), up to [settingsUpLocation].
void leaveSettingsLeaf(BuildContext context, String leafPath) {
  if (ModalRoute.of(context)?.canPop ?? false) {
    unawaited(Navigator.of(context).maybePop());
  } else {
    context.go(settingsUpLocation(leafPath));
  }
}
