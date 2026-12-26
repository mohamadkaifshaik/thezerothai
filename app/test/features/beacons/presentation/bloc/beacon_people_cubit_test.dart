import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/beacon_people_cubit.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/beacon_people_state.dart';
import 'package:dzeroth/features/beacons/presentation/bloc/pending_beacon_blocks.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';

class _MockBeacons extends Mock implements BeaconsRepository {}

class _MockGraph extends Mock implements GraphRepository {}

const _bid = '1234567890123456789';
const _requested = pb.ParticipantFilter.PARTICIPANT_FILTER_REQUESTED;
const _accepted = pb.ParticipantFilter.PARTICIPANT_FILTER_ACCEPTED;

/// `/plans/:id/people` (R38): one ListParticipants per load, the organiser's
/// actions each with one key, and a reload after every action (R35).
void main() {
  late _MockBeacons beacons;
  late _MockGraph graphRepo;
  late List<({pb.ParticipantFilter filter, int limit, String token})> lists;

  setUpAll(() {
    registerFallbackValue(_accepted);
  });

  setUp(() {
    beacons = _MockBeacons();
    graphRepo = _MockGraph();
    lists = [];
  });

  void stubList(ParticipantsPage Function(String token) answer) {
    when(
      () => beacons.listParticipants(
        beaconId: _bid,
        filter: any(named: 'filter'),
        limit: any(named: 'limit'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((inv) async {
      final token = inv.namedArguments[#pageToken] as String;
      lists.add((
        filter: inv.namedArguments[#filter] as pb.ParticipantFilter,
        limit: inv.namedArguments[#limit] as int,
        token: token,
      ));
      return answer(token);
    });
  }

  BeaconPeopleCubit cubit(
    pb.ParticipantFilter filter, {
    bool withGraph = true,
    PendingBeaconBlocks? pending,
  }) => BeaconPeopleCubit(
    repository: beacons,
    beaconId: _bid,
    filter: filter,
    pendingBlocks: pending,
    graph: withGraph ? graphRepo : null,
  );

  test(
    'load sends the filter and 20; loadMore appends with the token',
    () async {
      stubList(
        (token) => token.isEmpty
            ? ParticipantsPage(
                participants: [participant(userId: 'u1')],
                nextPageToken: 't1',
              )
            : ParticipantsPage(participants: [participant(userId: 'u2')]),
      );
      final c = cubit(_accepted);

      await c.load();
      expect(c.state.status, PeopleLoad.ready);
      expect(c.state.rows.map((p) => p.user.userId), ['u1']);
      expect(c.state.hasMore, isTrue);
      expect(lists.single, (filter: _accepted, limit: 20, token: ''));

      await c.loadMore();
      expect(c.state.rows.map((p) => p.user.userId), ['u1', 'u2']);
      expect(c.state.hasMore, isFalse);
      expect(lists.last.token, 't1');
    },
  );

  test('a refresh that fails keeps the people; one that says the plan is gone '
      'does not', () async {
    AppException? refusal;
    stubList((_) {
      if (refusal case final e?) throw e;
      return ParticipantsPage(participants: [participant(userId: 'u1')]);
    });
    final c = cubit(_accepted);
    await c.load();

    refusal = const NetworkException('offline');
    await c.load();
    expect(c.state.status, PeopleLoad.ready);
    expect(c.state.rows.map((p) => p.user.userId), ['u1']);
    expect(c.state.error, isA<NetworkException>());

    refusal = const NotFoundException('gone');
    await c.load();
    expect(c.state.status, PeopleLoad.error);
    expect(c.state.rows, isEmpty);
  });

  test('someone answered leaves the list even when the reload fails', () async {
    var offline = false;
    stubList(
      (_) => offline
          ? throw const NetworkException('offline')
          : ParticipantsPage(
              participants: [
                participant(userId: 'u1'),
                participant(userId: 'u2'),
              ],
            ),
    );
    when(
      () => beacons.respondToJoinRequest(
        idempotencyKey: any(named: 'idempotencyKey'),
        beaconId: _bid,
        userId: 'u1',
        accept: true,
      ),
    ).thenAnswer((_) async {
      offline = true;
      return pb.BeaconView();
    });
    final c = cubit(_requested);
    await c.load();

    expect(await c.accept('u1'), isTrue);
    expect(c.state.rows.map((p) => p.user.userId), ['u2']);
    expect(c.state.error, isA<NetworkException>());
  });

  test('a failed load is an error with nothing to show', () async {
    when(
      () => beacons.listParticipants(
        beaconId: _bid,
        filter: any(named: 'filter'),
        limit: any(named: 'limit'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenThrow(NotFoundException('gone'));
    final c = cubit(_accepted);
    await c.load();
    expect(c.state.status, PeopleLoad.error);
    expect(c.state.error, isA<NotFoundException>());
  });

  test('accept and decline respond with one key each and reload', () async {
    stubList(
      (_) => ParticipantsPage(participants: [participant(userId: 'u2')]),
    );
    when(
      () => beacons.respondToJoinRequest(
        idempotencyKey: any(named: 'idempotencyKey'),
        beaconId: _bid,
        userId: any(named: 'userId'),
        accept: any(named: 'accept'),
      ),
    ).thenAnswer((_) async => beaconView(startAt: DateTime.now()));
    final c = cubit(_requested);
    await c.load();
    final busy = <String?>[];
    final sub = c.stream.listen((s) => busy.add(s.busyUserId));

    expect(await c.accept('u2'), isTrue);
    expect(await c.decline('u3'), isTrue);
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();

    expect(busy, contains('u2'));
    expect(c.state.busyUserId, isNull);
    final captured = verify(
      () => beacons.respondToJoinRequest(
        idempotencyKey: captureAny(named: 'idempotencyKey'),
        beaconId: _bid,
        userId: captureAny(named: 'userId'),
        accept: captureAny(named: 'accept'),
      ),
    ).captured;
    expect(captured, [isNotEmpty, 'u2', true, isNotEmpty, 'u3', false]);
    expect(lists, hasLength(3)); // load + one reload per action
  });

  test('a refused accept keeps the rows, sets the copy and reuses the key on '
      'retry', () async {
    stubList(
      (_) => ParticipantsPage(participants: [participant(userId: 'u2')]),
    );
    when(
      () => beacons.respondToJoinRequest(
        idempotencyKey: any(named: 'idempotencyKey'),
        beaconId: _bid,
        userId: 'u2',
        accept: true,
      ),
    ).thenThrow(StateConflictException('full'));
    final c = cubit(_requested);
    await c.load();

    expect(await c.accept('u2'), isFalse);
    expect(c.state.actionError, 'This plan is full.');
    expect(c.state.rows, hasLength(1));
    expect(await c.accept('u2'), isFalse);
    final keys = verify(
      () => beacons.respondToJoinRequest(
        idempotencyKey: captureAny(named: 'idempotencyKey'),
        beaconId: _bid,
        userId: 'u2',
        accept: true,
      ),
    ).captured;
    expect(keys[0], keys[1]);
  });

  test('declineAndBlock declines, then blocks; a failed block still reloads '
      'and says so (Review Focus 3)', () async {
    stubList((_) => ParticipantsPage(participants: const []));
    when(
      () => beacons.respondToJoinRequest(
        idempotencyKey: any(named: 'idempotencyKey'),
        beaconId: _bid,
        userId: any(named: 'userId'),
        accept: false,
      ),
    ).thenAnswer((_) async => beaconView(startAt: DateTime.now()));
    when(
      () => graphRepo.block(
        userId: 'u2',
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenThrow(NetworkException('offline'));
    final c = cubit(_requested);
    await c.load();

    expect(await c.declineAndBlock('u2'), isFalse);

    verify(
      () => beacons.respondToJoinRequest(
        idempotencyKey: any(named: 'idempotencyKey'),
        beaconId: _bid,
        userId: 'u2',
        accept: false,
      ),
    ).called(1);
    verify(
      () => graphRepo.block(
        userId: 'u2',
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).called(1);
    expect(lists, hasLength(2));
    expect(c.state.actionError, BeaconPeopleCubit.blockFailedCopy);
    expect(c.state.retryBlockUserId, 'u2');

    when(
      () => graphRepo.block(
        userId: 'u3',
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async => graph.Relationship());
    expect(await c.declineAndBlock('u3'), isTrue);
    expect(c.state.actionError, isNull);
  });

  test('retrying a failed block skips the decline and reuses the block key '
      '(C02)', () async {
    stubList((_) => ParticipantsPage(participants: const []));
    when(
      () => beacons.respondToJoinRequest(
        idempotencyKey: any(named: 'idempotencyKey'),
        beaconId: _bid,
        userId: 'u2',
        accept: false,
      ),
    ).thenAnswer((_) async => beaconView(startAt: DateTime.now()));
    var fail = true;
    when(
      () => graphRepo.block(
        userId: 'u2',
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async {
      if (fail) throw NetworkException('offline');
      return graph.Relationship();
    });
    final pending = PendingBeaconBlocks();
    var c = cubit(_requested, pending: pending);
    await c.load();

    expect(await c.declineAndBlock('u2'), isFalse);
    expect(
      c.state.actionError,
      'Request declined, but blocking failed. '
      'Retry block?',
    );
    await c.close();
    // A snackbar on the previous screen may still hold this callback.
    expect(await c.retryBlock('u2'), isFalse);
    c = cubit(_requested, pending: pending);
    expect(c.state.pendingBlocks, contains('u2'));
    fail = false;
    expect(await c.retryBlock('u2'), isTrue);

    verify(
      () => beacons.respondToJoinRequest(
        idempotencyKey: any(named: 'idempotencyKey'),
        beaconId: _bid,
        userId: 'u2',
        accept: false,
      ),
    ).called(1);
    final keys = verify(
      () => graphRepo.block(
        userId: 'u2',
        idempotencyKey: captureAny(named: 'idempotencyKey'),
      ),
    ).captured;
    expect(keys, hasLength(2));
    expect(keys[1], keys[0]);
    expect(c.state.actionError, isNull);
    expect(c.state.retryBlockUserId, isNull);
  });

  test('a failed block stays pending in state until it succeeds; a '
      'rate limit adds its hint (C02)', () async {
    stubList(
      (_) => ParticipantsPage(participants: [participant(userId: 'u2')]),
    );
    when(
      () => beacons.respondToJoinRequest(
        idempotencyKey: any(named: 'idempotencyKey'),
        beaconId: _bid,
        userId: any(named: 'userId'),
        accept: false,
      ),
    ).thenAnswer((_) async => beaconView(startAt: DateTime.now()));
    Object? failure = const RateLimitedException(
      'slow',
      retryAfter: Duration(hours: 3),
      limitName: 'x_daily',
    );
    when(
      () => graphRepo.block(
        userId: 'u2',
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async {
      if (failure != null) throw failure as AppException;
      return graph.Relationship();
    });
    final c = cubit(_requested);
    await c.load();

    expect(await c.declineAndBlock('u2'), isFalse);
    expect(c.state.actionError, startsWith(BeaconPeopleCubit.blockFailedCopy));
    expect(c.state.actionError, contains('limit'));
    expect(c.state.pendingBlocks.keys, ['u2']);

    // A later unrelated action clears the message but not the pending block.
    expect(await c.decline('u9'), isTrue);
    expect(c.state.actionError, isNull);
    expect(c.state.pendingBlocks.keys, ['u2']);

    failure = null;
    expect(await c.retryBlock('u2'), isTrue);
    expect(c.state.pendingBlocks, isEmpty);
    expect(c.state.retryBlockUserId, isNull);
  });

  test(
    'a decline answered not_requested still goes on to block (C02)',
    () async {
      stubList((_) => ParticipantsPage(participants: const []));
      when(
        () => beacons.respondToJoinRequest(
          idempotencyKey: any(named: 'idempotencyKey'),
          beaconId: _bid,
          userId: 'u2',
          accept: false,
        ),
      ).thenThrow(StateConflictException('not_requested'));
      when(
        () => graphRepo.block(
          userId: 'u2',
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer((_) async => graph.Relationship());
      final c = cubit(_requested);
      await c.load();

      expect(await c.declineAndBlock('u2'), isTrue);

      verify(
        () => graphRepo.block(
          userId: 'u2',
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).called(1);
    },
  );

  test('remove sends the user and reloads', () async {
    stubList(
      (_) => ParticipantsPage(participants: [participant(userId: 'u2')]),
    );
    when(
      () => beacons.removeParticipant(
        idempotencyKey: any(named: 'idempotencyKey'),
        beaconId: _bid,
        userId: 'u2',
      ),
    ).thenAnswer((_) async => beaconView(startAt: DateTime.now()));
    final c = cubit(_accepted);
    await c.load();

    expect(await c.remove('u2'), isTrue);

    verify(
      () => beacons.removeParticipant(
        idempotencyKey: any(named: 'idempotencyKey'),
        beaconId: _bid,
        userId: 'u2',
      ),
    ).called(1);
    expect(lists, hasLength(2));
  });
}
