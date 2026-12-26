import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/theme/app_theme.dart';
import '../encryption_copy.dart';

/// That a conversation is encrypted ([kEncryptedNoteText]), with its lock.
class ConversationEncryptionNote extends StatelessWidget {
  const ConversationEncryptionNote({super.key, this.textAlign});

  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs / 2),
          child: ExcludeSemantics(
            child: DzIcon(DzIcons.lock, size: AppIconSize.sm, color: muted),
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
    );
  }
}
