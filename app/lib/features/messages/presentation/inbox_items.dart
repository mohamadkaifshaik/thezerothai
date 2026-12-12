import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../groups/presentation/group_copy.dart' show groupActivityTime;
import 'widgets/conversation_row.dart' show conversationActivityTime;
import 'widgets/inbox_controls.dart' show InboxFilter;

/// One row of the unified Messages inbox: a one-to-one chat or a group.
sealed class InboxItem {
  const InboxItem({required this.time, required this.pinned});

  /// The row's sort time (last activity); null sorts last.
  final DateTime? time;
  final bool pinned;

  /// The row's stable key (`conversation-<id>` / `group-<id>`).
  String get key;
}

final class ConversationInboxItem extends InboxItem {
  ConversationInboxItem(this.conversation, {super.pinned = false})
    : super(time: conversationActivityTime(conversation));

  final pb.Conversation conversation;

  @override
  String get key => 'conversation-${conversation.id}';
}

final class GroupInboxItem extends InboxItem {
  GroupInboxItem(this.group, {super.pinned = false})
    : super(time: groupActivityTime(group));

  final pb.Group group;

  @override
  String get key => 'group-${group.id}';
}

final _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

DateTime _timeOf(InboxItem item) => item.time ?? _epoch;

/// The unified inbox: one-to-one chats and groups in one list, pinned rows
/// first, then most recent activity first.
///
/// Both sources are paged (`ListConversations`, `ListGroups`, each newest
/// first). While one source has more pages, a row of the other source older
/// than its oldest loaded row is held back: an unloaded page could hold a
/// row that sorts above it. So the order never changes as pages arrive;
/// rows are only appended. Held rows show once the other source pages past
/// them (scrolling loads both).
///
/// [filter] and [query] narrow the list in place (same rows, no headers):
/// [InboxFilter.groups] keeps groups, [InboxFilter.unread] keeps rows with
/// unread messages, [query] matches a group's name or a peer's name or
/// @handle (case-insensitive).
List<InboxItem> mergeInbox({
  required List<pb.Conversation> conversations,
  required bool conversationsHaveMore,
  required List<pb.Group> groups,
  required bool groupsHaveMore,
  InboxFilter filter = InboxFilter.all,
  String query = '',
  Set<String> pinnedConversations = const {},
  Set<String> pinnedGroups = const {},
}) {
  final chats = [
    for (final c in conversations)
      ConversationInboxItem(c, pinned: pinnedConversations.contains(c.id)),
  ];
  final groupItems = [
    for (final g in groups)
      GroupInboxItem(g, pinned: pinnedGroups.contains(g.id)),
  ];
  // The groups filter shows no conversation, so their paging holds nothing.
  final chatHorizon =
      conversationsHaveMore && filter != InboxFilter.groups && chats.isNotEmpty
      ? chats.map(_timeOf).reduce((a, b) => a.isBefore(b) ? a : b)
      : null;
  final groupHorizon = groupsHaveMore && groupItems.isNotEmpty
      ? groupItems.map(_timeOf).reduce((a, b) => a.isBefore(b) ? a : b)
      : null;
  // A source with more pages and nothing loaded yet holds everything back.
  final holdAllGroups =
      conversationsHaveMore && filter != InboxFilter.groups && chats.isEmpty;
  final holdAllChats = groupsHaveMore && groupItems.isEmpty;

  final q = query.trim().toLowerCase();
  bool keep(InboxItem item) {
    switch (item) {
      case ConversationInboxItem(:final conversation):
        if (filter == InboxFilter.groups) return false;
        if (filter == InboxFilter.unread && conversation.unreadCount == 0) {
          return false;
        }
        if (q.isEmpty) return true;
        final peer = conversation.peer;
        return peer.displayName.toLowerCase().contains(q) ||
            '@${peer.handle.toLowerCase()}'.contains(q);
      case GroupInboxItem(:final group):
        if (filter == InboxFilter.unread && group.unreadCount == 0) {
          return false;
        }
        return q.isEmpty || group.name.toLowerCase().contains(q);
    }
  }

  final out = <InboxItem>[
    for (final c in chats)
      if (!holdAllChats &&
          (c.pinned ||
              groupHorizon == null ||
              !_timeOf(c).isBefore(groupHorizon)) &&
          keep(c))
        c,
    for (final g in groupItems)
      if (!holdAllGroups &&
          (g.pinned ||
              chatHorizon == null ||
              !_timeOf(g).isBefore(chatHorizon)) &&
          keep(g))
        g,
  ];
  out.sort((a, b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    final byTime = _timeOf(b).compareTo(_timeOf(a));
    return byTime != 0 ? byTime : a.key.compareTo(b.key);
  });
  return out;
}
