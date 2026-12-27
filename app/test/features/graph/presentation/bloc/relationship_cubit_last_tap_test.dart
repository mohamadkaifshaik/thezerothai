import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/bloc/relationship_cubit.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockGraphRepository extends Mock implements GraphRepository {}

const _uid = 'target-uid';
graph.Relationship _rel(graph.FollowState s, {bool muting = false}) =>
    graph.Relationship(userId: _uid, followState: s, muting: muting);
final _none = _rel(graph.FollowState.FOLLOW_STATE_NONE);
final _following = _rel(graph.FollowState.FOLLOW_STATE_FOLLOWING);

Matcher _shows(graph.Relationship r) => isA<graph.Relationship>()
    .having((x) => x.followState, 'followState', r.followState)
    .having((x) => x.muting, 'muting', r.muting)
    .having((x) => x.blocking, 'blocking', r.blocking);

void main() {
  late MockGraphRepository repo;
  late List<Completer<graph.Relationship>> follows;
  late List<Completer<graph.Relationship>> unfollows;

  setUp(() {
    repo = MockGraphRepository();
    follows = [];
    unfollows = [];
    when(
      () => repo.follow(
        userId: _uid,
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) {
      final c = Completer<graph.Relationship>();
      follows.add(c);
      return c.future;
    });
    when(
      () => repo.unfollow(
        userId: _uid,
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) {
      final c = Completer<graph.Relationship>();
      unfollows.add(c);
      return c.future;
    });
  });

  RelationshipCubit build() =>
      RelationshipCubit(graphRepository: repo, userId: _uid, initial: _none);

  test('Follow then Unfollow while the first is in flight: the second tap '
      'shows at once and is sent when the first answers', () async {
    final cubit = build();
    final a = cubit.follow();
    final b = cubit.unfollow();
    expect(
      cubit.state.relationship,
      _shows(_none),
      reason: 'the last tap shows',
    );
    expect(cubit.state.isUpdating, isTrue);
    expect(unfollows, isEmpty, reason: 'nothing sent until the first answers');

    follows.single.complete(_following);
    await a;
    await pumpEventQueue();
    expect(unfollows, hasLength(1));
    expect(cubit.state.relationship, _shows(_none));
    expect(cubit.state.isUpdating, isTrue);

    unfollows.single.complete(_none);
    await b;
    expect(cubit.state.relationship, _shows(_none));
    expect(cubit.state.isUpdating, isFalse);
  });

  test('Follow, Unfollow, Follow quickly sends one call: the last tap is what '
      'is already in flight', () async {
    final cubit = build();
    final a = cubit.follow();
    unawaited(cubit.unfollow());
    final c = cubit.follow();
    expect(cubit.state.relationship, _shows(_following));
    follows.single.complete(_following);
    await a;
    await c;
    expect(follows, hasLength(1));
    expect(unfollows, isEmpty);
    expect(cubit.state.relationship, _shows(_following));
    expect(cubit.state.isUpdating, isFalse);
  });

  test('a queued tap the server already satisfies is not sent', () async {
    final cubit = RelationshipCubit(
      graphRepository: repo,
      userId: _uid,
      initial: _none,
      targetIsPrivate: true,
    );
    final a = cubit.follow(); // shows Requested
    final b = cubit.unfollow(); // withdraw
    // The server says the account is not protected after all: none now
    // (say the request was already declined elsewhere).
    follows.single.complete(_none);
    await a;
    await b;
    expect(unfollows, isEmpty);
    expect(cubit.state.relationship, _shows(_none));
    expect(cubit.state.isUpdating, isFalse);
  });

  test('a failure rolls back to the last confirmed state and drops the '
      'queued tap', () async {
    final cubit = build();
    final a = cubit.follow();
    final b = cubit.unfollow();
    follows.single.completeError(const NetworkException('offline'));
    await a;
    await b;
    expect(unfollows, isEmpty);
    expect(cubit.state.relationship, _shows(_none));
    expect(cubit.state.isUpdating, isFalse);
    expect(cubit.state.error, isA<NetworkException>());
  });

  test(
    'a failed queued call rolls back to what the first call confirmed',
    () async {
      final cubit = build();
      final a = cubit.follow();
      final b = cubit.unfollow();
      follows.single.complete(_following);
      await a;
      await pumpEventQueue();
      unfollows.single.completeError(const NetworkException('offline'));
      await b;
      expect(cubit.state.relationship, _shows(_following));
      expect(cubit.state.error, isA<NetworkException>());
      expect(cubit.state.isUpdating, isFalse);
    },
  );

  test('a mute tapped during a follow is kept and sent after it', () async {
    when(
      () => repo.mute(
        userId: _uid,
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer(
      (_) async => _rel(graph.FollowState.FOLLOW_STATE_FOLLOWING, muting: true),
    );
    final cubit = build();
    final a = cubit.follow();
    final b = cubit.mute();
    expect(cubit.state.relationship.muting, isTrue);
    expect(
      cubit.state.relationship.followState,
      graph.FollowState.FOLLOW_STATE_FOLLOWING,
    );
    follows.single.complete(_following);
    await a;
    await b;
    expect(cubit.state.relationship.muting, isTrue);
    expect(cubit.state.isUpdating, isFalse);
  });

  test('a mute stays queued when the follow is tapped back', () async {
    when(
      () => repo.mute(
        userId: _uid,
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer(
      (_) async => _rel(graph.FollowState.FOLLOW_STATE_FOLLOWING, muting: true),
    );
    final cubit = build();
    addTearDown(cubit.close);
    unawaited(cubit.follow());
    unawaited(cubit.mute());
    final last = cubit.unfollow();
    final wanted = _rel(graph.FollowState.FOLLOW_STATE_NONE, muting: true);
    expect(cubit.state.relationship, _shows(wanted));

    final seen = <graph.FollowState>[];
    final sub = cubit.stream.listen(
      (s) => seen.add(s.relationship.followState),
    );
    follows.single.complete(_following);
    await pumpEventQueue();
    unfollows.single.complete(wanted);
    await last;
    await sub.cancel();
    verify(
      () => repo.mute(
        userId: _uid,
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).called(1);
    expect(cubit.state.relationship, _shows(wanted));
    expect(cubit.state.isUpdating, isFalse);
    expect(seen.toSet(), {graph.FollowState.FOLLOW_STATE_NONE});
  });
}
