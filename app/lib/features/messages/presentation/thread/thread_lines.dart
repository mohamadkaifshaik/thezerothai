import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// A centred pill between the messages of a thread: a day, or what happened in
/// a group ("Ada added Sam").
class ThreadPill extends StatelessWidget {
  const ThreadPill({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.smd,
        AppSpacing.lg,
        2,
      ),
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.smd,
              vertical: AppSpacing.xs,
            ),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                fontSize: AppFontSize.caption,
                height: 18 / AppFontSize.caption,
                fontWeight: AppTypeTokens.weightLabel,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Above the oldest message of a group that is not encrypted: who can read it.
class ThreadPlainNote extends StatelessWidget {
  const ThreadPlainNote({super.key, required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        0,
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
