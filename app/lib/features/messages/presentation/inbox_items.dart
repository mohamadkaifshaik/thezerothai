import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../groups/presentation/group_copy.dart' show groupActivityTime;
import 'widgets/conversation_row.dart' show conversationActivityTime;

/// The filter over the inbox. [archived] is a list of its own (the archive
/// folder); the others narrow the inbox.
enum InboxFilter {
  all('All'),
  unread('Unread'),
  groups('Groups'),
  archived('Archived');

  const InboxFilter(this.label);

  final String label;
}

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
///
/// [organized] (`inbox_organize`) honours each chat's `settings`: pinned rows
/// come first, and archived ones show only with [archive], or when a [query]
/// looks for them.
List<InboxItem> mergeInbox({
  required List<pb.Conversation> conversations,
  required bool conversationsHaveMore,
  required List<pb.Group> groups,
  required bool groupsHaveMore,
  InboxFilter filter = InboxFilter.all,
  String query = '',
  bool organized = false,
  bool archive = false,
}) {
  final q = query.trim().toLowerCase();
  // The archive's own list, the inbox without it, or, for a name searched in
  // the inbox, both.
  bool here(pb.ChatSettings settings) =>
      !organized || settings.archived == archive || (!archive && q.isNotEmpty);
  final chats = [
    for (final c in conversations)
      if (here(c.settings))
        ConversationInboxItem(c, pinned: organized && c.settings.pinned),
  ];
  final groupItems = [
    for (final g in groups)
      if (here(g.settings))
        GroupInboxItem(g, pinned: organized && g.settings.pinned),
  ];
  // A pinned row may come from further down than the loaded pages, so it says
  // nothing about how far they reach.
  DateTime? oldest(Iterable<InboxItem> items) {
    DateTime? out;
    for (final item in items) {
      final at = _timeOf(item);
      if (!item.pinned && (out == null || at.isBefore(out))) out = at;
    }
    return out;
  }

  // The groups filter shows no conversation, so their paging holds nothing.
  final chatHorizon = conversationsHaveMore && filter != InboxFilter.groups
      ? oldest(chats)
      : null;
  final groupHorizon = groupsHaveMore ? oldest(groupItems) : null;
  // A source with more pages and nothing loaded yet holds everything back.
  final holdAllGroups =
      conversationsHaveMore &&
      filter != InboxFilter.groups &&
      chatHorizon == null;
  final holdAllChats = groupsHaveMore && groupHorizon == null;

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
      if ((c.pinned ||
              (!holdAllChats &&
                  (groupHorizon == null ||
                      !_timeOf(c).isBefore(groupHorizon)))) &&
          keep(c))
        c,
    for (final g in groupItems)
      if ((g.pinned ||
              (!holdAllGroups &&
                  (chatHorizon == null ||
                      !_timeOf(g).isBefore(chatHorizon)))) &&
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
