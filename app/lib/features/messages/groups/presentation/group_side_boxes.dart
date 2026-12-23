import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import 'group_copy.dart';

/// How many members the side box lists before "Group info" takes over.
const kGroupSideMembersShown = 8;

/// A group's boxes in the desktop shell's side column (roadmap P1-8), as a
/// one-to-one chat lends its peer's card: the group's name, its size and
/// whether it is encrypted, the first members (admins marked, you named
/// "You") and the way to the group's info page. Built over the thread the
/// screen already loaded; it fetches nothing.
class GroupSideBoxes extends StatelessWidget {
  const GroupSideBoxes({
    super.key,
    required this.group,
    required this.encrypted,
    required this.ownUserId,
    required this.onOpenInfo,
  });

  final pb.Group group;
  final bool encrypted;
  final String ownUserId;
  final VoidCallback onOpenInfo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final members = group.members.take(kGroupSideMembersShown).toList();
    final more = group.memberCount - members.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: AppSurface(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                group.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                if (encrypted) ...[
                  Icon(
                    Icons.lock_outline,
                    size: 14,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                ],
                Expanded(
                  child: Text(
                    '${group.memberCount} members'
                    '${encrypted ? ' · encrypted' : ''}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            for (final m in members)
              _MemberRow(member: m, ownUserId: ownUserId),
            if (more > 0)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  '+$more more',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: AppSpacing.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: AppPillButton(
                label: kGroupInfoTitle,
                icon: Icons.info_outline,
                variant: AppButtonVariant.text,
                onPressed: onOpenInfo,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MemberRow extends StatelessWidget {
  const _MemberRow({required this.member, required this.ownUserId});

  final pb.GroupMember member;
  final String ownUserId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = member.user;
    final own = user.userId.isNotEmpty && user.userId == ownUserId;
    final name = own ? 'You' : groupMemberName(member);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          ExcludeSemantics(
            child: AppAvatar(
              url: user.avatarUrl,
              name: groupMemberName(member),
              radius: 14,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          if (member.admin)
            Text(
              'Admin',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}
