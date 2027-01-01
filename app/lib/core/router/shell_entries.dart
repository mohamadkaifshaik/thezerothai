import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../features/creator_insights/domain/creator_insights_feature_flag.dart';
import '../../features/stories/domain/stories_feature_flag.dart';
import '../icons/dz_icon_data.dart';
import '../icons/dz_icons.dart';
import '../feature_flags/feature_flags.dart';
import 'app_router.dart';
import '../feature_flags/shells_feature_flag.dart';

/// The destinations behind the drawer and the rail's More menu: Full Story and
/// the read-only "shells" of wave W8.
enum ShellKind { fullStory, creatorStudio, premium }

/// Which shells exist at all (plan decision F1): a shell outside this set has
/// no entry point and no route. Const so Dart's tree-shaker can eliminate
/// unreachable shell code in release/web builds.
const Set<ShellKind> kVisibleShells = {
  ShellKind.fullStory,
  ShellKind.creatorStudio,
  ShellKind.premium,
};

/// The type of [kShellPushExtra]. Deliberately not JSON-encodable: go_router
/// stores an `extra` it cannot encode as `null` in the browser history entry,
/// so a push restored by web Back / Forward arrives without it (security
/// review M-1).
final class ShellPush {
  const ShellPush._({this.upsell = false});

  /// True for [kUpsellPushExtra]: an in-app "Upgrade" tap, which opens the
  /// Subscriptions dialog even with `shells` off for the caller.
  final bool upsell;
}

/// What [AppRouter.premiumPath] must be pushed with: it is a dialog reachable
/// only by `push` from inside the app. A typed URL, a reload, a cold start or
/// a browser history restore carries no such extra and never shows it.
const kShellPushExtra = ShellPush._();

/// What an in-app Plus upsell ("Upgrade") pushes [AppRouter.premiumPath]
/// with. Like [kShellPushExtra] it only exists for an in-app push, so a typed
/// URL or a restored history entry still never opens the dialog; unlike it,
/// it does not need the `shells` flag.
const kUpsellPushExtra = ShellPush._(upsell: true);

/// One entry point to a shell: a drawer row (under 600 dp) and an item of the
/// rail's More menu (600 dp and up).
class ShellEntry {
  const ShellEntry({
    required this.kind,
    required this.icon,
    required this.label,
    required this.path,
    this.opensAsDialog = false,
  });

  final ShellKind kind;
  final DzIconData icon;
  final String label;
  final String path;

  /// Premium only: the path is pushed as a dialog over the current page
  /// instead of replacing it.
  final bool opensAsDialog;
}

/// Every shell in order: the rail More menu and the phone drawer list the
/// visible ones ([kVisibleShells]) in this order (the drawer after History, before Settings and Privacy). The
/// only place a shell's icon and label are named.
const List<ShellEntry> kShellEntries = [
  ShellEntry(
    kind: ShellKind.fullStory,
    icon: DzIcons.book,
    label: 'Full Story',
    path: AppRouter.fullStoryPath,
  ),
  ShellEntry(
    kind: ShellKind.creatorStudio,
    icon: DzIcons.studio,
    label: 'Creator Studio',
    path: AppRouter.creatorStudioPath,
  ),
  ShellEntry(
    kind: ShellKind.premium,
    // As its row in Settings; the trophy is Rankings'.
    icon: DzIcons.card,
    label: 'Subscriptions',
    path: AppRouter.premiumPath,
    opensAsDialog: true,
  ),
];

/// Whether the shell [kind] is there for someone with [features]: Full Story
/// with `full_story`, the others with `shells`, and Creator Studio with
/// `creator_insights` too, whose numbers it shows.
bool shellEnabled(ShellKind kind, Set<String> features) =>
    kVisibleShells.contains(kind) &&
    switch (kind) {
      ShellKind.fullStory => features.contains(kFeatureFullStory),
      ShellKind.creatorStudio =>
        features.contains(kFeatureShells) ||
            features.contains(kFeatureCreatorInsights),
      ShellKind.premium => features.contains(kFeatureShells),
    };

/// The entries to offer the caller ([shellEnabled]). Rebuilds the caller when
/// a flag changes; 0 RPCs.
List<ShellEntry> shellEntriesFor(BuildContext context) {
  final features = {
    for (final name in const [
      kFeatureShells,
      kFeatureCreatorInsights,
      kFeatureFullStory,
    ])
      if (isFeatureEnabled(context, name)) name,
  };
  return [
    for (final entry in kShellEntries)
      if (shellEnabled(entry.kind, features)) entry,
  ];
}

/// Opens [entry]: `go` to its page, or `push` the dialog for Premium.
void openShellEntry(BuildContext context, ShellEntry entry) {
  if (entry.opensAsDialog) {
    context.push(entry.path, extra: kShellPushExtra);
  } else {
    context.go(entry.path);
  }
}
