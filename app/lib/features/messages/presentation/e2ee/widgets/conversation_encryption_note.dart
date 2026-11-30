import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../widgets/not_encrypted_note.dart';
import '../encryption_copy.dart';

/// The per-conversation note (spec 7.10.1). `encrypted: true` draws a lock and
/// [kEncryptedNoteText] with a "How this works" link (only when [onLearnMore]
/// is set); `encrypted: false` draws the existing [NotEncryptedNote]
/// unchanged. Ordinary text plus a link: it wraps at any text scale and is
/// centred by its parent.
class ConversationEncryptionNote extends StatelessWidget {
  const ConversationEncryptionNote({
    super.key,
    required this.encrypted,
    this.textAlign,
    this.chatBanner = false,
    this.onLearnMore,
  });

  final bool encrypted;
  final bool chatBanner;
  final TextAlign? textAlign;

  /// Opens the explanation panel; null hides the link.
  final VoidCallback? onLearnMore;

  /// Key of the "How this works" link.
  static const learnMoreKey = ValueKey('encryption-note-learn-more');

  @override
  Widget build(BuildContext context) {
    if (!encrypted) return NotEncryptedNote(textAlign: textAlign);
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    if (chatBanner) {
      final light = theme.brightness == Brightness.light;
      return Container(
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: light
              ? AppFollowRequests.noticeLight
              : theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          kEncryptedNoteText,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            fontSize: 12,
            color: light ? AppFollowRequests.noticeInkLight : muted,
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs / 2),
              child: ExcludeSemantics(
                child: Icon(
                  Icons.lock_outline,
                  size: AppIconSize.sm,
                  color: muted,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.xs),
            Flexible(
              child: Text(
                kEncryptedNoteText,
                textAlign: textAlign,
                style: theme.textTheme.bodySmall?.copyWith(color: muted),
              ),
            ),
          ],
        ),
        if (onLearnMore != null)
          TextButton(
            key: learnMoreKey,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, AppSpacing.minTapTarget),
              textStyle: theme.textTheme.bodySmall,
            ),
            onPressed: onLearnMore,
            child: const Text(kEncryptionHowItWorksLabel),
          ),
      ],
    );
  }
}
