import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../shared/format/calendar_day.dart';
import '../../../shared/format/scheduled_time.dart';

/// Fixed user copy for the plan enums. A value this build does not
/// know (or UNSPECIFIED) reads as the generic one, never as an empty string.
String activityLabel(pb.BeaconActivity a) => switch (a) {
  pb.BeaconActivity.BEACON_ACTIVITY_COFFEE => 'Coffee',
  pb.BeaconActivity.BEACON_ACTIVITY_MEAL => 'Meal',
  pb.BeaconActivity.BEACON_ACTIVITY_STUDY => 'Study',
  pb.BeaconActivity.BEACON_ACTIVITY_SPORTS => 'Sports',
  pb.BeaconActivity.BEACON_ACTIVITY_WALK => 'Walk',
  pb.BeaconActivity.BEACON_ACTIVITY_SHOPPING => 'Shopping',
  pb.BeaconActivity.BEACON_ACTIVITY_OTHER => 'Other',
  _ => 'Plan',
};

String costLabel(pb.BeaconCost c) => switch (c) {
  pb.BeaconCost.BEACON_COST_FREE => 'Free',
  pb.BeaconCost.BEACON_COST_EVERYONE_PAYS_OWN => 'Everyone pays their own',
  pb.BeaconCost.BEACON_COST_SPLIT_EVENLY => 'Split evenly',
  _ => 'Cost not set',
};

String chatPreferenceLabel(pb.ChatPreference p) => switch (p) {
  pb.ChatPreference.CHAT_PREFERENCE_QUIET => 'Quiet',
  pb.ChatPreference.CHAT_PREFERENCE_TASK_FOCUSED => 'Task-focused',
  pb.ChatPreference.CHAT_PREFERENCE_OPEN_TO_CHAT => 'Open to chat',
  _ => 'No preference',
};

/// `Sun, Oct 25, 2026 at 9:37 PM · 60 min`: the plan's start in the device
/// zone and its length.
String beaconWhenText(pb.Beacon b) =>
    '${formatScheduledTime(b.startAt.toDateTime())} · ${b.durationMinutes} min';

/// The privacy note of a plan's meeting point (`venue`) in the form and wide
/// detail layout. The proto only takes a named place.
const kMeetingPointNote = 'A named place, never coordinates.';

/// Who may see the people going, to those who may not.
const kPeopleListNote = 'Only people who are going can see the Going list.';

/// "Riya and 2 others are going": the first of [names] and the rest of
/// [total] ([names] is only the first page). With no names, "N are going".
String goingSentence(List<String> names, int total) {
  final count = total < names.length ? names.length : total;
  if (names.isEmpty) return count == 1 ? '1 is going' : '$count are going';
  final others = count - 1;
  if (others <= 0) return '${names.first} is going';
  return others == 1
      ? '${names.first} and 1 other are going'
      : '${names.first} and $others others are going';
}

/// When a plan starts, on its card: `Today, 5:30 PM`, `Tomorrow, 7:00 AM`,
/// `Sat, Dec 26, 7:00 AM`, with the year when it is not this one. [start] is
/// local time.
String planWhenText(DateTime start, {DateTime? now, bool use24Hour = false}) {
  final today = now ?? DateTime.now();
  final days = DateTime.utc(
    start.year,
    start.month,
    start.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  final day = switch (days) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ =>
      start.year == today.year
          ? formatWeekday(start)
          : formatScheduledDate(start),
  };
  return '$day, ${formatScheduledClock(start, use24Hour: use24Hour)}';
}

/// A plan's move, for a sentence: the new time [to] and the [day] after it
/// (`5:30 PM` and ` today`, or the date and time and nothing), and the old time
/// [from] (`5:00 PM` on the same day, else with its date). Times are local.
({String to, String day, String from}) planMoveText(
  DateTime from,
  DateTime to, {
  required DateTime now,
}) {
  bool sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
  final day = sameDay(to, now)
      ? ' today'
      : sameDay(to, DateTime(now.year, now.month, now.day + 1))
      ? ' tomorrow'
      : '';
  final before = planWhenText(from, now: now);
  return (
    to: day.isEmpty ? planWhenText(to, now: now) : formatScheduledClock(to),
    day: day,
    from: sameDay(from, to)
        ? formatScheduledClock(from)
        : before.startsWith(RegExp('Today|Tomorrow'))
        ? before[0].toLowerCase() + before.substring(1)
        : before,
  );
}

/// The places still open: `3 spots left`, `1 spot left`, or `Full`.
String planSpotsText(pb.Beacon b) => switch (b.openSpots - b.acceptedCount) {
  <= 0 => 'Full',
  1 => '1 spot left',
  final left => '$left spots left',
};

String statusLabel(pb.BeaconStatus s) => switch (s) {
  pb.BeaconStatus.BEACON_STATUS_OPEN => 'Open',
  pb.BeaconStatus.BEACON_STATUS_FULL => 'Full',
  pb.BeaconStatus.BEACON_STATUS_CANCELLED => 'Cancelled',
  pb.BeaconStatus.BEACON_STATUS_ENDED => 'Ended',
  _ => 'Unknown',
};

/// Over the next plan of My plans: "Next, in 3 days", or "Now" once it began.
String nextPlanHeading(DateTime start, DateTime now) {
  if (start.isBefore(now)) return 'Now';
  final days = DateTime.utc(
    start.year,
    start.month,
    start.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  return switch (days) {
    0 => 'Next, today',
    1 => 'Next, tomorrow',
    _ => 'Next, in $days days',
  };
}
