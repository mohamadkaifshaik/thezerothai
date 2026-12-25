import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// The default tile of a List or a Community and the leading tile of a
/// settings row: a rounded square, quiet teal, and the [icon] in the accent
/// colour. A [destructive] tile is red instead.
/// Decorative: it carries no semantics of its own, the row beside it names
/// the thing.
class AppTileIcon extends StatelessWidget {
  const AppTileIcon({
    super.key,
    required this.icon,
    this.size = AppSpacing.xxl,
    this.destructive = false,
  });

  final IconData icon;
  final double size;
  final bool destructive;

  /// The glyph colour for [context].
  static Color glyphColor(BuildContext context, {bool destructive = false}) =>
      destructive
      ? Theme.of(context).colorScheme.error
      : context.appColors.accentText;

  @override
  Widget build(BuildContext context) {
    final glyph = glyphColor(context, destructive: destructive);
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: destructive
              ? context.appColors.dangerTint
              : context.appColors.tealTint,
          borderRadius: BorderRadius.circular(AppRadius.thumb),
        ),
        child: Icon(icon, size: AppIconSize.lg, color: glyph),
      ),
    );
  }
}
