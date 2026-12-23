import 'package:dzeroth/features/notifications/data/notifications_store.dart';
import 'package:dzeroth/features/notifications/domain/notification_lines.dart';
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pb.dart'
    as pb;
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../support/fixtures/notifications_fixtures.dart';

const _follow = NotificationType.NOTIFICATION_TYPE_FOLLOW_REQUEST;

void main() {
  // A local Wednesday, late in the morning.
  final now = DateTime(2026, 9, 16, 11);

  NotificationEntry at(DateTime time, pb.Notification n) =>
      NotificationEntry.notification(
        n.id,
        n.id,
        n..createdAt = ts.Timestamp.fromDateTime(time.toUtc()),
      );

  test('the day: today by the calendar, a week back, then earlier', () {
    expect(
      notificationDay(DateTime(2026, 9, 16, 0, 1), now),
      NotificationDay.today,
    );
    // Yes: twelve hours ago, but yesterday.
    expect(
      notificationDay(DateTime(2026, 9, 15, 23), now),
      NotificationDay.week,
    );
    expect(notificationDay(DateTime(2026, 9, 10), now), NotificationDay.week);
    expect(
      notificationDay(DateTime(2026, 9, 9, 23), now),
      NotificationDay.earlier,
    );
    // A clock ahead of this one.
    expect(notificationDay(DateTime(2026, 9, 17), now), NotificationDay.today);
    expect(
      [for (final d in NotificationDay.values) d.label],
      ['Today', 'This week', 'Earlier'],
    );
  });

  test('the time: relative today, the weekday this week, then the date', () {
    expect(notificationTime(DateTime(2026, 9, 16, 10, 40), now), '20m');
    expect(notificationTime(DateTime(2026, 9, 14, 8), now), 'Mon');
    expect(notificationTime(DateTime(2026, 9, 1), now), 'Sep 1');
    expect(notificationTime(DateTime(2025, 9, 1), now), 'Sep 1, 2025');
  });

  test('each day has one header, on its first row', () {
    final lines = notificationLines([
      at(DateTime(2026, 9, 16, 10), notif('a')),
      at(DateTime(2026, 9, 16, 9), notif('b')),
      at(DateTime(2026, 9, 14), notif('c')),
      at(DateTime(2026, 8, 1), notif('d')),
    ], now);
    expect(
      [for (final l in lines) l.header?.label],
      ['Today', null, 'This week', 'Earlier'],
    );
  });

  test('a gap keeps its place and has no header', () {
    final lines = notificationLines([
      at(DateTime(2026, 9, 16, 10), notif('a')),
      const NotificationEntry.gap('g', 'g', 'token'),
      at(DateTime(2026, 9, 16, 9), notif('b')),
    ], now);
    expect(lines[1].entry.isGap, isTrue);
    expect(lines[1].header, isNull);
    expect(lines[2].header, isNull);
  });

  test('follow requests of one day fold into the newest', () {
    pb.Notification ask(String id, String actor) =>
        notif(id, type: _follow, actorId: actor, handle: actor);
    final lines = notificationLines([
      at(DateTime(2026, 9, 16, 10), ask('1', 'leela')),
      at(DateTime(2026, 9, 16, 9), notif('like')),
      at(DateTime(2026, 9, 16, 8), ask('2', 'arjun')),
      at(DateTime(2026, 9, 16, 7), ask('3', 'nikhil')),
      at(DateTime(2026, 9, 16, 6), ask('4', 'tara')),
      // Asked again: counted once.
      at(DateTime(2026, 9, 16, 5), ask('5', 'leela')),
      at(DateTime(2026, 9, 14), ask('6', 'sana')),
    ], now);
    expect([for (final l in lines) l.entry.itemKey], ['1', 'like', '6']);
    final folded = lines.first.notification!;
    expect(folded.actorCount, 4);
    expect(
      [for (final a in folded.actors) a.handle],
      ['leela', 'arjun', 'nikhil'],
    );
    expect(lines.last.notification!.actorCount, 1);
  });

  test('the loaded rows are not changed by the folding', () {
    final first = notif('1', type: _follow, actorId: 'a');
    notificationLines([
      at(DateTime(2026, 9, 16, 10), first),
      at(DateTime(2026, 9, 16, 9), notif('2', type: _follow, actorId: 'b')),
    ], now);
    expect(first.actorCount, 1);
    expect(first.actors, isEmpty);
  });
}
