import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/theme/app_theme.dart';

/// What an [AppNote] is about.
enum AppNoteTone {
  /// Good to know.
  info,

  /// Something to do before it is too late.
  warning,

  /// Something that cannot be done, or will not work after.
  danger;

  /// The tint it stands on and the ink on it.
  (Color fill, Color ink) colors(BuildContext context) {
    final colors = context.appColors;
    return switch (this) {
      info => (colors.tealTint, colors.accentText),
      warning => (colors.warningTint, colors.warning),
      danger => (colors.dangerTint, Theme.of(context).colorScheme.error),
    };
  }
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
  final DzIconData? icon;

  /// A small button at the end that does something about it.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (fill, ink) = tone.colors(context);
    final icon = tone == AppNoteTone.info ? DzIcons.info : DzIcons.warning;
    // At large text the words need the whole width.
    final below = MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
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
                DzIcon(this.icon ?? icon, size: AppIconSize.md, color: ink),
                Expanded(
                  child: Text(
                    text,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: context.appColors.text2,
                    ),
                  ),
                ),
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
