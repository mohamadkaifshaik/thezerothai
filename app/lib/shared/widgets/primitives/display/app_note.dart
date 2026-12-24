import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// What an [AppNote] is about.
enum AppNoteTone {
  /// Good to know.
  info,

  /// Something to do before it is too late.
  warning,

  /// Something that cannot be done, or will not work after.
  danger,
}

/// A short note in a tinted box, its icon before it.
class AppNote extends StatelessWidget {
  const AppNote(
    this.text, {
    super.key,
    this.tone = AppNoteTone.info,
    this.icon,
    this.action,
  });

  final String text;
  final AppNoteTone tone;

  /// In place of the picture of its [tone].
  final IconData? icon;

  /// A small button at the end that does something about it.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.appColors;
    final error = theme.colorScheme.error;
    final (fill, ink, icon) = switch (tone) {
      AppNoteTone.info => (
        colors.tealTint,
        colors.accentText,
        Icons.info_outline,
      ),
      AppNoteTone.warning => (
        theme.brightness == Brightness.light
            ? AppPalette.warningSurfaceLight
            : colors.warning.withValues(alpha: .14),
        colors.warning,
        Icons.warning_amber,
      ),
      AppNoteTone.danger => (
        error.withValues(alpha: .1),
        error,
        Icons.warning_amber,
      ),
    };
    // At large text the words need the whole width.
    final below = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          spacing: AppSpacing.sm,
          children: [
            Row(
              crossAxisAlignment: action == null || below
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              spacing: AppSpacing.smd,
              children: [
                Icon(this.icon ?? icon, size: AppIconSize.md, color: ink),
                Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
                if (!below) ?action,
              ],
            ),
            if (below) ?action,
          ],
        ),
      ),
    );
  }
}
