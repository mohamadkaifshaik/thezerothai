import 'dart:async';

import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/features/timeline/presentation/bloc/timeline_cubit.dart';
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/fixtures/timeline_fixtures.dart';

/// Home is built from who you follow: a follow made while the feed is open
/// asks the server again (once for a burst), so the new author's posts show
/// instead of the pre-follow page ("Your timeline is empty" for a new account).
void main() {
  late MockTimelineRepository timeline;
  late MockPostsRepository posts;
  late StreamController<String> removed;
  late StreamController<RelationshipChange> changes;

  RelationshipChange follow(String uid, {int delta = 1}) => RelationshipChange(
    userId: uid,
    relationship: graph.Relationship(userId: uid),
    followDelta: delta,
  );

  setUp(() {
    timeline = MockTimelineRepository();
    posts = MockPostsRepository();
    removed = StreamController<String>.broadcast();
    changes = StreamController<RelationshipChange>.broadcast();
    when(() => posts.removedPosts).thenAnswer((_) => removed.stream);
    when(() => timeline.rateLimitedFor()).thenReturn(null);
  });

  tearDown(() async {
    await removed.close();
    await changes.close();
  });

  TimelineCubit build(FeedKey feed) {
    when(() => timeline.sinceRefresh(feed)).thenReturn(null);
    when(() => timeline.sinceRefreshAttempt(feed)).thenReturn(null);
    return TimelineCubit(
      feed: feed,
      timeline: timeline,
      posts: posts,
      viewerUserId: 'me',
      relationshipChanges: changes.stream,
    );
  }

  test('Home refreshes once after a burst of follows and shows the posts', () {
    fakeAsync((async) {
      const feed = FeedKey.home();
      final cubit = build(feed);
      var refreshes = 0;
      when(() => timeline.cached(feed))
          .thenAnswer((_) async => const TimelineSnapshot());
      when(() => timeline.refresh(feed)).thenAnswer((_) async {
        refreshes++;
        return refreshes == 1
            ? const TimelineSnapshot()
            : snapshotOf([3, 2, 1]);
      });

      unawaited(cubit.load());
      async.flushMicrotasks();
      expect(refreshes, 1);
      expect(cubit.state.entries, isEmpty);

      changes
        ..add(follow('a'))
        ..add(follow('b'));
      async.elapse(TimelineCubit.kFollowRefreshDelay);
      async.flushMicrotasks();

      expect(refreshes, 2);
      expect(
        [for (final e in cubit.state.entries) e.postView!.post.postId],
        [postId(3), postId(2), postId(1)],
      );
      unawaited(cubit.close());
      async.flushMicrotasks();
    });
  });

  test('posts from a new follow show in place, not behind the pill', () {
    fakeAsync((async) {
      const feed = FeedKey.home();
      final cubit = build(feed);
      var refreshes = 0;
      when(() => timeline.cached(feed))
          .thenAnswer((_) async => snapshotOf([1]));
      when(() => timeline.refresh(feed)).thenAnswer((_) async {
        refreshes++;
        return refreshes == 1 ? snapshotOf([1]) : snapshotOf([3, 2, 1]);
      });

      unawaited(cubit.load());
      async.flushMicrotasks();
      expect(
        [for (final e in cubit.state.entries) e.postView!.post.postId],
        [postId(1)],
      );

      changes.add(follow('a'));
      async.elapse(TimelineCubit.kFollowRefreshDelay);
      async.flushMicrotasks();

      expect(refreshes, 2);
      expect(cubit.state.newPosts, 0);
      expect(
        [for (final e in cubit.state.entries) e.postView!.post.postId],
        [postId(3), postId(2), postId(1)],
      );
      unawaited(cubit.close());
      async.flushMicrotasks();
    });
  });

  test('a mute is not a follow: no refresh', () {
    fakeAsync((async) {
      const feed = FeedKey.home();
      final cubit = build(feed);
      var refreshes = 0;
      when(() => timeline.cached(feed))
          .thenAnswer((_) async => const TimelineSnapshot());
      when(() => timeline.refresh(feed)).thenAnswer((_) async {
        refreshes++;
        return const TimelineSnapshot();
      });
      unawaited(cubit.load());
      async.flushMicrotasks();

      changes.add(
        RelationshipChange(
          userId: 'a',
          relationship: graph.Relationship(userId: 'a', muting: true),
          followDelta: 0,
        ),
      );
      async.elapse(TimelineCubit.kFollowRefreshDelay * 2);
      async.flushMicrotasks();

      expect(refreshes, 1);
      unawaited(cubit.close());
      async.flushMicrotasks();
    });
  });

  test('another feed (a List) ignores follows', () {
    fakeAsync((async) {
      final feed = FeedKey.list('l1');
      final cubit = build(feed);
      var refreshes = 0;
      when(() => timeline.cached(feed))
          .thenAnswer((_) async => const TimelineSnapshot());
      when(() => timeline.refresh(feed)).thenAnswer((_) async {
        refreshes++;
        return const TimelineSnapshot();
      });
      unawaited(cubit.load());
      async.flushMicrotasks();

      changes.add(follow('a'));
      async.elapse(TimelineCubit.kFollowRefreshDelay * 2);
      async.flushMicrotasks();

      expect(refreshes, 1);
      unawaited(cubit.close());
      async.flushMicrotasks();
    });
  });
}
