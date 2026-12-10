import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../feature_flags/feature_flags.dart';
import 'app_router.dart';
import '../feature_flags/shells_feature_flag.dart';

/// The read-only "shell" destinations of wave W8: placeholders for features
/// that need a future approved ADR (payments, ads, calls).
enum ShellKind { creatorStudio, premium, advertise, calls }

/// Which shells exist at all (plan decision F1): a shell outside this set has
/// no entry point and no route. A code decision, not a ramp decision; changing
/// it is a one-line PR. Not `final` only so tests can change it (reset it in
/// a `tearDown`); production code never assigns it.
///
/// Calls and Advertise are left out until those features exist (owner
/// decision Q2, PRODUCTION_ROADMAP.md): their pages only say "not yet".
Set<ShellKind> kVisibleShells = Set.unmodifiable({
  ShellKind.creatorStudio,
  ShellKind.premium,
});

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
  final IconData icon;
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
    kind: ShellKind.creatorStudio,
    icon: Icons.insights_outlined,
    label: 'Creator Studio',
    path: AppRouter.creatorStudioPath,
  ),
  ShellEntry(
    kind: ShellKind.premium,
    icon: Icons.workspace_premium_outlined,
    label: 'Subscriptions',
    path: AppRouter.premiumPath,
    opensAsDialog: true,
  ),
  ShellEntry(
    kind: ShellKind.advertise,
    icon: Icons.campaign_outlined,
    label: 'Advertise',
    path: AppRouter.advertisePath,
  ),
  ShellEntry(
    kind: ShellKind.calls,
    icon: Icons.call_outlined,
    label: 'Calls',
    path: AppRouter.callsPath,
  ),
];

/// The entries to offer the caller: the visible shells ([kVisibleShells]),
/// only when `shells` is on. Empty otherwise. Rebuilds the caller when a
/// flag changes; 0 RPCs.
List<ShellEntry> shellEntriesFor(BuildContext context) {
  final shells = isFeatureEnabled(context, kFeatureShells);
  if (!shells) return const [];
  return [
    for (final entry in kShellEntries)
      if (kVisibleShells.contains(entry.kind)) entry,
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
