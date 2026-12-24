import 'package:intl/intl.dart';

/// A day without its year, `Dec 4`, in the device zone.
String formatDay(DateTime time) => DateFormat.MMMd().format(time.toLocal());

/// A day with its year, `Dec 4, 2026`, in the device zone.
String formatFullDay(DateTime time) =>
    DateFormat.yMMMd().format(time.toLocal());

/// A day with its weekday, `Fri, Dec 4`, in the device zone: when a plan or a
/// scheduled post is due.
String formatWeekday(DateTime time) =>
    DateFormat.MMMEd().format(time.toLocal());

/// [formatDay] in [now]'s year, [formatFullDay] in any other.
String formatDayNear(DateTime time, DateTime now) =>
    time.toLocal().year == now.toLocal().year
    ? formatDay(time)
    : formatFullDay(time);

/// The heading of a day of coming things: `Today, Dec 23`,
/// `Tomorrow, Dec 24`, `Fri, Jan 1`, and with its year when that is half a
/// year away or past.
String formatDayHeading(DateTime time, DateTime now) {
  DateTime dateOf(DateTime t) => DateTime.utc(t.year, t.month, t.day);
  final at = time.toLocal();
  final today = now.toLocal();
  final days = dateOf(at).difference(dateOf(today)).inDays;
  return switch (days) {
    0 => 'Today, ${formatDay(at)}',
    1 => 'Tomorrow, ${formatDay(at)}',
    > 0 && < 180 => formatWeekday(at),
    _ => DateFormat.yMMMEd().format(at),
  };
}

/// The heading of a day of past things: `Today`, `Yesterday`, `Dec 12`, and
/// with its year when that is another.
String formatPastDay(DateTime time, DateTime now) {
  DateTime dateOf(DateTime t) => DateTime.utc(t.year, t.month, t.day);
  return switch (dateOf(now.toLocal())
      .difference(dateOf(time.toLocal()))
      .inDays) {
    0 => 'Today',
    1 => 'Yesterday',
    _ => formatDayNear(time, now),
  };
}

/// `Today, 3:05 PM` on [now]'s day, else `Dec 4`.
String formatTodayOrDay(DateTime time, DateTime now) {
  final at = time.toLocal();
  final today = now.toLocal();
  final same =
      at.year == today.year && at.month == today.month && at.day == today.day;
  return same ? 'Today, ${DateFormat.jm().format(at)}' : formatDay(at);
}
