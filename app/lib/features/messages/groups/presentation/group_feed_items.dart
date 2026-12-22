import '../domain/group_chats.dart';

/// Two messages of one sender further apart than this start a new run (and
/// the earlier run shows its time).
const Duration kGroupRunGap = Duration(minutes: 5);

/// One row of a group feed, in list order: index 0 is the NEWEST row (the
/// list is reversed, so index 0 draws at the bottom).
sealed class GroupFeedRow {
  const GroupFeedRow();

  /// Stable key of the row.
  String get key;
}

/// A message bubble and where it sits in its sender's run.
class GroupFeedMessage extends GroupFeedRow {
  const GroupFeedMessage(
    this.item, {
    required this.firstOfRun,
    required this.lastOfRun,
  });

  final GroupThreadItem item;

  /// The oldest (top) bubble of the run: carries the sender's name.
  final bool firstOfRun;

  /// The newest (bottom) bubble of the run: tail, time and avatar.
  final bool lastOfRun;

  @override
  String get key => 'message-${item.id}';
}

/// A message of this device the server does not have yet, below everything
/// else whatever its time.
class GroupFeedOutgoing extends GroupFeedRow {
  const GroupFeedOutgoing(
    this.message, {
    required this.firstOfRun,
    required this.lastOfRun,
  });

  final GroupOutgoing message;
  final bool firstOfRun;
  final bool lastOfRun;

  @override
  String get key => 'outgoing-${message.localId}';
}

/// A message of this device that does not open any more and was not sent.
class GroupFeedUnreadable extends GroupFeedRow {
  const GroupFeedUnreadable(this.handle, {required this.aside});

  final String handle;
  final bool aside;

  @override
  String get key => handle;
}

/// A centred pill: created, renamed, added, removed, left, admin.
class GroupFeedSystem extends GroupFeedRow {
  const GroupFeedSystem(this.item);

  final GroupThreadItem item;

  @override
  String get key => 'system-${item.id}';
}

/// "Today", "Yesterday" or a date, above the first row of each day.
class GroupFeedDay extends GroupFeedRow {
  const GroupFeedDay(this.day);

  /// Local midnight.
  final DateTime day;

  @override
  String get key => 'day-${day.year}-${day.month}-${day.day}';
}

/// "N unread messages", above the oldest message unread when the group was
/// opened.
class GroupFeedUnread extends GroupFeedRow {
  const GroupFeedUnread(this.count);

  final int count;

  @override
  String get key => 'unread';
}

/// The group's encryption note, above the oldest message once the whole
/// history is loaded.
class GroupFeedEncryptionNote extends GroupFeedRow {
  const GroupFeedEncryptionNote({required this.encrypted});

  final bool encrypted;

  @override
  String get key => 'encryption-note';
}

DateTime _local(GroupThreadItem i) =>
    i.message.createdAt.toDateTime().toLocal();

DateTime _dayOf(DateTime t) => DateTime(t.year, t.month, t.day);

/// Turns [oldestFirst] (as [GroupThread.items] holds them) into feed rows,
/// newest first. A run is consecutive messages of one sender within one day,
/// each within [kGroupRunGap] of the one before, with no system line or
/// unread divider between them. [unreadFromId] places the unread divider
/// above that message ([unreadCount] is its number). [historyComplete] adds
/// the encryption note at the top; [queue] goes below the newest message.
/// Pure, for tests.
List<GroupFeedRow> buildGroupFeed(
  List<GroupThreadItem> oldestFirst, {
  String? unreadFromId,
  int unreadCount = 0,
  bool historyComplete = true,
  bool encrypted = false,
  GroupQueue queue = const GroupQueue(),
}) {
  final rows = <GroupFeedRow>[];
  if (historyComplete) rows.add(GroupFeedEncryptionNote(encrypted: encrypted));
  DateTime? lastDay;
  bool breaks(int i) {
    // Whether a new run starts at [i] (compared with i - 1).
    if (i == 0) return true;
    final a = oldestFirst[i - 1];
    final b = oldestFirst[i];
    if (a.kind == GroupItemKind.system || b.kind == GroupItemKind.system) {
      return true;
    }
    if (b.id == unreadFromId) return true;
    if (a.message.senderId != b.message.senderId) return true;
    final ta = _local(a);
    final tb = _local(b);
    if (_dayOf(ta) != _dayOf(tb)) return true;
    return tb.difference(ta) > kGroupRunGap;
  }

  for (var i = 0; i < oldestFirst.length; i++) {
    final item = oldestFirst[i];
    final day = _dayOf(_local(item));
    if (day != lastDay) rows.add(GroupFeedDay(day));
    lastDay = day;
    if (item.id == unreadFromId && unreadCount > 0) {
      rows.add(GroupFeedUnread(unreadCount));
    }
    if (item.kind == GroupItemKind.system) {
      rows.add(GroupFeedSystem(item));
      continue;
    }
    rows.add(
      GroupFeedMessage(
        item,
        firstOfRun: breaks(i),
        lastOfRun: i == oldestFirst.length - 1 || breaks(i + 1),
      ),
    );
  }
  final waiting = queue.messages;
  for (var i = 0; i < waiting.length; i++) {
    rows.add(
      GroupFeedOutgoing(
        waiting[i],
        firstOfRun: i == 0,
        lastOfRun: i == waiting.length - 1,
      ),
    );
  }
  for (final u in queue.unreadable) {
    rows.add(GroupFeedUnreadable(u.handle, aside: u.aside));
  }
  return rows.reversed.toList(growable: false);
}

/// The id of the oldest of the newest [unread] messages that others sent, or
/// null: where the unread divider goes when the group opens.
String? groupUnreadAnchor(List<GroupThreadItem> oldestFirst, int unread) {
  if (unread <= 0) return null;
  var left = unread;
  String? anchor;
  for (var i = oldestFirst.length - 1; i >= 0 && left > 0; i--) {
    final item = oldestFirst[i];
    if (item.mine || item.kind == GroupItemKind.system) continue;
    anchor = item.id;
    left--;
  }
  return anchor;
}
