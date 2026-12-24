import 'package:intl/intl.dart';

import '../../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../shared/format/calendar_day.dart';

/// The one line that helps place someone: a plan or a community you share,
/// or who you both know. Null when there is nothing to say.
///
/// [hostingFirst] is for people you already follow, where their next plan
/// tells more than what you share.
String? commonGroundLine(
  graph.CommonGround ground, {
  required DateTime now,
  bool hostingFirst = false,
}) {
  final hosting = ground.hasHosting()
      ? 'Hosting ${ground.hosting.title} ${_day(ground.hosting, now)}'
      : null;
  if (hostingFirst && hosting != null) return hosting;
  if (ground.hasPlan()) {
    final plan = ground.plan;
    return plan.asked
        ? 'Asked to join your plan ${plan.title}'
        : "You're both going to ${plan.title} ${_day(plan, now)}";
  }
  if (ground.hasCommunity()) return 'In ${ground.community.name} with you';
  return followedByLine(ground, counted: false) ?? hosting;
}

/// "Followed by Meera, Vikram and 6 others you follow"; null when nobody you
/// follow does. The server only counts them all when asked about one person:
/// not [counted], there may be more, so it says "and others".
String? followedByLine(graph.CommonGround ground, {bool counted = true}) {
  final names = [for (final user in ground.followedBy) _name(user)];
  if (names.isEmpty) return null;
  if (names.length < 3) return 'Followed by ${names.join(' and ')}';
  final others = ground.followedByCount - 2;
  final rest = !counted
      ? 'others'
      : others == 1
      ? '1 other'
      : '$others others';
  return 'Followed by ${names[0]}, ${names[1]} and $rest you follow';
}

String _name(common.AuthorSnapshot user) =>
    user.displayName.isEmpty ? '@${user.handle}' : user.displayName;

/// "today", "tomorrow", "on Saturday" within the week, then "on Jun 11".
String _day(graph.CommonPlan plan, DateTime now) {
  final at = plan.startAt.toDateTime().toLocal();
  final today = now.toLocal();
  return switch (DateTime.utc(
    at.year,
    at.month,
    at.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays) {
    <= 0 => 'today',
    1 => 'tomorrow',
    < 7 => 'on ${DateFormat.EEEE().format(at)}',
    _ => 'on ${formatDay(at)}',
  };
}
