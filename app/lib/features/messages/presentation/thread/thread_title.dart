import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/user/verified_badge.dart';

/// The middle of a thread's header: the avatar, the name and one line under it.
/// With [encrypted] the line has a lock. One button where
/// [onTap] is set (the profile, the group's info).
class ThreadTitle extends StatelessWidget {
  const ThreadTitle({
    super.key,
    required this.name,
    this.avatarUrl = '',
    this.picture,
    required this.line,
    required this.encrypted,
    required this.semanticLabel,
    required this.onTap,
    this.verified,
  });

  final String name;
  final String avatarUrl;

  /// In place of the avatar (a group's faces).
  final Widget? picture;

  /// '' for none.
  final String line;
  final bool encrypted;

  /// Read in place of everything here.
  final String semanticLabel;
  final VoidCallback? onTap;
  final VerifiedKind? verified;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // The name's style, which its verified tick follows.
    final nameStyle = theme.textTheme.titleMedium?.copyWith(
      fontSize: AppFontSize.row,
      height: 21 / AppFontSize.row,
      fontWeight: AppTypeTokens.weightUi,
    );
    final lineStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: AppFontSize.caption,
      height: 18 / AppFontSize.caption,
      color: theme.colorScheme.onSurfaceVariant,
    );
    final verified = this.verified;
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
      child: Row(
        children: [
          picture ??
              AppAvatar(
                url: avatarUrl,
                radius: AppMessagesLayout.headerAvatar(context) / 2,
                name: name,
              ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // The name wraps; the tick after it stays.
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        maxLines: 2,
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
                      DzIcon(
                        DzIcons.lock,
                        size: 13,
                        color: context.appColors.accentText,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          line,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: lineStyle,
                        ),
                      ),
                    ],
                  )
                else if (line.isNotEmpty)
                  Text(
                    line,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: lineStyle,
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
      child: onTap == null ? content : AppInkWell(onTap: onTap, child: content),
    );
  }
}
