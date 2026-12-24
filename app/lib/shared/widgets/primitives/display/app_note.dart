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
  const AppNote(this.text, {super.key, this.tone = AppNoteTone.info});

  final String text;
  final AppNoteTone tone;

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
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: AppSpacing.smd,
          children: [
            Icon(icon, size: AppIconSize.md, color: ink),
            Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
          ],
        ),
      ),
    );
  }
}
