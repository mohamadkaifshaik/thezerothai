import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/user/protected_badge.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../domain/community_role.dart';
import 'community_member_actions.dart';

Color communityDirectoryRule(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
    ? AppPalette.notificationDividerLight
    : context.appColors.hairline;

class CommunityDirectoryHeading extends StatelessWidget {
  const CommunityDirectoryHeading(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.brightness == Brightness.light
                ? AppPalette.text2
                : theme.colorScheme.onSurfaceVariant,
            fontSize: AppFontSize.caption,
            height: 15 / 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 2,
          ),
        ),
      ),
    );
  }
}

class CommunityDirectoryMemberRow extends StatelessWidget {
  const CommunityDirectoryMemberRow({
    super.key,
    required this.item,
    required this.role,
    required this.isSelf,
    required this.actions,
    required this.busy,
    required this.onAction,
  });

  final graph.UserListItem item;
  final CommunityRole role;
  final bool isSelf;
  final List<CommunityMemberAction> actions;
  final bool busy;
  final ValueChanged<CommunityMemberAction> onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final light = theme.brightness == Brightness.light;
    final user = item.user;
    const avatarTints = [
      AppPalette.navy,
      AppPalette.communityAvatarBlue,
      AppPalette.avatarPink,
      AppPalette.communityAvatarPurple,
    ];
    final name = user.displayName.isEmpty
        ? '@${user.handle}'
        : user.displayName;
    final verified = verifiedKindOf(
      brand: user.verified,
      subscriber: user.subscriptionVerified,
    );
    final primary = phonePrimaryAction(actions);
    final others = [
      for (final a in actions)
        if (a != primary) a,
    ];
    final label = switch (primary) {
      CommunityMemberAction.ban => 'Ban',
      CommunityMemberAction.unban => 'Unban',
      CommunityMemberAction.makeModerator => 'Make mod',
      CommunityMemberAction.removeModerator => 'Remove mod',
      CommunityMemberAction.remove => 'Remove',
      CommunityMemberAction.makeOwner => 'Make owner',
      null => 'You',
    };
    Future<void> more() async {
      final picked = await showCommunityMemberActionSheet(
        context,
        handle: user.handle,
        actions: others,
      );
      if (picked != null) onAction(picked);
    }

    final roleLabel = switch (role) {
      CommunityRole.owner => 'Admin',
      CommunityRole.moderator => 'Moderator',
      CommunityRole.banned => 'Banned',
      _ => 'Member',
    };
    final outline = light
        ? AppPalette.uiBorderOnLight
        : AppPalette.uiBorderOnDark;
    final control = isSelf || primary != null
        ? OutlinedButton(
            onPressed: busy || primary == null ? null : () => onAction(primary),
            onLongPress: !busy && others.isNotEmpty ? more : null,
            style: OutlinedButton.styleFrom(
              foregroundColor: scheme.onSurface,
              disabledForegroundColor: isSelf
                  ? scheme.onSurface
                  : scheme.onSurfaceVariant,
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 13),
              side: BorderSide(color: outline),
              shape: const StadiumBorder(),
              tapTargetSize: MaterialTapTargetSize.padded,
              textStyle: theme.textTheme.labelLarge?.copyWith(
                fontSize: AppFontSize.small,
                height: 16 / 13,
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
              ),
            ),
            child: Text(label),
          )
        : null;
    final action = others.isNotEmpty
        ? Tooltip(
            message: 'Touch and hold for more actions on @${user.handle}',
            triggerMode: TooltipTriggerMode.manual,
            child: Semantics(
              customSemanticsActions: {
                if (!busy)
                  for (final a in others)
                    CustomSemanticsAction(
                      label: CommunityMemberActionsMenu.label(a),
                    ): () =>
                        onAction(a),
              },
              child: control,
            ),
          )
        : control;
    final identity = Row(
      children: [
        AppAvatar(
          url: user.avatarUrl,
          radius: 22,
          name: name,
          fallbackFontSize: 14,
          fallbackTint: role == CommunityRole.owner
              ? AppPalette.navyDeep
              : role == CommunityRole.banned
              ? AppPalette.mutedOnLight
              : avatarTints[avatarTintIndex(
                  name,
                  tintCount: avatarTints.length,
                )],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // One Wrap child: the name gives way first and the tick
                  // stays on its line; the lock and chip wrap as before.
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: AppFontSize.body,
                            height: 18 / 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                      if (verified != null) ...[
                        const SizedBox(width: 4),
                        VerifiedBadge(
                          kind: verified,
                          nameStyle: theme.textTheme.bodyLarge?.copyWith(
                            fontSize: AppFontSize.body,
                            height: 18 / 15,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (user.isPrivate) const ProtectedBadge(),
                  if (role == CommunityRole.banned)
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: light
                            ? AppPalette.dangerSurfaceLight
                            : scheme.errorContainer,
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        child: Text(
                          'Banned',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: light
                                ? AppPalette.danger
                                : scheme.onErrorContainer,
                            fontSize: AppFontSize.badge,
                            height: 13 / 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              Text(
                '@${user.handle} · $roleLabel',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontSize: AppFontSize.small,
                  height: 16 / 13,
                  letterSpacing: 0,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      child: action == null
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: identity,
            )
          : LayoutBuilder(
              builder: (context, box) {
                if (MediaQuery.textScalerOf(context).scale(1) > 1.5 ||
                    box.maxWidth < 250) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [identity, action],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: identity),
                    const SizedBox(width: 12),
                    action,
                  ],
                );
              },
            ),
    );
  }
}
