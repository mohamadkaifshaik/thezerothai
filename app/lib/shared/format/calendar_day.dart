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

/// `Today, 3:05 PM` on [now]'s day, else `Dec 4`.
String formatTodayOrDay(DateTime time, DateTime now) {
  final at = time.toLocal();
  final today = now.toLocal();
  final same =
      at.year == today.year && at.month == today.month && at.day == today.day;
  return same ? 'Today, ${DateFormat.jm().format(at)}' : formatDay(at);
}
