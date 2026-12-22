import 'package:intl/intl.dart';

import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../shared/format/scheduled_time.dart';
import '../domain/e2ee/pipeline/encrypted_messaging.dart';

/// Two messages of one sender further apart than this start a new run, in every
/// thread: the earlier run shows its time.
const Duration kThreadRunGap = Duration(minutes: 5);

/// One row of the conversation list, in list order: index 0 is the NEWEST row
/// (the list is reversed, so index 0 draws at the bottom).
sealed class ThreadItem {
  const ThreadItem();

  /// Stable key of the row (message id, or the day for a separator).
  String get key;
}

/// A message bubble and where it sits in its group.
class MessageItem extends ThreadItem {
  const MessageItem(
    this.message, {
    required this.firstOfGroup,
    required this.lastOfGroup,
  });

  final pb.Message message;

  /// The oldest bubble of its group (the top one): the group's gap above it.
  final bool firstOfGroup;

  /// The newest bubble of its group (the bottom one): shows the time under it.
  final bool lastOfGroup;

  @override
  String get key => 'message-${message.id}';
}

/// A decrypted message of an encrypted thread and where it sits in its group.
/// Holds readable text: it defines no `toString`.
class EncryptedMessageItem extends ThreadItem {
  const EncryptedMessageItem(
    this.message, {
    required this.firstOfGroup,
    required this.lastOfGroup,
  });

  final DecryptedMessage message;
  final bool firstOfGroup;
  final bool lastOfGroup;

  @override
  String get key => 'message-${message.id}';
}

/// A centred system line of an encrypted thread (reset, device changes).
class SystemLineItem extends ThreadItem {
  const SystemLineItem(this.line);

  final SystemLineEntry line;

  @override
  String get key => 'line-${line.id}';
}

/// The alert for a device added to the caller's own account.
class OwnDeviceAlertItem extends ThreadItem {
  const OwnDeviceAlertItem(this.line);

  final SystemLineEntry line;

  @override
  String get key => 'alert-${line.id}';
}

/// An own unsent row of an encrypted thread that no longer opens on this
/// device (the port's `unreadableUnsent`). It holds the port's opaque handle
/// only to hand it back unchanged; its list key is the position, never the
/// handle, and it has no `toString`.
class UnreadableUnsentItem extends ThreadItem {
  const UnreadableUnsentItem(
    this.position,
    this.handle, {
    this.setAside = false,
  });

  /// The place among the thread's unreadable rows (0 is the newest drawn).
  final int position;

  /// Passed back unchanged to `deleteUnreadableUnsent`; never shown, logged,
  /// keyed on or routed.
  final String handle;

  /// It will never be sent, and nothing waits for it.
  final bool setAside;

  @override
  String get key => 'unreadable-$position';
}

/// The per-conversation encryption note of an encrypted thread, above the
/// oldest loaded encrypted row (security read M12: directly under the
/// [PlaintextBoundaryItem] when earlier plaintext rows are drawn).
class EncryptionNoteItem extends ThreadItem {
  const EncryptionNoteItem();

  @override
  String get key => 'encryption-note';
}

/// The centred separator between the earlier plaintext messages of a
/// conversation that became encrypted and its first encrypted row (security
/// read M12): "Messages above this line are not end-to-end encrypted".
class PlaintextBoundaryItem extends ThreadItem {
  const PlaintextBoundaryItem();

  @override
  String get key => 'plaintext-boundary';
}

/// "Today", "Yesterday" or a date, between two days.
class DaySeparatorItem extends ThreadItem {
  const DaySeparatorItem(this.day);

  /// Local midnight of the day.
  final DateTime day;

  @override
  String get key => 'day-${day.year}-${day.month}-${day.day}';
}

DateTime? _createdAt(pb.Message m) =>
    m.hasCreatedAt() ? m.createdAt.toDateTime().toLocal() : null;

DateTime _dayOf(DateTime local) => DateTime(local.year, local.month, local.day);

/// Turns [newestFirst] messages (as the repository returns them) into list
/// rows, newest first: grouped by sender (`from_self`) within one local day
/// and [kThreadRunGap], with a day separator above the first message of each day. Pure, so it is
/// unit-tested without a widget.
///
/// A message without a time (a malformed row) joins the group of the message
/// before it and starts no day.
List<ThreadItem> buildThreadItems(List<pb.Message> newestFirst) {
  final chronological = newestFirst.reversed.toList(growable: false);
  final rows = <ThreadItem>[];
  DateTime? lastDay;
  for (var i = 0; i < chronological.length; i++) {
    final message = chronological[i];
    final at = _createdAt(message);
    final day = at == null ? lastDay : _dayOf(at);
    final newDay = day != null && day != lastDay;
    if (newDay) rows.add(DaySeparatorItem(day));
    lastDay = day ?? lastDay;

    final previous = i == 0 ? null : chronological[i - 1];
    final next = i == chronological.length - 1 ? null : chronological[i + 1];
    bool apart(pb.Message a, pb.Message b) {
      final from = _createdAt(a);
      final to = _createdAt(b);
      return a.fromSelf != b.fromSelf ||
          (from != null && to != null && to.difference(from) > kThreadRunGap);
    }

    final firstOfGroup = previous == null || newDay || apart(previous, message);
    final nextAt = next == null ? null : _createdAt(next);
    final nextStartsDay =
        nextAt != null && day != null && _dayOf(nextAt) != day;
    final lastOfGroup = next == null || nextStartsDay || apart(message, next);
    rows.add(
      MessageItem(
        message,
        firstOfGroup: firstOfGroup,
        lastOfGroup: lastOfGroup,
      ),
    );
  }
  return rows.reversed.toList(growable: false);
}

/// The label of a day separator: `Today`, `Yesterday`, the weekday and date
/// within the current year (`Sun, Oct 25`), else with the year. [now] is
/// injected.
String formatDaySeparator(DateTime day, DateTime now) {
  final today = _dayOf(now.toLocal());
  // Calendar days, so a daylight-saving change cannot make 23 hours of
  // "yesterday" read as today.
  final diff = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return day.year == today.year
      ? DateFormat.MMMEd().format(day)
      : formatScheduledDate(day);
}
