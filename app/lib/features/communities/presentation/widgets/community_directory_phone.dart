import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_badge.dart';
import '../../../../shared/widgets/user/person_row.dart';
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
    final user = item.user;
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
    final control = isSelf || primary != null
        ? AppPillButton(
            label: label,
            variant: AppButtonVariant.outline,
            compact: true,
            onLongPress: !busy && others.isNotEmpty ? more : null,
            onPressed: busy || primary == null ? null : () => onAction(primary),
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
    return PersonRow(
      name: name,
      avatarUrl: user.avatarUrl,
      detail: '@${user.handle} · $roleLabel',
      verified: verified,
      isPrivate: user.isPrivate,
      badge: role == CommunityRole.banned
          ? const AppTintBadge(label: 'Banned', tone: AppTintTone.danger)
          : null,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xs,
        vertical: AppSpacing.sm,
      ),
      trailing: action,
    );
  }
}
