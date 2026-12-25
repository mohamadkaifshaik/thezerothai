import 'package:material_ui/material_ui.dart';

import '../../icons/dz_icon.dart';
import '../../icons/dz_icon_data.dart';

/// Where a destination stands: on the phone bar and on every rail ([bar]), on
/// every rail ([rail]), or on the desktop rail with a place in the tablet
/// rail's More menu ([more]). Phones reach the last two through the drawer.
enum AppNavGroup { bar, rail, more }

/// A destination in the app's navigation (Home, Notifications, Profile...),
/// shared by the phone bar and the rails. The list order is the display order.
class AppNavDestination {
  const AppNavDestination({
    required this.icon,
    required this.label,
    this.fillWhenSelected = false,
    this.shortLabel,
    this.barLast = false,
    this.badgeLabel = '',
    this.badgeSemanticLabel,
    this.group = AppNavGroup.bar,
    this.onActivate,
    this.semanticsLabel,
  });

  final DzIconData icon;
  final String label;

  /// Fill [icon] when selected (the house and the bell are solid when active;
  /// the others only change colour).
  final bool fillWhenSelected;

  /// The shorter name under the icon ("Alerts") on the phone bar and the
  /// tablet rail; [label] when null.
  final String? shortLabel;

  /// Stands at the end of the phone bar, whatever its place on the rail.
  final bool barLast;

  /// How many wait (`3`, `99+`): a number on the desktop rail, a dot
  /// elsewhere; empty hides it.
  final String badgeLabel;

  /// Spoken form of the badge (`3 unread`); defaults to [badgeLabel].
  final String? badgeSemanticLabel;
  final AppNavGroup group;

  /// When set, the rail calls this with a context at the item (the anchor of
  /// a menu) instead of selecting it: the More item.
  final void Function(BuildContext anchor)? onActivate;

  /// Spoken form of the label (`More, menu`); defaults to [label].
  final String? semanticsLabel;

  AppNavDestination withBadge(String label, String spoken) => AppNavDestination(
    icon: icon,
    label: this.label,
    fillWhenSelected: fillWhenSelected,
    shortLabel: shortLabel,
    barLast: barLast,
    badgeLabel: label,
    badgeSemanticLabel: spoken,
    group: group,
    onActivate: onActivate,
    semanticsLabel: semanticsLabel,
  );

  /// What a screen reader says: the name and what waits there.
  String spokenAs(String name) =>
      badgeLabel.isEmpty ? name : '$name, ${badgeSemanticLabel ?? badgeLabel}';

  /// The icon at [size] in [color]; the filled look eases in (not under
  /// reduce-motion).
  Widget glyph(
    BuildContext context, {
    required bool selected,
    required double size,
    required Color color,
  }) => DzIcon(
    icon,
    size: size,
    color: color,
    fill: selected && fillWhenSelected ? 1 : 0,
    fillDuration: MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 160),
  );
}
