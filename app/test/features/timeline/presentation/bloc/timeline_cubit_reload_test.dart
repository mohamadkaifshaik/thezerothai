import 'dart:async';

import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/features/timeline/presentation/bloc/timeline_cubit.dart';
import 'package:dzeroth/features/timeline/presentation/bloc/timeline_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/fixtures/timeline_fixtures.dart';

/// `reloadFromServer`: the stored rows are forgotten first, then page one is
/// read again and replaces what is shown (new rows are not held back).
void main() {
  final feed = FeedKey.community('1234567890123456789');
  late MockTimelineRepository timeline;
  late MockPostsRepository posts;
  late TimelineCubit cubit;

  setUp(() {
    timeline = MockTimelineRepository();
    posts = MockPostsRepository();
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
    when(() => timeline.sinceRefresh(feed)).thenReturn(null);
    when(() => timeline.sinceRefreshAttempt(feed)).thenReturn(null);
    when(() => timeline.rateLimitedFor()).thenReturn(null);
    when(() => timeline.cached(feed))
        .thenAnswer((_) async => snapshotOf([2, 1]));
    when(() => timeline.forgetFeed(feed)).thenAnswer((_) async {});
    cubit = TimelineCubit(feed: feed, timeline: timeline, posts: posts);
  });

  tearDown(() => cubit.close());

  List<String> ids(TimelineState s) => [
    for (final e in s.entries)
      if (e.postView != null) e.postView!.post.postId,
  ];

  test('forgets the feed, then shows the fresh first page', () async {
    when(() => timeline.refresh(feed))
        .thenAnswer((_) async => snapshotOf([2, 1]));
    await cubit.load();
    when(() => timeline.refresh(feed))
        .thenAnswer((_) async => snapshotOf([3, 2]));

    await cubit.reloadFromServer();

    verifyInOrder([
      () => timeline.forgetFeed(feed),
      () => timeline.refresh(feed),
    ]);
    expect(ids(cubit.state), [postId(3), postId(2)]);
    expect(cubit.state.refreshing, isFalse);
  });

  test('a failed read keeps the rows on screen', () async {
    when(() => timeline.refresh(feed))
        .thenAnswer((_) async => snapshotOf([2, 1]));
    await cubit.load();
    when(() => timeline.refresh(feed)).thenThrow(Exception('offline'));

    await cubit.reloadFromServer();

    expect(ids(cubit.state), [postId(2), postId(1)]);
    expect(cubit.state.refreshing, isFalse);
  });

  test(
    'asked during a running refresh, it waits for it and reads page one',
    () async {
      when(() => timeline.refresh(feed))
          .thenAnswer((_) async => snapshotOf([2, 1]));
      await cubit.load();
      final running = Completer<TimelineSnapshot>();
      when(() => timeline.refresh(feed)).thenAnswer((_) => running.future);
      final auto = cubit.refresh();
      expect(cubit.state.refreshing, isTrue);

      final reload = cubit.reloadFromServer();
      await pumpEventQueue();
      // Nothing is forgotten under the running refresh.
      verifyNever(() => timeline.forgetFeed(feed));

      when(() => timeline.refresh(feed))
          .thenAnswer((_) async => snapshotOf([5, 4]));
      running.complete(snapshotOf([3, 2, 1]));
      await auto;
      await reload;

      verifyInOrder([
        () => timeline.forgetFeed(feed),
        () => timeline.refresh(feed),
      ]);
      expect(ids(cubit.state), [postId(5), postId(4)]);
      expect(cubit.state.refreshing, isFalse);
    },
  );
}
