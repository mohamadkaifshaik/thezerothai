import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/notifications/data/notifications_store.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/join_requests_cubit.dart';
import 'package:dzeroth/gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_beacons_server.dart';
import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/fixtures/notifications_fixtures.dart';

void main() {
  late FakeBeaconsServer server;
  late JoinRequestsCubit cubit;

  setUp(() {
    server = FakeBeaconsServer()
      ..mine.add(
        beaconView(
          startAt: DateTime.now().add(const Duration(days: 1)),
          canManage: true,
          openSpots: 1,
        ),
      )
      ..requests[kBeaconIdA] = [
        participant(userId: 'arjun', note: '  Happy to sit quietly.  '),
        participant(userId: 'leela'),
      ];
    cubit = JoinRequestsCubit(repository: server);
  });
  tearDown(() => cubit.close());

  NotificationEntry ask(String userId, {String plan = kBeaconIdA}) =>
      NotificationEntry.notification(
        '$plan-$userId',
        '$plan-$userId',
        notif(
          '$plan-$userId',
          type: NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST,
          actorId: userId,
          beaconId: plan,
        ),
      );
  JoinRequest? of(String userId) => cubit.state[(kBeaconIdA, userId)];

  test('one ask per plan tells what is open and brings the notes', () async {
    await cubit.resolve([ask('arjun'), ask('leela'), ask('gone')]);
    expect(server.calls, ['people:requested']);
    expect(
      of('arjun'),
      const JoinRequest(JoinRequestStatus.open, note: 'Happy to sit quietly.'),
    );
    expect(of('leela'), const JoinRequest(JoinRequestStatus.open));
    expect(of('gone')!.status, JoinRequestStatus.closed);

    // The same rows again cost nothing.
    await cubit.resolve([ask('arjun'), ask('leela')]);
    expect(server.calls, hasLength(1));
  });

  test('other rows, a gap and a malformed plan id ask for nothing', () async {
    await cubit.resolve([
      NotificationEntry.notification('f', 'f', notif('f')),
      const NotificationEntry.gap('g', 'g', 'token'),
      ask('arjun', plan: 'nope'),
    ]);
    expect(server.calls, isEmpty);
    expect(cubit.state, isEmpty);
  });

  test('accept and decline', () async {
    await cubit.resolve([ask('arjun'), ask('leela')]);
    final sent = cubit.answer((kBeaconIdA, 'arjun'), accept: true);
    expect(of('arjun')!.status, JoinRequestStatus.answering);
    // A second tap while the first is on its way sends nothing.
    expect(await cubit.answer((kBeaconIdA, 'arjun'), accept: false), isNull);
    expect(await sent, isNull);
    expect(of('arjun')!.status, JoinRequestStatus.accepted);
    expect(await cubit.answer((kBeaconIdA, 'leela'), accept: false), isNull);
    expect(of('leela')!.status, JoinRequestStatus.declined);
    expect(server.calls, [
      'people:requested',
      'respond:accept',
      'respond:decline',
    ]);
  });

  test('a plan that is full: the request is open again, with why', () async {
    await cubit.resolve([ask('arjun'), ask('leela')]);
    await cubit.answer((kBeaconIdA, 'arjun'), accept: true);
    final error = await cubit.answer((kBeaconIdA, 'leela'), accept: true);
    expect((error! as StateConflictException).reason, 'full');
    expect(of('leela')!.status, JoinRequestStatus.open);
  });

  test('a request that is gone closes', () async {
    await cubit.resolve([ask('arjun')]);
    server.requests[kBeaconIdA]!.clear();
    final error = await cubit.answer((kBeaconIdA, 'arjun'), accept: true);
    expect(error, isNotNull);
    expect(of('arjun')!.status, JoinRequestStatus.closed);
  });

  test('a retry after a lost answer sends the same key', () async {
    await cubit.resolve([ask('arjun')]);
    server.refusals.add(const NetworkException('offline'));
    expect(await cubit.answer((kBeaconIdA, 'arjun'), accept: true), isNotNull);
    expect(of('arjun')!.status, JoinRequestStatus.open);
    expect(await cubit.answer((kBeaconIdA, 'arjun'), accept: true), isNull);
    expect(of('arjun')!.status, JoinRequestStatus.accepted);
  });

  test('a failed ask: unknown, asked again with the next page only', () async {
    server.refusals.add(const NetworkException('offline'));
    await cubit.resolve([ask('arjun')]);
    expect(of('arjun')!.status, JoinRequestStatus.unknown);
    await cubit.resolve([ask('arjun')], retryFailed: false);
    expect(server.calls, hasLength(1));
    await cubit.resolve([ask('arjun')]);
    expect(of('arjun')!.status, JoinRequestStatus.open);
  });

  test('a plan that is gone: nothing to answer, never asked again', () async {
    server.refusals.add(NotFoundException('plan'));
    await cubit.resolve([ask('arjun')]);
    expect(of('arjun')!.status, JoinRequestStatus.closed);
    await cubit.resolve([ask('arjun')]);
    expect(server.calls, hasLength(1));
  });

  test('more requests than one page: unknown, not closed', () async {
    server.requests[kBeaconIdA] = [
      for (var i = 0; i < 51; i++) participant(userId: 'p$i'),
    ];
    await cubit.resolve([ask('p3'), ask('p50')]);
    expect(of('p3')!.status, JoinRequestStatus.open);
    expect(of('p50')!.status, JoinRequestStatus.unknown);
  });
}
