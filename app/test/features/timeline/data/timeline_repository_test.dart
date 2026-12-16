import 'dart:async';

import 'package:connectrpc/connect.dart' as connect;
import 'package:drift/native.dart';
import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/posts/domain/posts_feature_flag.dart';
import 'package:dzeroth/features/timeline/data/timeline_repository.dart';
import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart'
    as communities_pb;
import 'package:dzeroth/gen/dzeroth/lists/v1/lists.pb.dart' as lists_pb;
import 'package:dzeroth/gen/dzeroth/timeline/v1/timeline.pb.dart' as tl;
import 'package:dzeroth/shared/media/media_link_expiry.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes/fake_transport.dart';
import '../../../support/fixtures/posts_fixtures.dart';

const _home = '/dzeroth.timeline.v1.TimelineService/GetHomeTimeline';
const _user = '/dzeroth.timeline.v1.TimelineService/GetUserTimeline';

void main() {
  late AppDatabase db;
  late TimelineStore store;
  late FakeTransport transport;
  late TimelineRepository repo;
  late PostsFeatureGate gate;
  var postsOn = true;

  // When set, the next transport call waits for it (a request kept in flight).
  Completer<void>? hold;

  // Requests seen, and the queue of scripted answers per procedure.
  late List<Object> requests;
  late Map<String, List<Object>> script;

  void giveHome(
    List<int> ids, {
    String next = '',
    String since = '',
    String gap = '',
    List<int> removed = const [],
  }) {
    script[_home]!.add(
      tl.GetHomeTimelineResponse(
        posts: [for (final id in ids) postView(id)],
        nextPageToken: next,
        sinceToken: since,
        gapPageToken: gap,
        removedIds: [for (final id in removed) postId(id)],
      ),
    );
  }

  setUp(() {
    postsOn = true;
    db = AppDatabase.forTesting(NativeDatabase.memory());
    store = TimelineStore(db);
    requests = [];
    script = {_home: [], _user: []};
    hold = null;
    transport = FakeTransport((procedure, input) async {
      requests.add(input);
      final wait = hold;
      hold = null;
      if (wait != null) await wait.future;
      final queue = script[procedure]!;
      if (queue.isEmpty) throw StateError('unscripted call to $procedure');
      final next = queue.removeAt(0);
      if (next is Exception) throw next;
      return next;
    });
    gate = PostsFeatureGate(isPostsEnabled: () => postsOn);
    repo = TimelineRepository(
      apiClient: ApiClient.withTransport(transport),
      store: store,
      gate: gate,
    );
  });

  tearDown(() => db.close());

  List<String> ids(TimelineSnapshot s) => [
    for (final e in s.entries) e.isGap ? 'gap' : e.postView!.post.postId,
  ];
  List<String> idsOf(List<int> n) => [for (final i in n) postId(i)];

  const home = FeedKey.home();

  group('saved rows with expired media links', () {
    String link(DateTime issued) {
      final stamp = issued
          .toUtc()
          .toIso8601String()
          .replaceAll(RegExp(r'[-:]'), '')
          .replaceAll(RegExp(r'\.\d+'), '');
      return 'https://storage.googleapis.com/dzeroth-dev-media/m/'
          '0123823687679856640.jpg?X-Goog-Date=$stamp&X-Goog-Expires=1800';
    }

    void giveHomeWithAvatar(List<int> ids, String avatar, String since) {
      script[_home]!.add(
        tl.GetHomeTimelineResponse(
          posts: [
            for (final id in ids) postView(id)..post.author.avatarUrl = avatar,
          ],
          sinceToken: since,
        ),
      );
    }

    test('a refresh rebuilds the feed from page one instead of sending '
        'since_token', () async {
      final old = DateTime.now().subtract(const Duration(hours: 9));
      giveHomeWithAvatar([5, 4], link(old), 's1');
      await repo.refresh(home);
      giveHome([6, 5], since: 's2');

      final snapshot = await repo.refresh(home);

      final sent = requests.whereType<tl.GetHomeTimelineRequest>().toList();
      expect(sent.last.sinceToken, isEmpty);
      expect(ids(snapshot), idsOf([6, 5]));
    });

    test('links that still work keep the since_token refresh', () async {
      giveHomeWithAvatar([5, 4], link(DateTime.now()), 's1');
      await repo.refresh(home);
      giveHome([6], since: 's2');

      final snapshot = await repo.refresh(home);

      final sent = requests.whereType<tl.GetHomeTimelineRequest>().toList();
      expect(sent.last.sinceToken, 's1');
      expect(ids(snapshot), idsOf([6, 5, 4]));
    });

    group('an automatic refresh deep in the feed (trim false)', () {
      List<int> range(int from, int to) => [
        for (var i = from; i > to; i--) i,
      ];

      setUp(() async {
        // 600 saved rows (past the retention size) whose links ran out.
        final old = DateTime.now().subtract(const Duration(hours: 9));
        script[_home]!.add(
          tl.GetHomeTimelineResponse(
            posts: [
              for (final id in range(600, 0))
                postView(id)..post.author.avatarUrl = link(old),
            ],
            nextPageToken: 'older1',
            sinceToken: 's1',
          ),
        );
        await repo.refresh(home);
        requests.clear();
      });

      test('keeps every row the user is reading and rewrites the ones page '
          'one carries again', () async {
        giveHome([601], since: 's2');
        giveHomeWithAvatar([601, 600, 599], link(DateTime.now()), 's3');

        final snapshot = await repo.refresh(home, trim: false);

        final sent = requests.whereType<tl.GetHomeTimelineRequest>().toList();
        expect(sent, hasLength(2));
        expect(sent.first.sinceToken, 's1');
        expect(sent.last.sinceToken, isEmpty);
        expect(sent.last.pageToken, isEmpty);
        expect(snapshot.posts, hasLength(601));
        expect(ids(snapshot).take(3), idsOf([601, 600, 599]));
        expect(snapshot.entries.where((e) => e.isGap), isEmpty);
        expect(snapshot.sinceToken, 's2');
        expect(snapshot.olderPageToken, 'older1');
        final relinked = snapshot.posts.firstWhere(
          (v) => v.post.postId == postId(600),
        );
        expect(hasExpiredMediaLink(relinked), isFalse);
      });

      test('a failed page one keeps the refresh that landed', () async {
        giveHome([601], since: 's2');
        script[_home]!.add(
          connect.ConnectException(connect.Code.unavailable, 'down'),
        );

        final snapshot = await repo.refresh(home, trim: false);

        expect(snapshot.posts, hasLength(601));
        expect(snapshot.sinceToken, 's2');
      });

      test('a pull (trim true) still rebuilds from page one', () async {
        giveHome([601, 600], next: 'fresh', since: 's2');

        final snapshot = await repo.refresh(home);

        expect(ids(snapshot), idsOf([601, 600]));
      });
    });
  });

  group('community timeline (W5-32)', () {
    const proc = '/dzeroth.timeline.v1.TimelineService/GetCommunityTimeline';
    late ServiceFeatureGate gateC;
    late List<communities_pb.Community> seen;
    var on = true;
    var reported = 0;
    final feed = FeedKey.community('77');

    void give(
      List<int> ids, {
      String next = '',
      String since = '',
      String name = '',
    }) {
      script[proc]!.add(
        tl.GetCommunityTimelineResponse(
          posts: [for (final id in ids) postView(id)],
          nextPageToken: next,
          sinceToken: since,
          community: name.isEmpty
              ? null
              : communities_pb.Community(communityId: '77', name: name),
        ),
      );
    }

    setUp(() {
      on = true;
      reported = 0;
      seen = [];
      script[proc] = [];
      gateC = ServiceFeatureGate(
        isEnabled: () => on,
        onUnexpectedError: (_, _) => reported++,
      );
      repo = TimelineRepository(
        apiClient: ApiClient.withTransport(transport),
        store: store,
        gate: gate,
        communitiesGate: gateC,
        onCommunitySeen: seen.add,
      );
    });

    test('cold open, then a refresh sends since_token and the community id; '
        'every header is passed on; cached apart from Home', () async {
      giveHome([5, 4], since: 's1');
      await repo.refresh(home);
      requests.clear();

      give([9], since: 'c1', next: 'o1', name: 'Chess');
      await repo.refresh(feed);
      final cold = requests.single as tl.GetCommunityTimelineRequest;
      expect(cold.communityId, '77');
      expect(cold.sinceToken, isEmpty);

      requests.clear();
      give([10], since: 'c2', name: 'Chess 2');
      final snap = await repo.refresh(feed);
      final sent = requests.single as tl.GetCommunityTimelineRequest;
      expect(sent.sinceToken, 'c1');
      expect(ids(snap), idsOf([10, 9]));
      expect(seen.map((c) => c.name), ['Chess', 'Chess 2']);
      expect(ids(await repo.cached(home)), idsOf([5, 4]));
    });

    test('pinned: a first load and a refresh replace the community pins and '
        'announce them; an older page keeps them', () async {
      final changed = <String>[];
      final sub = repo.communityPinsChanged!.listen(changed.add);
      addTearDown(sub.cancel);
      String pinIds() =>
          repo.communityPins('77')!.map((v) => v.post.postId).join(',');
      expect(repo.communityPins('77'), isEmpty);

      script[proc]!.add(
        tl.GetCommunityTimelineResponse(
          posts: [postView(9)],
          sinceToken: 'c1',
          nextPageToken: 'o1',
          pinned: [postView(3), postView(2)],
        ),
      );
      await repo.refresh(feed);
      expect(pinIds(), '${postId(3)},${postId(2)}');

      give([8]); // an older page carries no pinned list
      await repo.loadOlder(feed);
      expect(pinIds(), '${postId(3)},${postId(2)}');

      give([10], since: 'c2'); // a refresh with no pins clears them
      await repo.refresh(feed);
      await Future<void>.delayed(Duration.zero);
      expect(repo.communityPins('77'), isEmpty);
      expect(changed, ['77', '77']);
    });

    test('an older page sends page_token', () async {
      give([9], since: 'c1', next: 'o1');
      await repo.refresh(feed);
      requests.clear();
      give([8]);
      await repo.loadOlder(feed);

      final sent = requests.single as tl.GetCommunityTimelineRequest;
      expect(sent.pageToken, 'o1');
      expect(sent.sinceToken, isEmpty);
    });

    test('with the communities flag off no RPC is sent', () async {
      on = false;
      await expectLater(
        repo.refresh(feed),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(requests, isEmpty);
    });

    test('UNIMPLEMENTED is "not available yet": not reported, the gate '
        'stays on, typed with the communities feature', () async {
      script[proc]!.add(
        connect.ConnectException(connect.Code.unimplemented, 'nope'),
      );

      await expectLater(
        repo.refresh(feed),
        throwsA(
          isA<FeatureDisabledException>().having(
            (e) => e.feature,
            'feature',
            'communities',
          ),
        ),
      );
      expect(gateC.enabled, isTrue);
      expect(reported, 0);
    });

    test('without a communities gate the feed is "not available": no RPC, '
        'never the user-timeline path', () async {
      final bare = TimelineRepository(
        apiClient: ApiClient.withTransport(transport),
        store: store,
        gate: gate,
      );
      await expectLater(
        bare.refresh(feed),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(requests, isEmpty);
    });

    test('NOT_FOUND forgets the cached feed', () async {
      give([9], since: 'c1');
      await repo.refresh(feed);
      script[proc]!.add(
        connect.ConnectException(connect.Code.notFound, 'gone'),
      );

      await expectLater(repo.refresh(feed), throwsA(isA<NotFoundException>()));

      expect((await repo.cached(feed)).entries, isEmpty);
    });
  });

  group('list timeline (W5-12)', () {
    const listProc = '/dzeroth.timeline.v1.TimelineService/GetListTimeline';
    late ServiceFeatureGate listsGate;
    late List<lists_pb.ListInfo> seen;
    var listsOn = true;
    var reported = 0;
    final feed = FeedKey.list('77');

    void giveList(
      List<int> ids, {
      String next = '',
      String since = '',
      String name = '',
    }) {
      script[listProc]!.add(
        tl.GetListTimelineResponse(
          posts: [for (final id in ids) postView(id)],
          nextPageToken: next,
          sinceToken: since,
          list: name.isEmpty
              ? null
              : lists_pb.ListInfo(listId: '77', name: name),
        ),
      );
    }

    setUp(() {
      listsOn = true;
      reported = 0;
      seen = [];
      script[listProc] = [];
      listsGate = ServiceFeatureGate(
        isEnabled: () => listsOn,
        onUnexpectedError: (_, _) => reported++,
      );
      repo = TimelineRepository(
        apiClient: ApiClient.withTransport(transport),
        store: store,
        gate: gate,
        listsGate: listsGate,
        onListSeen: seen.add,
      );
    });

    test('a list feed forgotten after its members changed starts again from '
        'page one, at once', () async {
      giveList([], since: 'empty-list');
      await repo.refresh(feed);
      // A member was added: the feed's old "newer than" marker is useless.
      await repo.forgetFeed(feed);
      giveList([9, 8], since: 'l2');

      final snapshot = await repo.refresh(feed);

      final sent = requests.whereType<tl.GetListTimelineRequest>().toList();
      expect(sent.last.sinceToken, isEmpty);
      expect(ids(snapshot), idsOf([9, 8]));
    });

    test('a list feed saved empty with a since_token (before this fix) '
        'starts again from page one', () async {
      giveList([], since: 'stuck');
      await repo.refresh(feed);
      expect(ids(await repo.cached(feed)), isEmpty);
      giveList([9, 8], since: 'l2');

      final snapshot = await repo.refresh(feed);

      final sent = requests.whereType<tl.GetListTimelineRequest>().toList();
      expect(sent.last.sinceToken, isEmpty);
      expect(ids(snapshot), idsOf([9, 8]));
    });

    test('a refresh already running when the feed is forgotten does not write '
        'its old marker back', () async {
      giveList([9], since: 'old-marker');
      final gate = hold = Completer<void>();
      final running = repo.refresh(feed);
      await pumpEventQueue();

      final forgotten = repo.forgetFeed(feed);
      gate.complete();
      await running;
      await forgotten;

      expect(ids(await repo.cached(feed)), isEmpty);
      giveList([9, 8], since: 'new-marker');
      await repo.refresh(feed);
      final sent = requests.whereType<tl.GetListTimelineRequest>().toList();
      expect(sent.last.sinceToken, isEmpty);
    });

    test('a list feed is cached apart from Home', () async {
      giveHome([5, 4], since: 's1');
      await repo.refresh(home);
      giveList([9], since: 'l1', name: 'Friends');
      await repo.refresh(feed);

      expect(ids(await repo.cached(feed)), idsOf([9]));
      expect(ids(await repo.cached(home)), idsOf([5, 4]));
    });

    test('cold open, then a refresh sends since_token and the list id; '
        'every list header is passed on', () async {
      giveList([9], since: 'l1', next: 'o1', name: 'Friends');
      await repo.refresh(feed);
      final cold = requests.single as tl.GetListTimelineRequest;
      expect(cold.listId, '77');
      expect(cold.sinceToken, isEmpty);

      requests.clear();
      giveList([10], since: 'l2', name: 'Friends 2');
      final snap = await repo.refresh(feed);

      final sent = requests.single as tl.GetListTimelineRequest;
      expect(sent.sinceToken, 'l1');
      expect(sent.listId, '77');
      expect(ids(snap), idsOf([10, 9]));
      expect(seen.map((l) => l.name), ['Friends', 'Friends 2']);
    });

    test('an older page sends page_token', () async {
      giveList([9], since: 'l1', next: 'o1');
      await repo.refresh(feed);
      requests.clear();
      giveList([8], next: '');
      await repo.loadOlder(feed);

      final sent = requests.single as tl.GetListTimelineRequest;
      expect(sent.pageToken, 'o1');
      expect(sent.sinceToken, isEmpty);
    });

    test('with the lists flag off no RPC is sent', () async {
      listsOn = false;
      await expectLater(
        repo.refresh(feed),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(requests, isEmpty);
    });

    test('UNIMPLEMENTED is "not available yet": not reported, the shared '
        'lists gate stays on', () async {
      script[listProc]!.add(
        connect.ConnectException(connect.Code.unimplemented, 'nope'),
      );

      await expectLater(
        repo.refresh(feed),
        throwsA(
          isA<FeatureDisabledException>().having(
            (e) => e.feature,
            'feature',
            'lists',
          ),
        ),
      );
      expect(listsGate.enabled, isTrue);
      expect(reported, 0);
    });

    test(
      'without a lists gate a list feed is "not available", no RPC',
      () async {
        final bare = TimelineRepository(
          apiClient: ApiClient.withTransport(transport),
          store: store,
          gate: gate,
        );
        await expectLater(
          bare.refresh(feed),
          throwsA(isA<FeatureDisabledException>()),
        );
        expect(requests, isEmpty);
      },
    );

    test('NOT_FOUND forgets the cached list', () async {
      giveList([9], since: 'l1');
      await repo.refresh(feed);
      script[listProc]!.add(
        connect.ConnectException(connect.Code.notFound, 'gone'),
      );

      await expectLater(repo.refresh(feed), throwsA(isA<NotFoundException>()));

      expect((await repo.cached(feed)).entries, isEmpty);
    });
  });

  group('cold start and first refresh', () {
    test('first refresh stores items, since and scroll token', () async {
      giveHome([5, 4], next: 'older1', since: 's1');

      final snap = await repo.refresh(home);

      expect(ids(snap), idsOf([5, 4]));
      expect(snap.sinceToken, 's1');
      expect(snap.olderPageToken, 'older1');
      final sent = requests.single as tl.GetHomeTimelineRequest;
      expect(sent.sinceToken, isEmpty);
      expect(sent.pageToken, isEmpty);
    });

    test('a cached feed renders offline with no network call', () async {
      giveHome([5, 4], since: 's1');
      await repo.refresh(home);
      requests.clear();

      // A new session: same database, transport that fails if touched.
      final offline = TimelineRepository(
        apiClient: ApiClient.withTransport(
          FakeTransport((_, _) async => throw StateError('network touched')),
        ),
        store: TimelineStore(db),
        gate: gate,
      );
      final snap = await offline.cached(home);

      expect(ids(snap), idsOf([5, 4]));
      expect(snap.sinceToken, 's1');
      expect(requests, isEmpty);
    });
  });

  group('refresh merge', () {
    setUp(() async {
      giveHome([5, 4, 3], next: 'older1', since: 's1');
      await repo.refresh(home);
      requests.clear();
    });

    test('sends the stored since_token and nothing else', () async {
      giveHome([6], since: 's2');
      await repo.refresh(home);
      final sent = requests.single as tl.GetHomeTimelineRequest;
      expect(sent.sinceToken, 's1');
      expect(sent.pageToken, isEmpty);
    });

    test('a post already cached is held once, at its sort position', () async {
      // Settle window repeats 5 and carries an updated copy of it.
      script[_home]!.add(
        tl.GetHomeTimelineResponse(
          posts: [
            postView(6),
            postView(5, text: 'edited copy'),
          ],
          sinceToken: 's2',
        ),
      );

      final snap = await repo.refresh(home);

      expect(ids(snap), idsOf([6, 5, 4, 3]));
      expect(snap.sinceToken, 's2');
      expect(snap.entries[1].postView!.post.text, 'edited copy');
      expect(snap.olderPageToken, 'older1');
    });

    test('an empty response keeps the stored since_token', () async {
      giveHome(const [], since: '');
      final snap = await repo.refresh(home);
      expect(snap.sinceToken, 's1');
      expect(ids(snap), idsOf([5, 4, 3]));
    });

    test('gap_page_token persists a gap row between new and old', () async {
      giveHome([20, 19], since: 's2', gap: 'gap1');

      final snap = await repo.refresh(home);

      expect(ids(snap), [
        ...idsOf([20, 19]),
        'gap',
        ...idsOf([5, 4, 3]),
      ]);
      final gap = snap.entries.firstWhere((e) => e.isGap);
      expect(gap.gapToken, 'gap1');

      // Survives a restart.
      final again = await TimelineStore(db).read(home);
      expect(ids(again), ids(snap));
    });

    test('filling a gap merges until a cached post is reached', () async {
      giveHome([20, 19], since: 's2', gap: 'gap1');
      final withGap = await repo.refresh(home);
      final gapKey = withGap.entries.firstWhere((e) => e.isGap).itemKey;
      requests.clear();

      // First gap page: all new, more below -> gap moves down.
      giveHome([15, 14], next: 'gap2');
      var snap = await repo.fillGap(home, gapKey);
      expect(ids(snap), [
        ...idsOf([20, 19, 15, 14]),
        'gap',
        ...idsOf([5, 4, 3]),
      ]);
      expect((requests.single as tl.GetHomeTimelineRequest).pageToken, 'gap1');
      expect(snap.entries.firstWhere((e) => e.isGap).gapToken, 'gap2');

      // Second page reaches cached post 5: stop merging, gap closed.
      giveHome([10, 5, 4], next: 'gap3');
      final key2 = snap.entries.firstWhere((e) => e.isGap).itemKey;
      snap = await repo.fillGap(home, key2);
      expect(ids(snap), idsOf([20, 19, 15, 14, 10, 5, 4, 3]));
    });

    test('a gap page with no next token closes the gap', () async {
      giveHome([20], since: 's2', gap: 'gap1');
      final withGap = await repo.refresh(home);
      final gapKey = withGap.entries.firstWhere((e) => e.isGap).itemKey;
      giveHome([10], next: '');
      final snap = await repo.fillGap(home, gapKey);
      expect(ids(snap), idsOf([20, 10, 5, 4, 3]));
    });
  });

  group('removed_ids (ADR-0016 D10)', () {
    setUp(() async {
      giveHome([5, 4, 3], next: 'older1', since: 's1');
      await repo.refresh(home);
      requests.clear();
    });

    test('a since refresh drops the removed ids from the cache and adds new '
        'posts, in one RPC', () async {
      giveHome([6], since: 's2', removed: [4, 3]);

      final snap = await repo.refresh(home);

      expect(requests, hasLength(1), reason: 'no extra RPC');
      expect(ids(snap), idsOf([6, 5]));
      expect(snap.sinceToken, 's2');
      expect(ids(await repo.cached(home)), idsOf([6, 5]));
    });

    test('ids of posts that are not cached are ignored', () async {
      giveHome([], since: 's2', removed: [99, 98]);

      final snap = await repo.refresh(home);

      expect(ids(snap), idsOf([5, 4, 3]));
    });

    test('flag off (empty removed_ids): the cache is untouched', () async {
      giveHome([6], since: 's2');

      final snap = await repo.refresh(home);

      expect(ids(snap), idsOf([6, 5, 4, 3]));
      expect(requests, hasLength(1));
    });

    test('removals apply to the refreshed feed only', () async {
      script[_user]!.add(
        tl.GetUserTimelineResponse(
          posts: [postView(4)],
          nextPageToken: '',
          sinceToken: 'u1',
        ),
      );
      final other = FeedKey.user('u1');
      await repo.refresh(other);
      requests.clear();
      script[_user]!.add(
        tl.GetUserTimelineResponse(sinceToken: 'u2', removedIds: [postId(4)]),
      );

      final snap = await repo.refresh(other);

      expect(ids(snap), isEmpty);
      expect(ids(await repo.cached(home)), idsOf([5, 4, 3]));
    });
  });

  group('mutes and blocks outlast a restart', () {
    test('forgetAuthor drops the author\'s Home rows from the store, so the '
        'next start does not show them', () async {
      script[_home]!.add(
        tl.GetHomeTimelineResponse(
          posts: [
            postView(3, authorId: 'muted'),
            postView(2),
            postView(1, authorId: 'muted'),
          ],
          sinceToken: 's1',
        ),
      );
      await repo.refresh(home);

      await repo.forgetAuthor('muted');

      final restarted = TimelineRepository(
        apiClient: ApiClient.withTransport(transport),
        store: store,
        gate: gate,
      );
      requests.clear();
      expect(ids(await restarted.cached(home)), idsOf([2]));
      expect(requests, isEmpty);
    });
  });

  group('rejected tokens (ADR-0010 D14)', () {
    setUp(() async {
      giveHome([5, 4, 3], next: 'older1', since: 's1');
      await repo.refresh(home);
      requests.clear();
    });

    test('rejected since_token: cleared, exactly one cold open that REPLACES '
        'the cache (ADR-0010 D14 amendment 2026-10-18)', () async {
      script[_home]!.add(rejectedToken('since_token'));
      giveHome([30, 29], next: 'fresh', since: 's9');

      final snap = await repo.refresh(home);

      expect(requests, hasLength(2));
      final first = requests[0] as tl.GetHomeTimelineRequest;
      final cold = requests[1] as tl.GetHomeTimelineRequest;
      expect(first.sinceToken, 's1');
      expect(cold.sinceToken, isEmpty);
      expect(cold.pageToken, isEmpty);
      expect(snap.sinceToken, 's9');
      // No merge with the cached 5/4/3 and no gap row: they may include a
      // removed card.
      expect(ids(snap), idsOf([30, 29]));
      expect(snap.olderPageToken, 'fresh');
    });

    test(
      'replace drops a cached card even when the cold page overlaps it',
      () async {
        script[_home]!.add(rejectedToken('since_token'));
        // 4 (cached) was removed server-side; the cold page no longer has it.
        giveHome([6, 5, 3], next: 'tok', since: 's9');

        final snap = await repo.refresh(home);

        expect(ids(snap), idsOf([6, 5, 3]));
      },
    );

    test('cached items stay visible when the cold open itself fails', () async {
      script[_home]!
        ..add(rejectedToken('since_token'))
        ..add(connect.ConnectException(connect.Code.unavailable, 'down'));

      await expectLater(repo.refresh(home), throwsA(isA<NetworkException>()));
      expect(requests, hasLength(2));

      final snap = await repo.cached(home);
      expect(ids(snap), idsOf([5, 4, 3]));
      expect(snap.sinceToken, isEmpty, reason: 'the bad token is dropped');
    });

    test(
      'a refresh with no since_token goes straight to a cold open',
      () async {
        script[_home]!.add(rejectedToken('since_token'));
        giveHome([6, 5], since: 's9');
        await repo.refresh(home);
        requests.clear();
        // Make the stored token empty again, then refresh.
        await store.clearSince(home, session: store.session);
        giveHome([7, 6], since: 's10');
        await repo.refresh(home);
        expect(requests, hasLength(1));
      },
    );

    test(
      'other validation errors are not treated as a rejected token',
      () async {
        script[_home]!.add(rejectedToken('page_size'));
        await expectLater(
          repo.refresh(home),
          throwsA(isA<ValidationException>()),
        );
        expect(requests, hasLength(1));
        expect((await repo.cached(home)).sinceToken, 's1');
      },
    );

    test('rejected page_token on scroll: dropped, one cold open rebuilds the '
        'feed', () async {
      script[_home]!.add(rejectedToken('page_token'));
      giveHome([40, 39], next: 'o2', since: 's5');

      final snap = await repo.loadOlder(home);

      expect(requests, hasLength(2));
      expect((requests[0] as tl.GetHomeTimelineRequest).pageToken, 'older1');
      final cold = requests[1] as tl.GetHomeTimelineRequest;
      expect(cold.pageToken, isEmpty);
      expect(cold.sinceToken, isEmpty);
      expect(ids(snap), idsOf([40, 39]));
      expect(snap.olderPageToken, 'o2');
    });
  });

  group('loadOlder', () {
    test('appends the next page, dedupes, and advances the token', () async {
      giveHome([5, 4], next: 'older1', since: 's1');
      await repo.refresh(home);
      requests.clear();

      giveHome([4, 3, 2], next: '');
      final snap = await repo.loadOlder(home);

      expect(ids(snap), idsOf([5, 4, 3, 2]));
      expect(snap.hasMore, isFalse);
      expect(
        (requests.single as tl.GetHomeTimelineRequest).pageToken,
        'older1',
      );

      requests.clear();
      await repo.loadOlder(home);
      expect(requests, isEmpty, reason: 'nothing older: no call');
    });

    test('concurrent identical calls share one request', () async {
      giveHome([5, 4], next: 'older1', since: 's1');
      await repo.refresh(home);
      requests.clear();
      giveHome([3], next: '');

      await Future.wait([repo.loadOlder(home), repo.loadOlder(home)]);

      expect(requests, hasLength(1));
    });
  });

  group('retention', () {
    List<int> range(int from, int to) => [for (var i = from; i > to; i--) i];

    test('scrolling never prunes: the page just fetched survives and the '
        'next loadOlder asks for its token', () async {
      giveHome(range(2000, 1600), next: 't1', since: 's1');
      await repo.refresh(home);
      giveHome(range(1600, 1200), next: 't2');
      await repo.loadOlder(home);
      giveHome(range(1200, 800), next: 't3');
      var snap = await repo.loadOlder(home);

      expect(snap.posts, hasLength(1200));
      expect(snap.olderPageToken, 't3');

      requests.clear();
      giveHome(range(800, 400), next: 't4');
      snap = await repo.loadOlder(home);
      expect((requests.single as tl.GetHomeTimelineRequest).pageToken, 't3');
      expect(snap.posts, hasLength(1600));
      expect(snap.olderPageToken, 't4');
    });

    test('a refresh trims at a page boundary and scrolling resumes from the '
        'cut', () async {
      giveHome(range(2000, 1600), next: 't1', since: 's1');
      await repo.refresh(home);
      giveHome(range(1600, 1200), next: 't2');
      await repo.loadOlder(home);
      giveHome(range(1200, 800), next: 't3');
      await repo.loadOlder(home); // 1200 posts, past the 1000 hard cap

      giveHome([2001], since: 's2');
      final snap = await repo.refresh(home);

      // Cut at the first token row >= 500th that is under the cap: the end
      // of page 2 (row 800 of 1201).
      expect(snap.posts, hasLength(801));
      expect(snap.olderPageToken, 't2');
      requests.clear();
      giveHome(range(1200, 800), next: 't3');
      await repo.loadOlder(home);
      expect((requests.single as tl.GetHomeTimelineRequest).pageToken, 't2');
    });

    test('ten older pages stay for the session; the next session\'s first '
        'read trims the feed under the hard cap', () async {
      giveHome(range(2000, 1800), next: 't1', since: 's1');
      await repo.refresh(home);
      for (var page = 2; page <= 10; page++) {
        final top = 2000 - 200 * (page - 1);
        giveHome(range(top, top - 200), next: 't$page');
        await repo.loadOlder(home);
      }
      expect((await store.read(home)).posts, hasLength(2000));

      // The app starts again over the same database.
      final restarted = TimelineRepository(
        apiClient: ApiClient.withTransport(transport),
        store: store,
        gate: gate,
      );
      requests.clear();
      final snap = await restarted.cached(home);

      expect(requests, isEmpty, reason: 'trimming needs no RPC');
      // Cut at the first page boundary at or past 500 rows: page 3.
      expect(snap.posts, hasLength(600));
      expect(snap.posts.length, lessThanOrEqualTo(kTimelineHardCap));
      expect(snap.olderPageToken, 't3');
      expect(snap.sinceToken, 's1');
    });

    test('exactly 500 posts are all kept with their scroll token', () async {
      giveHome(range(500, 0), next: 'older1', since: 's1');
      final snap = await repo.refresh(home);
      expect(snap.posts, hasLength(500));
      expect(snap.olderPageToken, 'older1');
    });

    test('a feed past the hard cap with no boundary is cut to 500 and the '
        'scroll token cleared', () async {
      giveHome(range(1100, 0), next: 'older1', since: 's1');
      final snap = await repo.refresh(home);
      expect(snap.posts, hasLength(kTimelineRetention));
      expect(snap.entries.last.postView!.post.postId, postId(601));
      expect(snap.olderPageToken, isEmpty);
    });

    test(
      'between 500 and the hard cap with no boundary nothing is trimmed',
      () async {
        giveHome(range(600, 90), next: 'older1', since: 's1');
        final snap = await repo.refresh(home);
        expect(snap.posts, hasLength(510));
        expect(snap.olderPageToken, 'older1');
      },
    );
  });

  group('sign-out race (privacy)', () {
    test(
      'an in-flight refresh that completes after sign-out writes nothing',
      () async {
        final gateOpen = Completer<void>();
        final slowTransport = FakeTransport((procedure, input) async {
          await gateOpen.future;
          return tl.GetHomeTimelineResponse(
            posts: [postView(5, authorId: 'userA')],
            sinceToken: 'sA',
            nextPageToken: 'oA',
          );
        });
        final slowRepo = TimelineRepository(
          apiClient: ApiClient.withTransport(slowTransport),
          store: store,
          gate: gate,
        );

        final pending = slowRepo.refresh(home);
        await Future<void>.delayed(Duration.zero);
        slowRepo.clearSession();
        await db.clearAll();
        gateOpen.complete();
        await pending;

        final snap = await store.read(home);
        expect(snap.entries, isEmpty);
        expect(snap.sinceToken, isEmpty);
        expect(snap.olderPageToken, isEmpty);
      },
    );

    test('wipeSessionData ends the session and wipes the cache', () async {
      giveHome([5], since: 's1');
      await repo.refresh(home);
      final session = store.session;

      await wipeSessionData(database: db, timelineRepository: repo);

      expect(store.session, isNot(session));
      expect((await store.read(home)).entries, isEmpty);
    });

    test('the next user can load normally after sign-out', () async {
      giveHome([5], since: 's1');
      await repo.refresh(home);
      repo.clearSession();
      await db.clearAll();

      giveHome([9], since: 'sB');
      final snap = await repo.refresh(home);
      expect(ids(snap), idsOf([9]));
    });
  });

  group('user feeds', () {
    final feed = FeedKey.user('u9');

    test('sends user_id and tab, and caches per feed', () async {
      script[_user]!.add(
        tl.GetUserTimelineResponse(
          posts: [postView(3, authorId: 'u9')],
          sinceToken: 'us1',
        ),
      );

      final snap = await repo.refresh(feed);

      final sent = requests.single as tl.GetUserTimelineRequest;
      expect(sent.userId, 'u9');
      expect(sent.includeReplies, isFalse);
      expect(ids(snap), idsOf([3]));
      expect(ids(await repo.cached(home)), isEmpty);
    });

    test('NOT_FOUND forgets that user\'s cached feed', () async {
      script[_user]!.add(
        tl.GetUserTimelineResponse(posts: [postView(3)], sinceToken: 'us1'),
      );
      await repo.refresh(feed);
      script[_user]!.add(
        connect.ConnectException(connect.Code.notFound, 'profile not found'),
      );

      await expectLater(repo.refresh(feed), throwsA(isA<NotFoundException>()));

      final snap = await repo.cached(feed);
      expect(snap.entries, isEmpty);
      expect(snap.sinceToken, isEmpty);
    });
  });

  group('profile tabs (ADR-0024 D5)', () {
    const uid = 'u9';
    final posts = FeedKey.user(uid);
    final replies = FeedKey.user(uid, includeReplies: true);
    final reposts = FeedKey.user(uid, tab: UserFeedTab.reposts);
    final media = FeedKey.user(uid, tab: UserFeedTab.media);
    final articles = FeedKey.user(uid, tab: UserFeedTab.articles);

    void giveUser(List<int> n, {String next = '', String since = ''}) {
      script[_user]!.add(
        tl.GetUserTimelineResponse(
          posts: [for (final i in n) postView(i, authorId: uid)],
          nextPageToken: next,
          sinceToken: since,
        ),
      );
    }

    test(
      'Articles sends its server filter and keeps its own paging tokens',
      () async {
        giveUser([31], next: 'p-articles', since: 's-articles');
        await repo.refresh(articles);
        final initial = requests.single as tl.GetUserTimelineRequest;
        expect(initial.tab, tl.UserTimelineTab.USER_TIMELINE_TAB_ARTICLES);
        expect(initial.includeReplies, isFalse);
        requests.clear();
        giveUser([30]);
        await repo.loadOlder(articles);
        final older = requests.single as tl.GetUserTimelineRequest;
        expect(older.tab, tl.UserTimelineTab.USER_TIMELINE_TAB_ARTICLES);
        expect(older.pageToken, 'p-articles');
        expect((await repo.cached(posts)).posts, isEmpty);
      },
    );

    test('Posts and Replies go out exactly as before the tab field: no tab, '
        'include_replies only', () async {
      giveUser([3]);
      giveUser([4]);

      await repo.refresh(posts);
      await repo.refresh(replies);

      final sentPosts = requests[0] as tl.GetUserTimelineRequest;
      final sentReplies = requests[1] as tl.GetUserTimelineRequest;
      expect(sentPosts.hasTab(), isFalse);
      expect(sentPosts.includeReplies, isFalse);
      expect(sentReplies.hasTab(), isFalse);
      expect(sentReplies.includeReplies, isTrue);
      // The bytes on the wire are what a pre-W3 client sent: the same
      // fields, none for the tab.
      for (final (sent, includeReplies) in [
        (sentPosts, false),
        (sentReplies, true),
      ]) {
        expect(
          sent.writeToBuffer(),
          tl.GetUserTimelineRequest(
            userId: uid,
            includeReplies: includeReplies,
            pageSize: 0,
            sinceToken: '',
            pageToken: '',
          ).writeToBuffer(),
        );
      }
    });

    test(
      'Reposts and Media send their tab and never include_replies',
      () async {
        giveUser([5]);
        giveUser([6]);

        await repo.refresh(reposts);
        await repo.refresh(media);

        final sentReposts = requests[0] as tl.GetUserTimelineRequest;
        final sentMedia = requests[1] as tl.GetUserTimelineRequest;
        expect(sentReposts.userId, uid);
        expect(sentReposts.tab, tl.UserTimelineTab.USER_TIMELINE_TAB_REPOSTS);
        expect(sentReposts.includeReplies, isFalse);
        expect(sentMedia.userId, uid);
        expect(sentMedia.tab, tl.UserTimelineTab.USER_TIMELINE_TAB_MEDIA);
        expect(sentMedia.includeReplies, isFalse);
      },
    );

    test(
      'each tab has its own cache, since_token and older-page token',
      () async {
        giveUser([3], next: 'p-posts', since: 's-posts');
        giveUser([13], next: 'p-reposts', since: 's-reposts');
        giveUser([23], next: 'p-media', since: 's-media');
        await repo.refresh(posts);
        await repo.refresh(reposts);
        await repo.refresh(media);

        final posted = await repo.cached(posts);
        expect(ids(posted), idsOf([3]));
        expect(posted.sinceToken, 's-posts');
        expect(posted.olderPageToken, 'p-posts');
        final reposted = await repo.cached(reposts);
        expect(ids(reposted), idsOf([13]));
        expect(reposted.sinceToken, 's-reposts');
        expect(reposted.olderPageToken, 'p-reposts');
        final shared = await repo.cached(media);
        expect(ids(shared), idsOf([23]));
        expect(shared.sinceToken, 's-media');
        expect(shared.olderPageToken, 'p-media');
        final replied = await repo.cached(replies);
        expect(replied.entries, isEmpty);
        expect(replied.sinceToken, isEmpty);
        expect(replied.olderPageToken, isEmpty);
      },
    );

    test("the since_token and page_token sent back are the tab's own, "
        'unchanged', () async {
      giveUser([13], next: 'p-reposts', since: 's-reposts');
      giveUser([23], next: 'p-media', since: 's-media');
      await repo.refresh(reposts);
      await repo.refresh(media);
      requests.clear();

      giveUser([14], since: 's-reposts2');
      await repo.refresh(reposts);
      giveUser([22]);
      await repo.loadOlder(media);

      final refresh = requests[0] as tl.GetUserTimelineRequest;
      final older = requests[1] as tl.GetUserTimelineRequest;
      expect(refresh.tab, tl.UserTimelineTab.USER_TIMELINE_TAB_REPOSTS);
      expect(refresh.sinceToken, 's-reposts');
      expect(refresh.pageToken, isEmpty);
      expect(older.tab, tl.UserTimelineTab.USER_TIMELINE_TAB_MEDIA);
      expect(older.pageToken, 'p-media');
      expect(older.sinceToken, isEmpty);
    });

    test(
      'a rejected page_token on Media replaces only the Media feed',
      () async {
        giveUser([3], next: 'p-posts', since: 's-posts');
        giveUser([23, 22], next: 'p-media', since: 's-media');
        await repo.refresh(posts);
        await repo.refresh(media);
        requests.clear();

        script[_user]!.add(rejectedToken('page_token'));
        giveUser([40], next: 'p-media2', since: 's-media2');
        final snap = await repo.loadOlder(media);

        expect(requests, hasLength(2));
        final cold = requests[1] as tl.GetUserTimelineRequest;
        expect(cold.tab, tl.UserTimelineTab.USER_TIMELINE_TAB_MEDIA);
        expect(cold.pageToken, isEmpty);
        expect(cold.sinceToken, isEmpty);
        expect(ids(snap), idsOf([40]));
        expect(snap.olderPageToken, 'p-media2');
        // Posts keeps what it had.
        final other = await repo.cached(posts);
        expect(ids(other), idsOf([3]));
        expect(other.olderPageToken, 'p-posts');
      },
    );

    test('a short or empty page that still has a next token keeps the '
        'token', () async {
      giveUser([], next: 'p1', since: 's1');
      var snap = await repo.refresh(reposts);
      expect(snap.entries, isEmpty);
      expect(snap.hasMore, isTrue);

      giveUser([7], next: 'p2');
      snap = await repo.loadOlder(reposts);

      expect((requests.last as tl.GetUserTimelineRequest).pageToken, 'p1');
      expect(ids(snap), idsOf([7]));
      expect(snap.olderPageToken, 'p2');
    });

    test('FEATURE_DISABLED profile_tabs stops further Reposts and Media calls '
        '(0 RPCs) and leaves Posts and Replies alone', () async {
      script[_user]!.add(
        serverError(
          connect.Code.failedPrecondition,
          common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
          metadata: {'feature': 'profile_tabs'},
        ),
      );

      await expectLater(
        repo.refresh(media),
        throwsA(
          isA<FeatureDisabledException>().having(
            (e) => e.feature,
            'feature',
            'profile_tabs',
          ),
        ),
      );
      expect(gate.subFeatureEnabled('profile_tabs'), isFalse);
      expect(gate.postsEnabled, isTrue);

      transport.calledProcedures.clear();
      await expectLater(
        repo.refresh(media),
        throwsA(isA<FeatureDisabledException>()),
      );
      await expectLater(
        repo.refresh(reposts),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(transport.calledProcedures, isEmpty);

      giveUser([3]);
      giveUser([4]);
      await repo.refresh(posts);
      await repo.refresh(replies);
      expect(transport.calledProcedures, hasLength(2));
    });

    test('NOT_FOUND forgets that tab only', () async {
      giveUser([3], since: 's-posts');
      giveUser([13], since: 's-reposts');
      await repo.refresh(posts);
      await repo.refresh(reposts);
      script[_user]!.add(
        connect.ConnectException(connect.Code.notFound, 'profile not found'),
      );

      await expectLater(
        repo.refresh(reposts),
        throwsA(isA<NotFoundException>()),
      );

      expect((await repo.cached(reposts)).entries, isEmpty);
      expect(ids(await repo.cached(posts)), idsOf([3]));
    });
  });

  group('feature flag', () {
    test('flag off: no timeline RPC is ever sent', () async {
      postsOn = false;

      await expectLater(
        repo.refresh(home),
        throwsA(isA<FeatureDisabledException>()),
      );
      await expectLater(
        repo.refresh(FeedKey.user('u9')),
        throwsA(isA<FeatureDisabledException>()),
      );

      expect(transport.calledProcedures, isEmpty);
    });

    test('FEATURE_DISABLED without a feature hides all of posts', () async {
      script[_home]!.add(
        serverError(
          connect.Code.failedPrecondition,
          common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
        ),
      );

      await expectLater(
        repo.refresh(home),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(gate.postsEnabled, isFalse);

      transport.calledProcedures.clear();
      await expectLater(
        repo.refresh(home),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(transport.calledProcedures, isEmpty);
    });
  });
  group('refresh stamp and rate-limit hold (T17)', () {
    var clock = Duration.zero;
    late TimelineRepository timed;

    setUp(() {
      clock = Duration.zero;
      timed = TimelineRepository(
        apiClient: ApiClient.withTransport(transport),
        store: store,
        gate: gate,
        monotonic: () => clock,
      );
    });

    Object rateLimited(String limit) => serverError(
      connect.Code.resourceExhausted,
      common.ErrorReason.ERROR_REASON_RATE_LIMITED,
      metadata: {'limit': limit},
    );

    test('sinceRefresh is null until a refresh succeeds, then follows the '
        'monotonic clock', () async {
      expect(timed.sinceRefresh(home), isNull);

      giveHome([5], since: 's1');
      await timed.refresh(home);
      clock = const Duration(seconds: 20);

      expect(timed.sinceRefresh(home), const Duration(seconds: 20));
      expect(timed.sinceRefresh(FeedKey.user('u1')), isNull);
    });

    test('a failed refresh leaves the stamp alone', () async {
      giveHome([5], since: 's1');
      await timed.refresh(home);
      clock = const Duration(seconds: 30);
      script[_home]!.add(const NetworkException('offline'));

      await expectLater(timed.refresh(home), throwsA(isA<NetworkException>()));

      expect(timed.sinceRefresh(home), const Duration(seconds: 30));
    });

    test('a failed refresh still counts as an attempt, so the foreground tick '
        'retries once per interval', () async {
      expect(timed.sinceRefreshAttempt(home), isNull);
      script[_home]!.add(const NetworkException('offline'));

      await expectLater(timed.refresh(home), throwsA(isA<NetworkException>()));
      clock = const Duration(seconds: 25);

      expect(timed.sinceRefresh(home), isNull);
      expect(timed.sinceRefreshAttempt(home), const Duration(seconds: 25));
      timed.clearSession();
      expect(timed.sinceRefreshAttempt(home), isNull);
    });

    test('a daily RATE_LIMITED is remembered with the time left, then '
        'released', () async {
      script[_home]!.add(rateLimited('search_daily'));
      expect(timed.rateLimitedFor(), isNull);

      await expectLater(
        timed.refresh(home),
        throwsA(isA<RateLimitedException>()),
      );

      final held = timed.rateLimitedFor()!;
      expect(held.isDaily, isTrue);
      expect(held.limitName, 'search_daily');
      expect(held.retryAfter, const Duration(minutes: 5));

      clock = const Duration(minutes: 2);
      expect(timed.rateLimitedFor()!.retryAfter, const Duration(minutes: 3));

      clock = const Duration(minutes: 6);
      expect(timed.rateLimitedFor(), isNull);
    });

    test('clearSession forgets the stamp and the hold', () async {
      giveHome([5], since: 's1');
      await timed.refresh(home);
      script[_home]!.add(rateLimited('search_daily'));
      await expectLater(
        timed.refresh(home),
        throwsA(isA<RateLimitedException>()),
      );

      timed.clearSession();

      expect(timed.sinceRefresh(home), isNull);
      expect(timed.rateLimitedFor(), isNull);
    });
  });

  // `author_protected` replaces every cached tab of the
  // author with the protected view.
  group('author_protected', () {
    final protectedFeeds = [
      for (final tab in UserFeedTab.values) FeedKey.user('p1', tab: tab),
    ];

    Future<void> cacheEveryTab() async {
      for (final feed in protectedFeeds) {
        script[_user]!.add(
          tl.GetUserTimelineResponse(
            posts: [postView(7, authorId: 'p1')],
            sinceToken: 's-${feed.value}',
          ),
        );
        await repo.refresh(feed);
      }
    }

    test('a protected answer deletes the cached rows of every tab', () async {
      await cacheEveryTab();
      for (final feed in protectedFeeds) {
        expect((await repo.cached(feed)).entries, isNotEmpty);
      }
      script[_user]!.add(tl.GetUserTimelineResponse(authorProtected: true));

      final snap = await repo.refresh(FeedKey.user('p1'));

      expect(snap.authorProtected, isTrue);
      expect(snap.entries, isEmpty);
      for (final feed in protectedFeeds) {
        final cached = await repo.cached(feed);
        expect(cached.authorProtected, isTrue, reason: feed.value);
        expect(cached.entries, isEmpty, reason: feed.value);
        // And nothing is left on disk either.
        expect((await store.read(feed)).entries, isEmpty, reason: feed.value);
      }
    });

    test('a screen opened later still reports it, with no call', () async {
      script[_user]!.add(tl.GetUserTimelineResponse(authorProtected: true));
      await repo.refresh(FeedKey.user('p1'));
      requests.clear();

      final snap = await repo.cached(FeedKey.user('p1'));

      expect(snap.authorProtected, isTrue);
      expect(requests, isEmpty);
    });

    test('another author is not affected', () async {
      script[_user]!.add(tl.GetUserTimelineResponse(authorProtected: true));
      await repo.refresh(FeedKey.user('p1'));

      expect((await repo.cached(FeedKey.user('p2'))).authorProtected, isFalse);
      expect((await repo.cached(home)).authorProtected, isFalse);
    });

    test('an approved answer lifts it and caches the posts again', () async {
      script[_user]!.add(tl.GetUserTimelineResponse(authorProtected: true));
      await repo.refresh(FeedKey.user('p1'));
      script[_user]!.add(
        tl.GetUserTimelineResponse(
          posts: [postView(9, authorId: 'p1')],
          sinceToken: 's',
        ),
      );

      final snap = await repo.refresh(FeedKey.user('p1'));

      expect(snap.authorProtected, isFalse);
      expect(ids(snap), idsOf([9]));
      expect((await repo.cached(FeedKey.user('p1'))).authorProtected, isFalse);
    });

    test('clearSession forgets it', () async {
      script[_user]!.add(tl.GetUserTimelineResponse(authorProtected: true));
      await repo.refresh(FeedKey.user('p1'));

      repo.clearSession();

      expect((await repo.cached(FeedKey.user('p1'))).authorProtected, isFalse);
    });
  });

  group('a feed request that never answers', () {
    late TimelineRepository quick;

    setUp(() {
      quick = TimelineRepository(
        apiClient: ApiClient.withTransport(transport),
        store: store,
        gate: gate,
        requestTimeout: const Duration(milliseconds: 50),
      );
    });

    test('fails as NetworkException at the deadline and cancels the '
        'request', () async {
      hold = Completer<void>(); // never answered

      await expectLater(quick.refresh(home), throwsA(isA<NetworkException>()));

      final signal = transport.calledOptions.single!.signal!;
      var aborted = false;
      unawaited(signal.future.then((_) => aborted = true));
      await Future<void>.delayed(Duration.zero);
      expect(aborted, isTrue);
    });

    test('does not hold the feed: the next refresh is sent and '
        'lands', () async {
      hold = Completer<void>(); // never answered
      await expectLater(quick.refresh(home), throwsA(isA<NetworkException>()));
      giveHome([5, 4], since: 's1');

      final snapshot = await quick.refresh(home);

      expect(transport.calledOptions, hasLength(2));
      expect(ids(snapshot), idsOf([5, 4]));
    });

    test('an answer inside the deadline is kept and its request is not '
        'cancelled', () async {
      giveHome([5, 4], since: 's1');

      final snapshot = await quick.refresh(home);
      await Future<void>.delayed(const Duration(milliseconds: 80));

      final signal = transport.calledOptions.single!.signal!;
      var aborted = false;
      unawaited(signal.future.then((_) => aborted = true));
      await Future<void>.delayed(Duration.zero);
      expect(aborted, isFalse);
      expect(ids(snapshot), idsOf([5, 4]));
    });
  });
}
