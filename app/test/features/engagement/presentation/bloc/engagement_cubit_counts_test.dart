import 'dart:async';

import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/domain/engagement_entry.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/gen/dzeroth/engagement/v1/engagement.pb.dart' as eng;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart' show PostKind;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockRepo extends Mock implements EngagementRepository {}

const _target = 'p1';

eng.PostEngagement _answer({bool liked = false, int likes = 0}) =>
    eng.PostEngagement(
      postId: _target,
      likedByViewer: liked,
      likeCount: Int64(likes),
    );

pb.PostView _row({
  PostKind kind = PostKind.POST_KIND_POST,
  bool liked = false,
  int likes = 11,
}) => pb.PostView(
  likedByViewer: liked,
  post: pb.Post(
    postId: _target,
    kind: kind,
    likeCount: Int64(likes),
    repostCount: Int64(2),
  ),
);

pb.PostCounters _counters({int likes = 0, int replies = 0}) =>
    pb.PostCounters(
      postId: _target,
      likeCount: Int64(likes),
      repostCount: Int64(2),
      replyCount: Int64(replies),
    );

void main() {
  late _MockRepo repo;
  late DateTime now;
  late EngagementCubit cubit;
  final t0 = DateTime.utc(2026, 12, 16, 10);

  setUp(() {
    repo = _MockRepo();
    now = t0;
    cubit = EngagementCubit(repository: repo, clock: () => now);
  });
  tearDown(() => cubit.close());

  void likeAnswers(eng.PostEngagement answer) => when(
    () => repo.like(
      postId: any(named: 'postId'),
      idempotencyKey: any(named: 'idempotencyKey'),
    ),
  ).thenAnswer((_) async => answer);
  void unlikeAnswers(eng.PostEngagement answer) => when(
    () => repo.unlike(
      postId: any(named: 'postId'),
      idempotencyKey: any(named: 'idempotencyKey'),
    ),
  ).thenAnswer((_) async => answer);
  void verifyUnlikeSent() => verify(
    () => repo.unlike(
      postId: _target,
      idempotencyKey: any(named: 'idempotencyKey'),
    ),
  ).called(1);

  group('rows of other kinds (audit E-06)', () {
    test(
      'a like from a REPOST row stays when the original row shows up',
      () async {
        likeAnswers(_answer(liked: true, likes: 12));
        unlikeAnswers(_answer(likes: 11));
        final repostRow = EngagementEntry.fromView(
          _row(kind: PostKind.POST_KIND_REPOST),
        );

        await cubit.setLiked(_target, liked: true, shown: repostRow);
        expect(cubit.state.entries[_target]!.likeCount, 12);

        // Long after the like, the original's own row (same server state as
        // the REPOST row stood for: not liked, 11 likes) is on screen.
        now = t0.add(const Duration(hours: 1));
        final entry = cubit.state.entries[_target]!;
        expect(entry.matches(_row(), now: now), isTrue);
        expect(entry.liked, isTrue);

        // Unliking from that row reaches the server.
        await cubit.setLiked(
          _target,
          liked: false,
          shown: EngagementEntry.fromView(_row()),
        );
        verifyUnlikeSent();
        expect(cubit.state.entries[_target]!.liked, isFalse);
      },
    );
  });

  group('cached rows just after an action (audit E-09)', () {
    test('a stale row read right after a like does not undo it', () async {
      likeAnswers(_answer(liked: true, likes: 12));
      unlikeAnswers(_answer(likes: 12));

      await cubit.setLiked(
        _target,
        liked: true,
        shown: EngagementEntry.fromView(_row()),
      );
      // Ten seconds later a row from a cache older than the like says "not
      // liked", and someone else liked it meanwhile.
      now = t0.add(const Duration(seconds: 10));
      final stale = _row(likes: 12);
      final entry = cubit.state.entries[_target]!;
      expect(entry.matches(stale, now: now), isTrue);
      expect(entry.liked, isTrue);

      // The heart shows liked, so the next tap unlikes, and it is sent.
      await cubit.setLiked(
        _target,
        liked: false,
        shown: EngagementEntry.fromView(stale),
      );
      verifyUnlikeSent();
    });
  });

  group('reply deltas (audit E-10)', () {
    test('counters asked for before the reply keep the delta', () {
      cubit.adjustReplyCount(_target, 1);
      cubit.applyLiveCounters([
        _counters(replies: 5),
      ], requestedAt: t0.subtract(const Duration(seconds: 1)));
      expect(cubit.state.replyDeltas[_target], 1);

      // The base is now known: a count that still lacks the reply keeps it,
      // one that has it drops it, however late either was asked for.
      now = t0.add(const Duration(minutes: 3));
      cubit.applyLiveCounters([_counters(replies: 5)], requestedAt: now);
      expect(cubit.state.replyDeltas[_target], 1);
      cubit.applyLiveCounters([_counters(replies: 6)], requestedAt: now);
      expect(cubit.state.replyDeltas.containsKey(_target), isFalse);
    });

    test('a count of unknown origin waits for the grace period', () {
      cubit.adjustReplyCount(_target, 1);
      final soon = t0.add(const Duration(seconds: 5));
      cubit.reconcileReplyCounts({_target: 7}, requestedAt: soon);
      expect(cubit.state.replyDeltas[_target], 1);

      final later = t0.add(EngagementCubit.replyDeltaGrace);
      cubit.reconcileReplyCounts({_target: 7}, requestedAt: later);
      expect(cubit.state.replyDeltas.containsKey(_target), isFalse);
    });

    test('a server that caught up on part of the delta keeps the rest', () {
      cubit.adjustReplyCount(_target, 1);
      cubit.adjustReplyCount(_target, 1);
      final before = t0.subtract(const Duration(seconds: 1));
      cubit.reconcileReplyCounts({_target: 3}, requestedAt: before);
      expect(cubit.state.replyDeltas[_target], 2);

      cubit.reconcileReplyCounts({_target: 4}, requestedAt: t0);
      expect(cubit.state.replyDeltas[_target], 1);
      cubit.reconcileReplyCounts({_target: 5}, requestedAt: t0);
      expect(cubit.state.replyDeltas.containsKey(_target), isFalse);
    });

    test('counts known to be current drop the delta at once', () {
      cubit.adjustReplyCount(_target, 1);
      cubit.reconcileReplyCounts({_target: 7});
      expect(cubit.state.replyDeltas.containsKey(_target), isFalse);
    });
  });

  group('live counters on an acted-on card (audit E-11)', () {
    test("show other people's likes once the hold is over", () async {
      likeAnswers(_answer(liked: true, likes: 5));
      await cubit.setLiked(
        _target,
        liked: true,
        shown: EngagementEntry.fromView(_row(likes: 4)),
      );

      // Counters asked for just after the like can predate it.
      final soon = t0.add(const Duration(seconds: 10));
      cubit.applyLiveCounters([_counters(likes: 9)], requestedAt: soon);
      expect(cubit.state.entries[_target]!.likeCount, 5);

      final later = t0.add(EngagementEntry.holdAfterAction);
      cubit.applyLiveCounters([_counters(likes: 9)], requestedAt: later);
      final entry = cubit.state.entries[_target]!;
      expect(entry.likeCount, 9);
      expect(entry.liked, isTrue);
    });

    test('never move an entry with a request in flight', () async {
      final pending = Completer<eng.PostEngagement>();
      when(
        () => repo.like(
          postId: any(named: 'postId'),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer((_) => pending.future);
      final done = cubit.setLiked(
        _target,
        liked: true,
        shown: EngagementEntry.fromView(_row(likes: 4)),
      );
      await Future<void>.delayed(Duration.zero);

      cubit.applyLiveCounters([
        _counters(likes: 9),
      ], requestedAt: t0.add(const Duration(hours: 1)));
      expect(cubit.state.entries[_target]!.likeCount, 5);

      pending.complete(_answer(liked: true, likes: 6));
      await done;
      expect(cubit.state.entries[_target]!.likeCount, 6);
    });
  });
}
