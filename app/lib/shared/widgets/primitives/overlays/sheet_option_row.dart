import 'dart:ui' show SemanticsRole;

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../buttons/app_ink_well.dart';

/// One row of a bottom sheet, the app's one sheet row (the video viewer's
/// design, used by every action sheet): at least 56 dp, a leading icon and
/// a label in the body type, an optional muted [subtitle] under it and an
/// optional [trailing] widget (a radio, a check). Its colours come from the
/// theme, so it is white on the viewers' black sheets and follows the app
/// theme elsewhere.
///
/// With [selected] set the row is one choice of a mutually exclusive group:
/// it is announced as selected or not. A selected row shows its label and a
/// check glyph in the accent text colour (tealText on light, 5.4:1 and up),
/// so selection is never colour alone; a caller's [trailing] replaces the
/// check. With [selected] null it is a plain button. [role] gives the row
/// an ARIA role on the web (the audience picker's rows are `menuItem`s).
class SheetOptionRow extends StatelessWidget {
  const SheetOptionRow({
    super.key,
    this.icon,
    this.leading,
    required this.label,
    required this.onTap,
    this.subtitle,
    this.trailing,
    this.selected,
    this.role,
  }) : assert(
         (icon == null) != (leading == null),
         'Give icon or leading, not both',
       );

  /// The leading glyph; or [leading] for another picture (a ring), drawn at
  /// the same size and colour.
  final DzIconData? icon;
  final Widget? leading;
  final String label;
  final VoidCallback? onTap;

  /// A second line under the label (a setting's value: "On", "Off").
  final String? subtitle;
  final Widget? trailing;
  final bool? selected;
  final SemanticsRole? role;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final enabled = onTap != null;
    final accent = context.appColors.accentText;
    final isSelected = selected == true;
    final tint = enabled ? null : theme.disabledColor;
    final labelColor = enabled && isSelected ? accent : tint;
    final end =
        trailing ??
        (isSelected
            ? ExcludeSemantics(
                child: DzIcon(
                  DzIcons.check,
                  size: AppIconSize.lg,
                  color: accent,
                ),
              )
            : null);
    return Semantics(
      button: true,
      role: role,
      enabled: enabled,
      selected: selected,
      inMutuallyExclusiveGroup: selected == null ? null : true,
      label: subtitle == null ? label : '$label, $subtitle',
      excludeSemantics: true,
      onTap: onTap,
      child: AppInkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: AppPhotoPanel.sheetRowHeight,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                IconTheme.merge(
                  data: IconThemeData(
                    size: AppIconSize.lg,
                    color: enabled && isSelected ? accent : tint,
                  ),
                  child: leading ?? DzIcon(icon!),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          color: labelColor,
                        ),
                      ),
                      if (subtitle != null)
                        Text(
                          subtitle!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: tint ?? theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (end != null) ...[const SizedBox(width: AppSpacing.md), end],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
