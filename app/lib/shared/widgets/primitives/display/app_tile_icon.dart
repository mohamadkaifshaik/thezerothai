import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';

/// The default tile of a List or a Community, of a fact or a step: a rounded
/// square, quiet teal, and the [icon] in the accent colour. A [destructive]
/// tile is red instead; [fill] and [ink] are for a tile on a tinted row.
/// Decorative: it carries no semantics of its own, the row beside it names
/// the thing.
class AppTileIcon extends StatelessWidget {
  const AppTileIcon({
    super.key,
    required this.icon,
    this.size = AppSpacing.xxl,
    this.destructive = false,
    this.fill,
    this.ink,
  });

  final DzIconData icon;
  final double size;
  final bool destructive;
  final Color? fill;
  final Color? ink;

  /// The glyph colour for [context].
  static Color glyphColor(BuildContext context, {bool destructive = false}) =>
      destructive
      ? Theme.of(context).colorScheme.error
      : context.appColors.accentText;

  @override
  Widget build(BuildContext context) {
    final glyph = ink ?? glyphColor(context, destructive: destructive);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color:
              fill ??
              (destructive
                  ? context.appColors.dangerTint
                  : context.appColors.tealTint),
          borderRadius: BorderRadius.circular(AppRadius.thumb),
        ),
        child: DzIcon(icon, size: AppIconSize.lg, color: glyph),
      ),
    );
  }
}
