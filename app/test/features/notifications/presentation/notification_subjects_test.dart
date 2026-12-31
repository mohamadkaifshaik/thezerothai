import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/notifications/data/notifications_repository.dart';
import 'package:dzeroth/features/notifications/data/notifications_store.dart';
import 'package:dzeroth/features/notifications/presentation/notification_subjects.dart';
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fakes/fake_beacons_server.dart';
import '../../../support/fixtures/beacons_fixtures.dart';
import '../../../support/fixtures/notifications_fixtures.dart';

class _Notifications extends Mock implements NotificationsRepository {}

void main() {
  late FakeBeaconsServer server;
  late NotificationSubjects subjects;

  final row = NotificationEntry.notification(
    'n1',
    'n1',
    notif(
      'n1',
      type: NotificationType.NOTIFICATION_TYPE_BEACON_ACCEPTED,
      beaconId: kBeaconIdA,
    ),
  );

  setUp(() {
    server = FakeBeaconsServer()
      ..mine.add(
        beaconView(startAt: DateTime.now().add(const Duration(days: 1))),
      );
    subjects = NotificationSubjects(
      notifications: _Notifications(),
      posts: null,
      beacons: server,
      onUnexpectedError: (error, stack) => fail('reported: $error'),
    );
    addTearDown(subjects.dispose);
  });

  test('a read the connection lost is asked again by the next page', () async {
    server.refusals.add(const NetworkException('No connection'));
    await subjects.resolve([row], plans: true);
    expect(subjects.of(row.value!, plans: true)?.plan, isNull);

    // Not by every rebuild of the page, or a dead connection is asked on
    // every frame.
    await subjects.resolve([row], plans: true, retryFailed: false);
    expect(server.calls, ['get']);

    await subjects.resolve([row], plans: true);
    expect(subjects.of(row.value!, plans: true)!.plan, isNotNull);
  });

  test('a plan that is gone is not asked again', () async {
    server.refusals.add(const NotFoundException('gone'));
    await subjects.resolve([row], plans: true);
    await subjects.resolve([row], plans: true);
    expect(server.calls, ['get']);
    expect(subjects.of(row.value!, plans: true)!.plan, isNull);
  });
}
