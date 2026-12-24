import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fixtures/posts_fixtures.dart';

void main() {
  late AppDatabase db;
  late TimelineStore store;
  const home = FeedKey.home();

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    store = TimelineStore(db);
  });
  tearDown(() => db.close());

  Future<void> insertPost(int n) {
    return db
        .into(db.timelineItemEntries)
        .insert(
          TimelineItemEntriesCompanion.insert(
            feedKey: home.value,
            itemKey: postId(n),
            sortKey: postId(n),
            payload: Value(Uint8List.fromList(postView(n).writeToBuffer())),
          ),
        );
  }

  Future<void> insertGap(int n) {
    return db
        .into(db.timelineItemEntries)
        .insert(
          TimelineItemEntriesCompanion.insert(
            feedKey: home.value,
            itemKey: 'gap:${postId(n)}',
            sortKey: postId(n),
            gapToken: const Value('g'),
          ),
        );
  }

  Future<TimelineSnapshot> refreshEmpty() async {
    await store.applyRefresh(
      home,
      posts: const [],
      sinceToken: 's',
      gapPageToken: '',
      session: store.session,
    );
    return store.read(home);
  }

  test('a cut also removes gap rows below it', () async {
    for (var n = 1100; n > 0; n--) {
      await insertPost(n);
    }
    await insertGap(50);

    final snap = await refreshEmpty();

    expect(snap.posts, hasLength(kTimelineRetention));
    expect(snap.entries.any((e) => e.isGap), isFalse);
    expect(snap.olderPageToken, isEmpty);
  });

  test('a gap row above the cut survives', () async {
    for (var n = 1100; n > 0; n--) {
      await insertPost(n);
    }
    await insertGap(1050);

    final snap = await refreshEmpty();

    expect(snap.entries.where((e) => e.isGap), hasLength(1));
  });

  test('the newest post of every community feed, and of no other', () async {
    Future<void> keep(FeedKey feed, List<int> posts) => store.applyColdOpen(
      feed,
      posts: [for (final n in posts) postView(n)],
      sinceToken: 's',
      nextPageToken: '',
      session: store.session,
    );
    await keep(home, [9]);
    await keep(FeedKey.list('77'), [8]);
    await keep(FeedKey.community('77'), [5, 4]);
    await keep(FeedKey.community('78'), [2]);
    await keep(FeedKey.community('79'), []);

    expect(await store.newestCommunityPosts(), {
      '77': postId(5),
      '78': postId(2),
    });
  });

  test('writes started before endSession are dropped', () async {
    final session = store.session;
    store.endSession();
    await store.applyRefresh(
      home,
      posts: [postView(1)],
      sinceToken: 's',
      gapPageToken: '',
      session: session,
    );
    await store.clearSince(home, session: session);
    expect((await store.read(home)).entries, isEmpty);
  });

  group('retention outside a trimmed refresh', () {
    test('an untrimmed refresh keeps every row, trim cuts later', () async {
      for (var n = 1100; n > 0; n--) {
        await insertPost(n);
      }

      await store.applyRefresh(
        home,
        posts: [postView(1101)],
        sinceToken: 's',
        gapPageToken: '',
        session: store.session,
        trim: false,
      );
      expect((await store.read(home)).posts, hasLength(1101));

      await store.trim(home, session: store.session);
      expect((await store.read(home)).posts, hasLength(kTimelineRetention));
    });
  });

  test(
    'read() of a full feed (1,000 rows) stays within a time budget',
    () async {
      await store.applyRefresh(
        home,
        posts: [for (var i = kTimelineHardCap; i > 0; i--) postView(i)],
        sinceToken: 's',
        gapPageToken: '',
        session: store.session,
        trim: false,
      );
      expect((await store.read(home)).posts, hasLength(kTimelineHardCap));

      // Generous for a CI runner: a regression to per-row queries or repeated
      // decoding of every row shows up as seconds, not milliseconds.
      final watch = Stopwatch()..start();
      for (var i = 0; i < 5; i++) {
        await store.read(home);
      }
      watch.stop();
      expect(
        watch.elapsed ~/ 5,
        lessThan(const Duration(milliseconds: 750)),
        reason:
            'mean read() of $kTimelineHardCap rows took '
            '${watch.elapsed.inMilliseconds ~/ 5} ms',
      );
    },
  );

  group('removeAuthorPosts', () {
    test('drops the author\'s posts and reposts or quotes of them', () async {
      final other = FeedKey.user('u9');
      final repost = postView(3, authorId: 'u2')
        ..post.embedded = pb.EmbeddedPost(
          postId: postId(1),
          author: common.AuthorSnapshot(userId: 'muted'),
        );
      for (final feed in [home, other]) {
        await store.applyColdOpen(
          feed,
          posts: [
            postView(4, authorId: 'u2'),
            repost,
            postView(2, authorId: 'muted'),
            postView(1, authorId: 'u3'),
          ],
          sinceToken: 's',
          nextPageToken: '',
          session: store.session,
        );
      }

      await store.removeAuthorPosts(home, 'muted', session: store.session);

      expect(
        [for (final v in (await store.read(home)).posts) v.post.postId],
        [postId(4), postId(1)],
      );
      // Only the feed asked for changes.
      expect((await store.read(other)).posts, hasLength(4));
    });
  });

  group('evictUnusedFeeds', () {
    test(
      'drops feeds last loaded before the cutoff, never a kept one',
      () async {
        final old = FeedKey.user('u-old');
        final recent = FeedKey.user('u-new');
        for (final feed in [home, old, recent]) {
          await store.applyColdOpen(
            feed,
            posts: [postView(1)],
            sinceToken: 's',
            nextPageToken: '',
            session: store.session,
          );
        }
        final longAgo = DateTime.now().subtract(const Duration(days: 30));
        for (final feed in [home, old]) {
          await (db.update(db.timelineStateEntries)
                ..where((t) => t.feedKey.equals(feed.value)))
              .write(TimelineStateEntriesCompanion(updatedAt: Value(longAgo)));
        }

        await store.evictUnusedFeeds(
          before: DateTime.now().subtract(kTimelineFeedEvictionAge),
          keep: {home.value},
          session: store.session,
        );

        expect((await store.read(home)).posts, hasLength(1));
        expect((await store.read(old)).posts, isEmpty);
        expect((await store.read(old)).sinceToken, isEmpty);
        expect((await store.read(recent)).posts, hasLength(1));
      },
    );
  });

  group('decoded rows between reads', () {
    pb.PostView viewOf(TimelineSnapshot s, int n) => s.entries
        .firstWhere((e) => e.postView?.post.postId == postId(n))
        .postView!;

    test('an unchanged row reuses its decoded post', () async {
      await insertPost(1);
      await insertPost(2);

      final first = await store.read(home);
      final second = await store.read(home);

      expect(identical(viewOf(first, 1), viewOf(second, 1)), isTrue);
      expect(identical(viewOf(first, 2), viewOf(second, 2)), isTrue);
    });

    test('a row whose bytes changed is decoded again', () async {
      await insertPost(1);
      await insertPost(2);
      final first = await store.read(home);

      await store.patchEngagement(
        postId: postId(1),
        session: store.session,
        likeCount: 42,
      );
      final second = await store.read(home);

      expect(identical(viewOf(first, 1), viewOf(second, 1)), isFalse);
      expect(viewOf(second, 1).post.likeCount.toInt(), 42);
      expect(identical(viewOf(first, 2), viewOf(second, 2)), isTrue);
    });

    test('a new session decodes every row again', () async {
      await insertPost(1);
      final first = await store.read(home);

      store.endSession();
      final second = await store.read(home);

      expect(identical(viewOf(first, 1), viewOf(second, 1)), isFalse);
      expect(viewOf(second, 1), viewOf(first, 1));
    });

    test('only the most recent feeds keep their rows', () async {
      await insertPost(1);
      final first = await store.read(home);
      for (var i = 0; i < kDecodedFeedCacheSize; i++) {
        await store.read(FeedKey.user('u$i'));
      }

      final second = await store.read(home);

      expect(identical(viewOf(first, 1), viewOf(second, 1)), isFalse);
    });
  });
}
