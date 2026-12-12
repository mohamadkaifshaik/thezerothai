import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/layout/app_menu_item_row.dart';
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

/// The action a phone row shows as its button: the role change when there
/// is one, else Ban, else Unban (the rest go in [showCommunityMemberActionSheet]
/// on a long press). Null when [actions] is empty.
CommunityMemberAction? phonePrimaryAction(List<CommunityMemberAction> actions) {
  for (final a in const [
    CommunityMemberAction.makeModerator,
    CommunityMemberAction.removeModerator,
    CommunityMemberAction.ban,
    CommunityMemberAction.unban,
  ]) {
    if (actions.contains(a)) return a;
  }
  return actions.isEmpty ? null : actions.first;
}

/// The phone row's long-press sheet: every action in [actions] as a 48 dp
/// row, labelled as in the wide menu. Answers the one picked, or null.
Future<CommunityMemberAction?> showCommunityMemberActionSheet(
  BuildContext context, {
  required String handle,
  required List<CommunityMemberAction> actions,
}) {
  return showModalBottomSheet<CommunityMemberAction>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              '@$handle',
              style: Theme.of(context).textTheme.titleMedium,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          for (final a in actions)
            ListTile(
              minTileHeight: 48,
              leading: Icon(CommunityMemberActionsMenu._icon(a)),
              title: Text(CommunityMemberActionsMenu.label(a)),
              textColor: _destructive(a)
                  ? Theme.of(context).colorScheme.error
                  : null,
              iconColor: _destructive(a)
                  ? Theme.of(context).colorScheme.error
                  : null,
              onTap: () => Navigator.of(context).pop(a),
            ),
        ],
      ),
    ),
  );
}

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

  static String label(CommunityMemberAction a) => switch (a) {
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
      tooltip: 'Moderate @$handle',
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
              label: label(a),
              destructive: _destructive(a),
            ),
          ),
      ],
    );
  }
}
