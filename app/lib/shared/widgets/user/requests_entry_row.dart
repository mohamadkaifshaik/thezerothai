import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icon_data.dart';
import '../../../core/theme/app_theme.dart';
import '../primitives/display/app_badge.dart';
import '../primitives/display/app_tile_icon.dart';
import '../primitives/layout/app_list_row.dart';

/// The way into a list of requests (to follow, to message, to join): an icon
/// tile, what is asked, how many, and a chevron. One spoken button.
class RequestsEntryRow extends StatelessWidget {
  const RequestsEntryRow({
    super.key,
    required this.icon,
    required this.title,
    required this.count,
    required this.semanticsLabel,
    required this.onTap,
  });

  final DzIconData icon;
  final String title;

  /// The count as shown ("3", "99+").
  final String count;
  final String semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AppListRow(
    title: title,
    compactTitle: true,
    divider: true,
    semanticsLabel: semanticsLabel,
    leading: AppTileIcon(icon: icon, size: AppIconSize.xl),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppTintBadge(label: count, excludeSemantics: true),
        const SizedBox(width: AppSpacing.sm),
        DzIcon(
          DzIcons.chevronRight,
          size: AppIconSize.md,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ],
    ),
    onTap: onTap,
  );
}
