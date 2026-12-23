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
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(AppRadius.pill),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Above the oldest message of a thread: who can read the chat.
class ThreadEncryptionNote extends StatelessWidget {
  const ThreadEncryptionNote({
    super.key,
    required this.text,
    this.encrypted = true,
  });

  final String text;

  /// False (a plaintext group): an open lock, without the colour that says it
  /// is safe.
  final bool encrypted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final green = encrypted && theme.brightness == Brightness.light;
    final ink = green
        ? AppFollowRequests.noticeInkLight
        : theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
      child: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 300),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: green
                ? AppFollowRequests.noticeLight
                : theme.colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(AppRadius.field),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Icon(
                  encrypted ? Icons.lock_outline : Icons.lock_open_outlined,
                  size: 14,
                  color: ink,
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: AppFontSize.caption,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
