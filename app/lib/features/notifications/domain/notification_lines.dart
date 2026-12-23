import 'package:intl/intl.dart' show DateFormat;

import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../gen/dzeroth/notifications/v1/notifications.pb.dart' as pb;
import '../../../gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import '../../../shared/format/calendar_day.dart';
import '../../../shared/format/relative_time.dart';
import '../data/notifications_store.dart' show NotificationEntry;

/// The parts of the Notifications list.
enum NotificationDay {
  today('Today'),
  week('This week'),
  earlier('Earlier');

  const NotificationDay(this.label);

  final String label;
}

int _daysAgo(DateTime time, DateTime now) {
  final day = time.toLocal();
  final today = now.toLocal();
  return DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
}

/// The part [time] is in: today by the calendar, the six days before it, or
/// earlier.
NotificationDay notificationDay(DateTime time, DateTime now) =>
    switch (_daysAgo(time, now)) {
      <= 0 => NotificationDay.today,
      < 7 => NotificationDay.week,
      _ => NotificationDay.earlier,
    };

/// The time at the end of a row: "20m" today, "Mon" this week, then the date.
String notificationTime(DateTime time, DateTime now) =>
    switch (notificationDay(time, now)) {
      NotificationDay.today => formatRelativeTime(time, now),
      NotificationDay.week => DateFormat.E().format(time.toLocal()),
      NotificationDay.earlier => formatDayNear(time, now),
    };

/// One line of the list: a loaded [entry] as it is drawn.
class NotificationLine {
  const NotificationLine({required this.entry, this.notification, this.header});

  final NotificationEntry entry;

  /// What the row says; null for a gap. Not [entry]'s own value when other
  /// rows are folded into it.
  final pb.Notification? notification;

  /// The part of the list that starts here.
  final NotificationDay? header;
}

/// The list as it is drawn: a header where a part starts, and the requests to
/// follow of one part folded into its newest ("Leela and 2 others").
List<NotificationLine> notificationLines(
  List<NotificationEntry> entries,
  DateTime now,
) {
  NotificationDay dayOf(pb.Notification n) => n.hasCreatedAt()
      ? notificationDay(n.createdAt.toDateTime(), now)
      : NotificationDay.earlier;
  bool asksToFollow(pb.Notification n) =>
      n.type == NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST;

  final asking = <NotificationDay, Map<String, common.AuthorSnapshot>>{};
  for (final entry in entries) {
    final n = entry.value;
    if (n == null || !asksToFollow(n)) continue;
    (asking[dayOf(n)] ??= {}).putIfAbsent(n.actor.userId, () => n.actor);
  }

  final lines = <NotificationLine>[];
  final folded = <NotificationDay>{};
  NotificationDay? open;
  for (final entry in entries) {
    var n = entry.value;
    if (n == null) {
      lines.add(NotificationLine(entry: entry));
      continue;
    }
    final day = dayOf(n);
    if (asksToFollow(n)) {
      if (!folded.add(day)) continue;
      final actors = asking[day]!.values;
      if (actors.length > 1) {
        n = n.deepCopy()
          ..actorCount = actors.length
          ..actors.clear()
          ..actors.addAll(actors.take(3));
      }
    }
    lines.add(
      NotificationLine(
        entry: entry,
        notification: n,
        header: day == open ? null : day,
      ),
    );
    open = day;
  }
  return lines;
}
