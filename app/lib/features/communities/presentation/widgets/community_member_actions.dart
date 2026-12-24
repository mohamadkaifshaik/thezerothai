import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../domain/community_role.dart';

/// One moderator action on a member row.
enum CommunityMemberAction {
  ban,
  unban,
  makeModerator,
  removeModerator,

  /// Take a member out without a ban; they may join again.
  remove,

  /// Hand the community to a moderator; the owner becomes a moderator.
  makeOwner,
}

/// Which actions the viewer may start on a row, from roles the server sent
/// (`Community.viewer_role`, `CommunityMember.role`); the client derives
/// nothing else, and the server still checks every call (FORBIDDEN
/// `not_moderator` / `not_owner`).
///
/// - Owner and moderators: Remove or Ban a plain member; Unban on the banned
///   page.
/// - Owner only: Make a member a moderator; Remove a moderator; Make a
///   moderator the owner.
/// - Nobody acts on the owner, on a moderator (ban) or on themselves.
List<CommunityMemberAction> communityMemberActions({
  required CommunityRole viewer,
  required CommunityRole target,
  required bool isSelf,
}) {
  if (isSelf || !viewer.canModerate) return const [];
  return switch (target) {
    CommunityRole.banned => const [CommunityMemberAction.unban],
    CommunityRole.member => [
      CommunityMemberAction.remove,
      CommunityMemberAction.ban,
      if (viewer.isOwner) CommunityMemberAction.makeModerator,
    ],
    CommunityRole.moderator => [
      if (viewer.isOwner) CommunityMemberAction.removeModerator,
      if (viewer.isOwner) CommunityMemberAction.makeOwner,
    ],
    _ => const [],
  };
}

/// What asks before [action] on @[handle], what the server is told and what is
/// said when it is done: the title, the message, the button, the wire action
/// and the snackbar.
(String, String, String, pb.MemberRoleAction, String) communityMemberActionCopy(
  CommunityMemberAction action,
  String handle,
) => switch (action) {
  CommunityMemberAction.ban => (
    'Ban @$handle?',
    "They can read this community but can't join, post or reply. Their "
        'earlier posts stay.',
    'Ban',
    pb.MemberRoleAction.MEMBER_ROLE_ACTION_BAN,
    'Banned @$handle.',
  ),
  CommunityMemberAction.unban => (
    'Unban @$handle?',
    'They can join this community again.',
    'Unban',
    pb.MemberRoleAction.MEMBER_ROLE_ACTION_UNBAN,
    'Unbanned @$handle.',
  ),
  CommunityMemberAction.makeModerator => (
    'Make @$handle a moderator?',
    'Moderators can hide posts, ban and unban members and read the log.',
    'Make moderator',
    pb.MemberRoleAction.MEMBER_ROLE_ACTION_MAKE_MODERATOR,
    '@$handle is now a moderator.',
  ),
  CommunityMemberAction.removeModerator => (
    'Remove @$handle as moderator?',
    'They stay a member of this community.',
    'Remove',
    pb.MemberRoleAction.MEMBER_ROLE_ACTION_REMOVE_MODERATOR,
    '@$handle is no longer a moderator.',
  ),
  CommunityMemberAction.remove => (
    'Remove @$handle?',
    "They leave this community but aren't banned: they can join again. Their "
        'earlier posts stay.',
    'Remove',
    pb.MemberRoleAction.MEMBER_ROLE_ACTION_REMOVE_MEMBER,
    'Removed @$handle.',
  ),
  CommunityMemberAction.makeOwner => (
    'Make @$handle the owner?',
    'They get full control of this community, including editing it and '
        'choosing moderators. You become a moderator and can leave. Only the '
        'new owner can undo this.',
    'Make owner',
    pb.MemberRoleAction.MEMBER_ROLE_ACTION_TRANSFER_OWNERSHIP,
    '@$handle is now the owner.',
  ),
};

bool _destructive(CommunityMemberAction a) =>
    a == CommunityMemberAction.ban || a == CommunityMemberAction.remove;

/// The "more" menu of a member row: the [actions] the viewer may start. Draws
/// nothing for an empty list. 48dp target, labelled with the member's handle.
class CommunityMemberActionsMenu extends StatelessWidget {
  const CommunityMemberActionsMenu({
    super.key,
    required this.handle,
    required this.actions,
    required this.onSelected,
    this.busy = false,
  });

  final String handle;
  final List<CommunityMemberAction> actions;
  final ValueChanged<CommunityMemberAction> onSelected;

  /// A call for this member is in flight: the menu is disabled.
  final bool busy;

  static String _label(CommunityMemberAction a) => switch (a) {
    CommunityMemberAction.ban => 'Ban from Community',
    CommunityMemberAction.unban => 'Unban',
    CommunityMemberAction.makeModerator => 'Make moderator',
    CommunityMemberAction.removeModerator => 'Remove as moderator',
    CommunityMemberAction.remove => 'Remove from Community',
    CommunityMemberAction.makeOwner => 'Make owner',
  };

  static IconData _icon(CommunityMemberAction a) => switch (a) {
    CommunityMemberAction.ban => Icons.block,
    CommunityMemberAction.unban => Icons.lock_open_outlined,
    CommunityMemberAction.makeModerator => Icons.shield_outlined,
    CommunityMemberAction.removeModerator => Icons.remove_moderator_outlined,
    CommunityMemberAction.remove => Icons.person_remove_outlined,
    CommunityMemberAction.makeOwner => Icons.swap_horiz,
  };

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty) return const SizedBox.shrink();
    return PopupMenuButton<CommunityMemberAction>(
      tooltip: 'Actions for @$handle',
      enabled: !busy,
      icon: Icon(
        Icons.more_horiz,
        size: AppIconSize.lg,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      onSelected: onSelected,
      itemBuilder: (context) => [
        for (final a in actions)
          PopupMenuItem(
            value: a,
            child: AppMenuItemRow(
              icon: _icon(a),
              label: _label(a),
              destructive: _destructive(a),
            ),
          ),
      ],
    );
  }
}
