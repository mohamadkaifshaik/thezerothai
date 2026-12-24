import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../profile/presentation/bloc/user_summary_cubit.dart';
import '../../presentation/widgets/chat_row_actions.dart';
import '../../presentation/widgets/conversation_row.dart' show ConversationRow;
import '../../presentation/widgets/inbox_chat_row.dart';
import '../domain/group_chats.dart' show GroupLocalPreview;
import 'group_copy.dart';
import 'group_picture.dart';

/// One group of the Messages inbox: the same [InboxChatRow] a one-to-one
/// chat uses (same height, avatar, type, time and unread pill), over a
/// `ListGroups` row and this device's local preview.
///
/// The "Alex: ..." prefix names the last sender from what this session
/// already knows: the live profile overlay, then [nameOf] (members seen in
/// an opened group, one-to-one peers). Unknown: the text alone.
class GroupInboxRow extends StatelessWidget {
  const GroupInboxRow({
    super.key,
    required this.group,
    required this.ownUserId,
    required this.now,
    this.local,
    this.nameOf,
    this.selected = false,
    this.menu,
    this.onTap,
  });

  /// As [ConversationRow.menu].
  final ChatRowMenu? menu;

  final pb.Group group;
  final String ownUserId;
  final DateTime now;

  /// This device's newest message of an encrypted group.
  final GroupLocalPreview? local;
  final String? Function(String userId)? nameOf;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final sender = group.lastSenderId;
    final overlay = sender == ownUserId
        ? null
        : watchUserSummary(context, sender)?.displayName;
    final senderName = (overlay != null && overlay.isNotEmpty)
        ? overlay
        : nameOf?.call(sender);
    return InboxChatRow(
      title: group.name,
      picture: GroupPicture(
        group: group,
        ownUserId: ownUserId,
        size: AppMessagesLayout.avatar,
      ),
      spokenParts: ['group, ${group.memberCount} members'],
      now: now,
      time: groupActivityTime(group),
      subtitle: groupInboxSnippet(
        group,
        ownUserId: ownUserId,
        senderName: senderName,
        local: local,
      ),
      unreadCount: group.unreadCount.toInt(),
      muted: menu?.muted ?? group.callerMuted,
      pinned: menu?.settings.pinned ?? false,
      menu: menu,
      selected: selected,
      onTap: onTap,
    );
  }
}
