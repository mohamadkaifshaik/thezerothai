import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_focus_ring.dart';
import '../../domain/message_controls.dart';

/// The disappearing-messages chooser: the timers, the current one checked.
/// Pops the chosen timer in seconds. Shared by one-to-one and group chats.
class MessageTimerSheet extends StatelessWidget {
  const MessageTimerSheet({
    super.key,
    required this.current,
    this.note =
        'New messages in this chat disappear after the time you '
        'choose. Messages already sent keep their own timer.',
    this.more = false,
  });

  final int current;

  /// With [kMoreTimerChoices]. The shortest can end before a message is read,
  /// so the sheet says when they start.
  final bool more;

  /// The line under the title.
  final String note;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.md,
                AppSpacing.lg,
                AppSpacing.xs,
              ),
              child: Text(
                kMessageTimerTitle,
                style: theme.textTheme.titleMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Text(
                more ? '$note $kMessageTimerStarts' : note,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final ttl in messageTimerChoices(current: current, more: more))
              AppFocusRing(
                onPicture: true,
                radius: 0,
                child: ListTile(
                  key: ValueKey('message-timer-$ttl'),
                  title: Text(messageTimerLabel(ttl)),
                  trailing: ttl == current ? const DzIcon(DzIcons.check) : null,
                  selected: ttl == current,
                  onTap: () => Navigator.of(context).pop(ttl),
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}
