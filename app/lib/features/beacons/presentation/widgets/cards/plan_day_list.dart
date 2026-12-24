import 'package:flutter/widgets.dart';

import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/format/calendar_day.dart';
import 'beacon_row.dart';
import 'plan_day_heading.dart';

/// The cards of [views], each day under its heading.
List<Widget> planCardsByDay(
  List<pb.BeaconView> views, {
  required ValueChanged<pb.BeaconView> onOpen,
  VoidCallback? onJoined,
  String? scope,
}) {
  final now = DateTime.now();
  String? day;
  return [
    for (final view in views) ...[
      if (formatDayHeading(view.beacon.startAt.toDateTime(), now)
          case final heading when heading != day)
        PlanDayHeading(day = heading, key: ValueKey('plans-$heading')),
      BeaconRow(
        key: ValueKey(view.beacon.beaconId),
        view: view,
        scope: scope,
        onTap: () => onOpen(view),
        onJoined: onJoined,
      ),
    ],
  ];
}
