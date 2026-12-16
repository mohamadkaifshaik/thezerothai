import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/features/timeline/presentation/bloc/timeline_cubit.dart';
import 'package:dzeroth/features/timeline/presentation/bloc/timeline_state.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/fixtures/timeline_fixtures.dart';

void main() {
  const feed = FeedKey.home();
  late MockTimelineRepository timeline;
  late MockPostsRepository posts;
  late StreamController<String> removed;
  late TimelineCubit cubit;
  final deleted = <pb.PostView>[];

  List<String> ids(TimelineState s) => [
    for (final e in s.entries) e.isGap ? 'gap' : e.postView!.post.postId,
  ];
  List<String> idsOf(List<int> n) => [for (final i in n) postId(i)];

  void stubCached(TimelineSnapshot snapshot) {
    when(() => timeline.cached(feed)).thenAnswer((_) async => snapshot);
  }

  void stubRefresh(TimelineSnapshot snapshot) {
    when(() => timeline.refresh(feed)).thenAnswer((_) async => snapshot);
  }

  TimelineCubit build({String? viewer}) => TimelineCubit(
    feed: feed,
    timeline: timeline,
    posts: posts,
    viewerUserId: viewer,
    onPostDeleted: deleted.add,
  );

  setUp(() {
    deleted.clear();
    timeline = MockTimelineRepository();
    posts = MockPostsRepository();
    removed = StreamController<String>.broadcast();
    when(() => posts.removedPosts).thenAnswer((_) => removed.stream);
    when(() => timeline.sinceRefresh(feed)).thenReturn(null);
    when(() => timeline.sinceRefreshAttempt(feed)).thenReturn(null);
    when(() => timeline.rateLimitedFor()).thenReturn(null);
    cubit = build(viewer: 'me');
  });

  tearDown(() async {
    await cubit.close();
    await removed.close();
  });

  group('load', () {
    test('renders the cache, then holds new posts behind the pill', () async {
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([3, 2, 1], since: 's2'));

      await cubit.load();

      expect(ids(cubit.state), idsOf([2, 1]));
      expect(cubit.state.newPosts, 1);
      expect(cubit.state.status, TimelineStatus.ready);
      verify(() => timeline.cached(feed)).called(1);
      verify(() => timeline.refresh(feed)).called(1);

      cubit.showNewPosts();
      expect(ids(cubit.state), idsOf([3, 2, 1]));
      expect(cubit.state.newPosts, 0);
    });

    test(
      'the pill carries up to 3 distinct authors of the held posts',
      () async {
        stubCached(snapshotOf([1]));
        stubRefresh(
          TimelineSnapshot(
            sinceToken: 's2',
            entries: [
              postEntry(6, authorId: 'a'),
              postEntry(5, authorId: 'a'),
              postEntry(4, authorId: 'b'),
              postEntry(3, authorId: 'c'),
              postEntry(2, authorId: 'd'),
              postEntry(1),
            ],
          ),
        );

        await cubit.load();

        expect(cubit.state.newPosts, 5);
        expect(
          [for (final a in cubit.state.newPostAuthors) a.userId],
          ['a', 'b', 'c'],
        );
        cubit.showNewPosts();
        expect(cubit.state.newPostAuthors, isEmpty);
      },
    );

    test('an empty cache inserts the first page directly', () async {
      stubCached(const TimelineSnapshot());
      stubRefresh(snapshotOf([3, 2, 1]));

      await cubit.load();

      expect(ids(cubit.state), idsOf([3, 2, 1]));
      expect(cubit.state.newPosts, 0);
    });

    test('no RPC when the feed was refreshed moments ago', () async {
      stubCached(snapshotOf([2, 1]));
      when(() => timeline.sinceRefresh(feed))
          .thenReturn(const Duration(seconds: 20));

      await cubit.load();

      verifyNever(() => timeline.refresh(feed));
      expect(ids(cubit.state), idsOf([2, 1]));
    });

    test('a viewer id set after creation still exempts own posts', () async {
      final late = build(); // profile not loaded yet: no viewer id
      addTearDown(late.close);
      stubCached(snapshotOf([2, 1]));
      stubRefresh(
        TimelineSnapshot(
          entries: [
            postEntry(3, authorId: 'me'),
            postEntry(2),
            postEntry(1),
          ],
        ),
      );
      late.viewerUserId =
          'me'; // the Home screen sets it when the profile loads

      await late.load();

      expect(ids(late.state), idsOf([3, 2, 1]));
      expect(late.state.newPosts, 0);
    });

    test('a viewer\'s own new post is not held behind the pill', () async {
      stubCached(snapshotOf([2, 1]));
      stubRefresh(
        TimelineSnapshot(
          entries: [
            postEntry(3, authorId: 'me'),
            postEntry(2),
            postEntry(1),
          ],
        ),
      );

      await cubit.load();

      expect(ids(cubit.state), idsOf([3, 2, 1]));
      expect(cubit.state.newPosts, 0);
    });
  });

  group('new-posts pill', () {
    test('posts held before their author was muted leave the count', () async {
      stubCached(snapshotOf([2, 1]));
      stubRefresh(
        TimelineSnapshot(
          entries: [
            postEntry(4, authorId: 'muted'),
            postEntry(3, authorId: 'u2'),
            postEntry(2),
            postEntry(1),
          ],
        ),
      );
      await cubit.load();
      expect(cubit.state.newPosts, 2);

      cubit.hideAuthor('muted');

      expect(cubit.state.newPosts, 1);
      expect([for (final a in cubit.state.newPostAuthors) a.userId], ['u2']);

      cubit.restoreAuthor('muted');
      expect(cubit.state.newPosts, 2);
    });

    test('a held post removed elsewhere leaves the count', () async {
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([3, 2, 1], since: 's2'));
      await cubit.load();
      expect(cubit.state.newPosts, 1);

      removed.add(postId(3));
      await pumpEventQueue();

      expect(cubit.state.newPosts, 0);
      expect(cubit.state.newPostAuthors, isEmpty);
    });
  });

  group('removed posts (refresh removed_ids / replaced feed)', () {
    test('a removed post leaves the list and the new-posts pill', () async {
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([3, 2, 1], since: 's2'));
      await cubit.load();
      expect(cubit.state.newPosts, 1);

      // Next refresh: 3 was removed server-side (dropped from the cache).
      stubRefresh(snapshotOf([2], since: 's3'));
      await cubit.refresh();

      expect(ids(cubit.state), idsOf([2]));
      expect(cubit.state.newPosts, 0);
    });

    test(
      'a replaced feed shows only the cold page and costs one refresh',
      () async {
        stubCached(snapshotOf([2, 1]));
        stubRefresh(snapshotOf([2, 1]));
        await cubit.load();
        stubRefresh(snapshotOf([9, 8], since: 's9'));

        await cubit.refresh();

        expect(ids(cubit.state), idsOf([9, 8]));
        verify(() => timeline.refresh(feed)).called(2);
      },
    );
  });

  group('ids kept across refreshes', () {
    test('a post removed elsewhere stays hidden if a refresh brings it back',
        () async {
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([2, 1]));
      await cubit.load();

      removed.add(postId(2));
      await pumpEventQueue();
      stubRefresh(snapshotOf([1], since: 's2'));
      await cubit.refresh();
      // A slow read sends it again: still gone.
      stubRefresh(snapshotOf([2, 1], since: 's3'));
      await cubit.refresh();

      expect(ids(cubit.state), idsOf([1]));
    });

    test('past the bound, only removals still in the feed are kept',
        () async {
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([2, 1]));
      await cubit.load();

      removed.add(postId(2));
      for (var i = 0; i < TimelineCubit.kMaxTrackedIds; i++) {
        removed.add(postId(1000 + i));
      }
      await pumpEventQueue();
      await cubit.refresh();
      // 2 was still in the feed, so it is still hidden after the cut.
      expect(ids(cubit.state), idsOf([1]));
    });
  });

  group('refreshIfStale', () {
    setUp(() async {
      stubCached(snapshotOf([2, 1]));
      when(() => timeline.sinceRefresh(feed))
          .thenReturn(const Duration(seconds: 5));
      await cubit.load();
      clearInteractions(timeline);
    });

    test('20 s after the last refresh sends nothing, 61 s sends one', () async {
      when(() => timeline.sinceRefreshAttempt(feed))
          .thenReturn(const Duration(seconds: 20));
      await cubit.refreshIfStale();
      verifyNever(() => timeline.refresh(feed));

      when(() => timeline.sinceRefreshAttempt(feed))
          .thenReturn(const Duration(seconds: 61));
      stubRefresh(snapshotOf([2, 1]));
      await cubit.refreshIfStale();
      verify(() => timeline.refresh(feed)).called(1);
    });

    test('quiet refreshes double the wait, a new post resets it', () async {
      stubRefresh(snapshotOf([2, 1]));
      expect(cubit.autoRefreshWait, kAutoRefreshInterval);

      // Two automatic refreshes that bring nothing: 60 s, then 2, then 4 min.
      when(() => timeline.sinceRefreshAttempt(feed))
          .thenReturn(const Duration(seconds: 61));
      await cubit.refreshIfStale();
      expect(cubit.autoRefreshWait, const Duration(minutes: 2));
      await cubit.refreshIfStale(); // 61 s < 2 min: skipped
      verify(() => timeline.refresh(feed)).called(1);

      when(() => timeline.sinceRefreshAttempt(feed))
          .thenReturn(const Duration(minutes: 3));
      await cubit.refreshIfStale();
      expect(cubit.autoRefreshWait, const Duration(minutes: 4));

      // Capped at 8 minutes.
      when(() => timeline.sinceRefreshAttempt(feed))
          .thenReturn(const Duration(hours: 1));
      await cubit.refreshIfStale();
      await cubit.refreshIfStale();
      await cubit.refreshIfStale();
      expect(cubit.autoRefreshWait, const Duration(minutes: 8));

      // A new post brings it back to 60 s.
      stubRefresh(snapshotOf([3, 2, 1]));
      await cubit.refreshIfStale();
      expect(cubit.autoRefreshWait, kAutoRefreshInterval);
    });

    test('a pull resets the wait', () async {
      stubRefresh(snapshotOf([2, 1]));
      when(() => timeline.sinceRefreshAttempt(feed))
          .thenReturn(const Duration(hours: 1));
      await cubit.refreshIfStale();
      await cubit.refreshIfStale();
      expect(cubit.autoRefreshWait, const Duration(minutes: 4));

      await cubit.refresh();
      expect(cubit.autoRefreshWait, kAutoRefreshInterval);
    });

    test('two refreshes returning the same new post count it once', () async {
      when(() => timeline.sinceRefreshAttempt(feed)).thenReturn(null);
      stubRefresh(snapshotOf([3, 2, 1]));
      await cubit.refreshIfStale();
      await cubit.refreshIfStale();

      expect(cubit.state.newPosts, 1);
      expect(ids(cubit.state), idsOf([2, 1]));
    });

    test('a pull shows new posts directly and clears the pill', () async {
      when(() => timeline.sinceRefreshAttempt(feed)).thenReturn(null);
      stubRefresh(snapshotOf([3, 2, 1]));
      await cubit.refreshIfStale();
      expect(cubit.state.newPosts, 1);

      stubRefresh(snapshotOf([4, 3, 2, 1]));
      await cubit.refresh();

      expect(ids(cubit.state), idsOf([4, 3, 2, 1]));
      expect(cubit.state.newPosts, 0);
    });

    test(
      'past the retention size it still refreshes, keeping every row',
      () async {
        final big = snapshotOf([
          for (var i = kTimelineRetention; i >= 1; i--) i,
        ]);
        stubCached(big);
        final other = build();
        addTearDown(other.close);
        when(() => timeline.sinceRefreshAttempt(feed)).thenReturn(null);
        stubRefresh(big);
        await other.load();
        clearInteractions(timeline);
        when(
          () => timeline.refresh(feed, trim: false),
        ).thenAnswer((_) async => big);

        await other.refreshIfStale();

        verify(() => timeline.refresh(feed, trim: false)).called(1);
        verifyNever(() => timeline.refresh(feed));

        // A pull may cut: the user is at the top.
        await other.refresh();
        verify(() => timeline.refresh(feed)).called(1);
      },
    );

    test('a pull while an automatic refresh runs waits for it, then asks '
        'again and shows the new posts in place', () async {
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([2, 1], since: 's1'));
      await cubit.load();
      clearInteractions(timeline);

      final running = Completer<TimelineSnapshot>();
      when(() => timeline.refresh(feed)).thenAnswer((_) => running.future);
      final automatic = cubit.refreshIfStale();
      expect(cubit.state.refreshing, isTrue);

      var pulled = false;
      final pull = cubit.refresh().then((_) => pulled = true);
      await pumpEventQueue();
      expect(pulled, isFalse, reason: 'the pull waits for the running one');

      running.complete(snapshotOf([3, 2, 1], since: 's2'));
      await automatic;
      await pull;

      expect(ids(cubit.state), idsOf([3, 2, 1]));
      expect(cubit.state.newPosts, 0);
      expect(cubit.state.refreshing, isFalse);
      // The automatic refresh, then the pull's own.
      verify(() => timeline.refresh(feed)).called(2);
    });

    test('an automatic refresh while one runs is still skipped', () async {
      stubCached(snapshotOf([2, 1]));
      stubRefresh(snapshotOf([2, 1], since: 's1'));
      await cubit.load();
      clearInteractions(timeline);

      final running = Completer<TimelineSnapshot>();
      when(() => timeline.refresh(feed)).thenAnswer((_) => running.future);
      final first = cubit.refreshIfStale();
      final second = cubit.refreshIfStale();
      running.complete(snapshotOf([2, 1], since: 's2'));
      await Future.wait([first, second]);

      // The first automatic refresh only.
      verify(() => timeline.refresh(feed)).called(1);
    });
  });

  group('rate limiting', () {
    test(
      'a daily limit keeps the cache under a notice and stops asking',
      () async {
        stubCached(snapshotOf([2, 1], older: 'o1'));
        const daily = RateLimitedException(
          'limited',
          retryAfter: Duration(hours: 2),
          limitName: 'search_daily',
        );
        when(() => timeline.refresh(feed)).thenAnswer((_) async => throw daily);

        await cubit.load();

        expect(cubit.state.status, TimelineStatus.ready);
        expect(ids(cubit.state), idsOf([2, 1]));
        expect(cubit.state.notice, isA<RateLimitedException>());
        expect((cubit.state.notice! as RateLimitedException).isDaily, isTrue);

        // The repository now reports the hold: no RPC is sent before it ends.
        when(() => timeline.rateLimitedFor()).thenReturn(
          const RateLimitedException(
            'limited',
            retryAfter: Duration(hours: 2),
            limitName: 'search_daily',
          ),
        );
        clearInteractions(timeline);
        await cubit.refreshIfStale();
        await cubit.refresh();
        await cubit.loadMore();
        verifyNever(() => timeline.refresh(feed));
        verifyNever(() => timeline.loadOlder(feed));
      },
    );

    test('with nothing cached it is a blocking error', () async {
      stubCached(const TimelineSnapshot());
      when(() => timeline.refresh(feed))
          .thenAnswer((_) async => throw const NetworkException('offline'));

      await cubit.load();

      expect(cubit.state.status, TimelineStatus.error);
      expect(cubit.state.error, isA<NetworkException>());
    });

    test('a later successful refresh clears the notice', () async {
      stubCached(snapshotOf([2, 1]));
      when(() => timeline.refresh(feed))
          .thenAnswer((_) async => throw const NetworkException('offline'));
      await cubit.load();
      expect(cubit.state.notice, isA<NetworkException>());

      stubRefresh(snapshotOf([2, 1]));
      await cubit.refresh();

      expect(cubit.state.notice, isNull);
    });
  });

  group('older pages and gaps', () {
    setUp(() async {
      stubCached(snapshotOf([5, 4], older: 'o1'));
      when(() => timeline.sinceRefresh(feed))
          .thenReturn(const Duration(seconds: 1));
      await cubit.load();
    });

    test('loadMore appends the next page once, even if called twice', () async {
      final page = Completer<TimelineSnapshot>();
      when(() => timeline.loadOlder(feed)).thenAnswer((_) => page.future);

      final first = cubit.loadMore();
      final second = cubit.loadMore();
      expect(cubit.state.loadingMore, isTrue);
      page.complete(snapshotOf([5, 4, 3, 2]));
      await Future.wait([first, second]);

      verify(() => timeline.loadOlder(feed)).called(1);
      expect(ids(cubit.state), idsOf([5, 4, 3, 2]));
      expect(cubit.state.hasMore, isFalse);
      expect(cubit.state.loadingMore, isFalse);
    });

    test('a failed page does not retry by itself; Retry does', () async {
      when(() => timeline.loadOlder(feed))
          .thenAnswer((_) async => throw const NetworkException('offline'));
      await cubit.loadMore();
      expect(cubit.state.loadMoreFailed, isTrue);

      await cubit.loadMore();
      verify(() => timeline.loadOlder(feed)).called(1);

      when(() => timeline.loadOlder(feed))
          .thenAnswer((_) async => snapshotOf([5, 4, 3]));
      await cubit.retryLoadMore();
      expect(ids(cubit.state), idsOf([5, 4, 3]));
      expect(cubit.state.loadMoreFailed, isFalse);
    });

    test('fillGap sends one call and the gap row is replaced', () async {
      final gap = gapEntry(4);
      stubCached(snapshotOf([5, 4], gapAfter: {4: gap}));
      final other = build();
      addTearDown(other.close);
      await other.load();
      expect(ids(other.state), [postId(5), postId(4), 'gap']);

      when(() => timeline.fillGap(feed, gap.itemKey))
          .thenAnswer((_) async => snapshotOf([5, 4, 3, 2]));
      await other.fillGap(gap.itemKey);

      verify(() => timeline.fillGap(feed, gap.itemKey)).called(1);
      expect(ids(other.state), idsOf([5, 4, 3, 2]));
      expect(other.state.loadingGapKey, isNull);
    });
  });

  group('local changes', () {
    setUp(() async {
      stubCached(
        TimelineSnapshot(
          entries: [
            postEntry(3, authorId: 'a'),
            postEntry(2),
            postEntry(1),
          ],
        ),
      );
      when(() => timeline.sinceRefresh(feed))
          .thenReturn(const Duration(seconds: 1));
      await cubit.load();
    });

    test('hideAuthor and restoreAuthor (D6) work without a refetch', () {
      cubit.hideAuthor('a');
      expect(ids(cubit.state), idsOf([2, 1]));

      cubit.restoreAuthor('a');
      expect(ids(cubit.state), idsOf([3, 2, 1]));
      verifyNever(() => timeline.refresh(feed));
    });

    test(
      'hideAuthor also hides reposts and quotes of that author (D13)',
      () async {
        final repost = pb.PostView(
          post: pb.Post(
            postId: postId(4),
            kind: PostKind.POST_KIND_REPOST,
            author: common.AuthorSnapshot(userId: 'u1', handle: 'hu1'),
            embedded: pb.EmbeddedPost(
              postId: postId(9),
              author: common.AuthorSnapshot(userId: 'blocked'),
            ),
          ),
        );
        stubCached(
          TimelineSnapshot(
            entries: [
              TimelineEntry.post(postId(4), postId(4), repost),
              postEntry(2),
            ],
          ),
        );
        await cubit.reloadFromCache();
        expect(ids(cubit.state), idsOf([4, 2]));

        cubit.hideAuthor('blocked');
        expect(ids(cubit.state), idsOf([2]));

        cubit.restoreAuthor('blocked');
        expect(ids(cubit.state), idsOf([4, 2]));
      },
    );

    test('a post removed elsewhere leaves the list', () async {
      removed.add(postId(2));
      await Future<void>.delayed(Duration.zero);
      expect(ids(cubit.state), idsOf([3, 1]));
    });

    test('delete is optimistic, then final and reported', () async {
      final done = Completer<void>();
      when(
        () => posts.deletePost(
          postId: postId(2),
          idempotencyKey: any(named: 'idempotencyKey'),
        ),
      ).thenAnswer((_) => done.future);

      final future = cubit.deletePost(postId(2));
      expect(ids(cubit.state), idsOf([3, 1]));
      done.complete();
      await future;

      expect(ids(cubit.state), idsOf([3, 1]));
      expect(deleted.single.post.postId, postId(2));
    });

    test(
      'a failed delete restores the post and a retry reuses the key',
      () async {
        var calls = 0;
        when(
          () => posts.deletePost(
            postId: postId(2),
            idempotencyKey: any(named: 'idempotencyKey'),
          ),
        ).thenAnswer((_) async {
          calls++;
          if (calls == 1) throw const NetworkException('offline');
        });

        await expectLater(
          cubit.deletePost(postId(2)),
          throwsA(isA<NetworkException>()),
        );
        expect(ids(cubit.state), idsOf([3, 2, 1]));
        expect(deleted, isEmpty);

        await cubit.deletePost(postId(2));
        final keys = verify(
          () => posts.deletePost(
            postId: postId(2),
            idempotencyKey: captureAny(named: 'idempotencyKey'),
          ),
        ).captured;
        expect(keys, hasLength(2));
        expect(keys[0], keys[1]);
      },
    );
  });
}
