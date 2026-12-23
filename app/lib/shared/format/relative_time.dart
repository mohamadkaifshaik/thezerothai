import 'package:intl/intl.dart';

import 'calendar_day.dart';

/// Compact relative time for list rows: `now`, `5m`, `3h`, `2d`, then a date
/// (`Mar 4`, or `Mar 4, 2025` for another year). [now] is injected so tests
/// and widgets stay deterministic. Times in the future clamp to `now`.
String formatRelativeTime(DateTime time, DateTime now) {
  final diff = now.difference(time);
  if (diff.inSeconds < 60) return 'now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours < 24) return '${diff.inHours}h';
  if (diff.inDays < 7) return '${diff.inDays}d';
  return formatDayNear(time, now);
}

/// The full time under an opened post, in the device zone: `Today, 8:48 AM`,
/// `Yesterday, 8:48 AM`, else `Nov 1, 2026, 9:11 PM`. Times in the future
/// read as today.
String formatPostTimestamp(DateTime time, DateTime now) {
  final local = time.toLocal();
  final days = _dayOf(now.toLocal()).difference(_dayOf(local)).inDays;
  final day = switch (days) {
    <= 0 => 'Today',
    1 => 'Yesterday',
    _ => formatFullDay(local),
  };
  return '$day, ${DateFormat.jm().format(local)}';
}

/// The same instant spelled out for screen readers: `5 minutes ago`.
String formatRelativeTimeSpoken(DateTime time, DateTime now) {
  final diff = now.difference(time);
  String plural(int n, String unit) => '$n $unit${n == 1 ? '' : 's'} ago';
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return plural(diff.inMinutes, 'minute');
  if (diff.inHours < 24) return plural(diff.inHours, 'hour');
  if (diff.inDays < 7) return plural(diff.inDays, 'day');
  return DateFormat.yMMMMd().format(time.toLocal());
}

/// The chat-list time (WhatsApp and Telegram style), in the device zone:
/// the clock today (`10:42 AM`, or `10:42` with [use24Hour]), `Yesterday`,
/// the weekday within the last week (`Tue`), then a date (`Dec 4`, or
/// `Dec 4, 2025` for another year). Times in the future read as today.
String formatInboxTime(DateTime time, DateTime now, {bool use24Hour = false}) {
  final local = time.toLocal();
  final today = _dayOf(now.toLocal());
  final day = _dayOf(local);
  final days = today.difference(day).inDays;
  if (days <= 0) {
    return (use24Hour ? DateFormat.Hm() : DateFormat.jm()).format(local);
  }
  if (days == 1) return 'Yesterday';
  if (days < 7) return DateFormat.E().format(local);
  return formatDayNear(time, now);
}

/// [formatInboxTime] spelled out for screen readers: `at 10:42 AM`,
/// `yesterday`, `on Tuesday`, `on December 4`.
String formatInboxTimeSpoken(
  DateTime time,
  DateTime now, {
  bool use24Hour = false,
}) {
  final local = time.toLocal();
  final days = _dayOf(now.toLocal()).difference(_dayOf(local)).inDays;
  if (days <= 0) {
    return 'at ${(use24Hour ? DateFormat.Hm() : DateFormat.jm()).format(local)}';
  }
  if (days == 1) return 'yesterday';
  if (days < 7) return 'on ${DateFormat.EEEE().format(local)}';
  return 'on ${(local.year == now.toLocal().year ? DateFormat.MMMMd() : DateFormat.yMMMMd()).format(local)}';
}

/// Midnight of [t]'s calendar day, as a UTC date so day counts ignore
/// daylight-saving shifts.
DateTime _dayOf(DateTime t) => DateTime.utc(t.year, t.month, t.day);
