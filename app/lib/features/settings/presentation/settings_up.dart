import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/widgets/shell/shell_geometry.dart';
import '../domain/settings_categories.dart';

// "Up" for the Settings pages on the tablet layout (600-1199dp). When
// `canPop()` is false (deep link or after a resize), up does `go(parentPath)`.
//
// A leaf page goes up to its category (`/settings?c=<id>`), a category page
// to `/settings`. Off the tablet layout nothing changes: no extra button,
// and the leaves' own exits keep going to `/settings`.

/// Whether [context] is inside the tablet shell's panes.
bool _onTabletLayout(BuildContext context) =>
    ShellGeometry.maybeOf(context)?.tablet ?? false;

/// The parent of the Settings page at [path]: the category of a leaf, else
/// `/settings`.
String settingsUpLocation(String path) {
  final category = settingsCategoryOfLeaf(path);
  return category == null
      ? AppRouter.settingsPath
      : settingsCategoryLocation(category);
}

/// Where the leaf at [leafPath] goes when it closes with nothing to pop
/// (Cancel, or after saving): its category on the tablet layout,
/// `/settings` everywhere else (as before).
String settingsLeafExitLocation(BuildContext context, String leafPath) =>
    _onTabletLayout(context)
    ? settingsUpLocation(leafPath)
    : AppRouter.settingsPath;

/// Leaves the Settings page at [leafPath]: back where the reader came from,
/// or, with nothing to pop (a typed URL, or a leaf opened with `go` beside the
/// categories), up to [settingsLeafExitLocation].
void leaveSettingsLeaf(BuildContext context, String leafPath) {
  if (ModalRoute.of(context)?.canPop ?? false) {
    unawaited(Navigator.of(context).maybePop());
  } else {
    context.go(settingsLeafExitLocation(context, leafPath));
  }
}
