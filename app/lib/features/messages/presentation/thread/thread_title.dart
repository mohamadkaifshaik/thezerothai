import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/user/verified_badge.dart';

/// The middle of a thread's header: the avatar, the name and one line under it.
/// With [encrypted] the line has a lock and the accent. One button where
/// [onTap] is set (the profile, the group's info).
class ThreadTitle extends StatelessWidget {
  const ThreadTitle({
    super.key,
    required this.name,
    required this.avatarUrl,
    required this.line,
    required this.encrypted,
    required this.semanticLabel,
    required this.onTap,
    this.verified,
    this.avatarTint,
  });

  final String name;
  final String avatarUrl;

  /// '' for none.
  final String line;
  final bool encrypted;

  /// Read in place of everything here.
  final String semanticLabel;
  final VoidCallback? onTap;
  final VerifiedKind? verified;

  /// The colour behind the initials, else the theme's.
  final Color? avatarTint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The name's style, which its verified tick follows.
    final nameStyle = encrypted
        ? theme.textTheme.titleMedium?.copyWith(
            fontSize: AppFontSize.row,
            fontWeight: FontWeight.w700,
          )
        : theme.textTheme.titleMedium;
    final verified = this.verified;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
      child: Row(
        children: [
          AppAvatar(
            url: avatarUrl,
            radius: encrypted ? 20 : AppMessagesLayout.headerAvatar / 2,
            fallbackTint:
                avatarTint ??
                (encrypted ? AppPalette.communityAvatarBlue : null),
            fallbackFontSize: encrypted ? 14 : null,
            name: name,
          ),
          SizedBox(width: encrypted ? 8 : AppSpacing.smd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // The name gives way first; the tick after it stays.
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: nameStyle,
                      ),
                    ),
                    if (verified != null) ...[
                      const SizedBox(width: AppSpacing.xs),
                      VerifiedBadge(kind: verified, nameStyle: nameStyle),
                    ],
                  ],
                ),
                if (encrypted)
                  Row(
                    children: [
                      Icon(
                        Icons.lock_outline,
                        size: 12,
                        color: context.appColors.accentText,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          line,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontSize: AppFontSize.caption,
                            fontWeight: FontWeight.w600,
                            color: context.appColors.accentText,
                          ),
                        ),
                      ),
                    ],
                  )
                else if (line.isNotEmpty)
                  Text(
                    line,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
    return Semantics(
      button: onTap != null,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}
