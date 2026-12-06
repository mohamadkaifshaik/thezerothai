import 'package:dzeroth/features/search/data/explore_feed_phase1/composed_explore_feed_repository.dart';
import 'package:dzeroth/features/search/data/explore_feed_phase1/explore_feed_cursor.dart';
import 'package:dzeroth/features/search/data/explore_feed_phase1/following_media_source.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fake_search_repository.dart';

/// A tile-able post (a thumbnailed image); [likes] ranks it in the viral pool.
pb.PostView _post(String id, {int likes = 0}) => pb.PostView(
  post: pb.Post(
    postId: id,
    likeCount: Int64(likes),
    media: [
      common.MediaRef(
        url: 'https://m.test/$id.webp',
        thumbUrl: 'https://m.test/$id-t.webp',
      ),
    ],
  ),
);

SearchPostsPage _page(List<String> ids, {String? next}) => SearchPostsPage(
  posts: [for (final id in ids) _post(id)],
  nextPageToken: next,
);

List<String> _ids(ExploreFeedPage page) => [
  for (final item in page.items) item.post.post.postId,
];

List<ExploreFeedSource> _sources(ExploreFeedPage page) => [
  for (final item in page.items) item.source,
];

/// A scripted [FollowingMediaSource]; records every ask.
class _FakeFollowing implements FollowingMediaSource {
  SearchPostsPage Function(String? pageToken) handler = (_) =>
      const SearchPostsPage();
  final List<String?> tokens = [];
  final List<int> pageSizes = [];

  @override
  Future<SearchPostsPage> page({
    String? pageToken,
    required int pageSize,
  }) async {
    tokens.add(pageToken);
    pageSizes.add(pageSize);
    return handler(pageToken);
  }
}

void main() {
  late FakeSearchRepository search;
  late _FakeFollowing following;
  late ComposedExploreFeedRepository repo;

  ComposedExploreFeedRepository newRepo() =>
      ComposedExploreFeedRepository(search: search, following: following);

  setUp(() {
    search = FakeSearchRepository()
      ..trendsResult = TrendsResult(
        trends: [
          for (final tag in ['a', 'b', 'c', 'd']) Trend(tag: tag),
        ],
      );
    following = _FakeFollowing();
    repo = newRepo();
  });

  int count(String call) => search.calls.where((c) => c == call).length;

  test('the first page asks every source; later pages only following and '
      'recommended', () async {
    following.handler = (_) => _page(['f1'], next: 'f-next');
    search.exploreMediaHandler = (_) => _page(['r1'], next: 'r-next');
    search.postsHandler = (query, tab, token) =>
        SearchPostsPage(posts: [_post('v-$query', likes: 5)]);

    final first = await repo.load();

    expect(following.tokens, [null]);
    expect(count('explore_media'), 1);
    expect(count('trends:'), 1);
    // The top three trends only (the fourth is not asked).
    expect(search.calls.where((c) => c.startsWith('posts:')), [
      'posts:a:SEARCH_TAB_TOP',
      'posts:b:SEARCH_TAB_TOP',
      'posts:c:SEARCH_TAB_TOP',
    ]);
    expect(first.nextPageToken, isNotNull);

    search.calls.clear();
    await repo.load(pageToken: first.nextPageToken);

    expect(following.tokens, [null, 'f-next']);
    expect(search.exploreMediaTokens, [null, 'r-next']);
    expect(search.calls, ['explore_media']);
  });

  test('weaves recommended, viral, following and tags each item', () async {
    following.handler = (_) => _page(['f1', 'f2']);
    search.exploreMediaHandler = (_) => _page(['r1', 'r2']);
    search.postsHandler = (query, tab, token) => query == 'a'
        ? SearchPostsPage(posts: [_post('v1', likes: 9), _post('v2', likes: 8)])
        : const SearchPostsPage();

    final page = await repo.load();

    expect(_ids(page), ['r1', 'v1', 'f1', 'r2', 'v2', 'f2']);
    expect(_sources(page).take(3), [
      ExploreFeedSource.recommended,
      ExploreFeedSource.viral,
      ExploreFeedSource.following,
    ]);
  });

  test('asks following and recommended for ceil(pageSize / 3) posts', () async {
    await repo.load(pageSize: 10);

    expect(following.pageSizes, [4]);
    expect(search.exploreMediaPageSizes, [4]);
  });

  test(
    'a rate-limited following still pages the others and is asked again',
    () async {
      var asked = 0;
      following.handler = (_) {
        if (asked++ == 0) throw const SearchRateLimitedException();
        return _page(['f1']);
      };
      search.exploreMediaHandler = (_) => _page(['r1'], next: 'r-next');

      final first = await repo.load();

      expect(_ids(first), ['r1']);
      final cursor = ExploreFeedCursor.decode(first.nextPageToken!);
      expect(cursor.following.token, isNull);
      expect(cursor.following.done, isFalse);

      search.exploreMediaHandler = (_) => _page(['r2']);
      final second = await repo.load(pageToken: first.nextPageToken);

      expect(following.tokens, [null, null]);
      expect(_ids(second), containsAll(['r2', 'f1']));
    },
  );

  test('an unavailable recommended feed is never asked again', () async {
    following.handler = (_) => _page(['f1'], next: 'f-next');
    search.exploreMediaHandler = (_) =>
        throw const SearchUnavailableException();

    final first = await repo.load();

    expect(_ids(first), ['f1']);
    expect(
      ExploreFeedCursor.decode(first.nextPageToken!).recommended.done,
      isTrue,
    );

    final second = await repo.load(pageToken: first.nextPageToken);

    expect(count('explore_media'), 1);
    expect(following.tokens, [null, 'f-next']);
    expect(second.items, isEmpty);
  });

  test(
    'an unavailable viral gate leaves an empty pool, not an error',
    () async {
      following.handler = (_) => _page(['f1'], next: 'f-next');
      search.exploreMediaHandler = (_) => _page(['r1'], next: 'r-next');
      search.postsHandler = (query, tab, token) =>
          throw const SearchUnavailableException();

      final first = await repo.load();

      expect(_ids(first), ['r1', 'f1']);
      expect(_sources(first), isNot(contains(ExploreFeedSource.viral)));

      search.calls.clear();
      await repo.load(pageToken: first.nextPageToken);

      expect(search.calls, [
        'explore_media',
      ], reason: 'the pool is not retried');
    },
  );

  group('a viral gate that is off stays off for a refresh', () {
    int viralCalls() => search.calls
        .where((c) => c.startsWith('trends:') || c.startsWith('posts:'))
        .length;

    test('when getTrends is unavailable', () async {
      search.error = const SearchUnavailableException();
      await repo.load();
      expect(viralCalls(), 1);

      await repo.load();

      expect(viralCalls(), 1);
    });

    test('when searchPosts is unavailable', () async {
      search.postsHandler = (query, tab, token) =>
          throw const SearchUnavailableException();
      await repo.load();
      expect(viralCalls(), 4);

      await repo.load();

      expect(viralCalls(), 4);
    });
  });

  group('when every source fails', () {
    test('it rethrows the first error', () async {
      const followingError = SearchRateLimitedException();
      following.handler = (_) => throw followingError;
      search.error = const SearchInvalidQueryException();

      await expectLater(repo.load(), throwsA(same(followingError)));
    });

    test('it is unavailable when every source is', () async {
      following.handler = (_) => throw const SearchUnavailableException();
      search.error = const SearchUnavailableException();

      await expectLater(
        repo.load(),
        throwsA(isA<SearchUnavailableException>()),
      );
    });
  });

  test('a post served on page 1 is not served again on page 2', () async {
    search.exploreMediaHandler = (token) => token == null
        ? _page(['p1', 'p2'], next: 'r-next')
        : _page(['p2', 'p3']);

    final first = await repo.load();
    final second = await repo.load(pageToken: first.nextPageToken);

    expect(_ids(first), ['p1', 'p2']);
    expect(_ids(second), ['p3']);
  });

  test('requesting the first page again starts over', () async {
    search.exploreMediaHandler = (_) => _page(['p1']);

    final first = await repo.load();
    final again = await repo.load();

    expect(_ids(again), _ids(first));
  });

  test('a token that is not ours is an invalid page_token', () async {
    await expectLater(
      repo.load(pageToken: 'garbage'),
      throwsA(
        isA<SearchInvalidQueryException>().having(
          (e) => e.field,
          'field',
          'page_token',
        ),
      ),
    );
  });

  group('nextPageToken', () {
    void scriptViral(int posts) {
      search.postsHandler = (query, tab, token) => query == 'a'
          ? SearchPostsPage(
              posts: [
                for (var i = 0; i < posts; i++) _post('v$i', likes: 100 - i),
              ],
            )
          : const SearchPostsPage();
    }

    test('stays while the viral pool has more, then ends', () async {
      scriptViral(3);

      // pageSize 6 takes 2 viral posts a page from a pool of 3.
      final first = await repo.load(pageSize: 6);
      expect(_ids(first), ['v0', 'v1']);
      expect(first.nextPageToken, isNotNull);

      final second = await repo.load(
        pageSize: 6,
        pageToken: first.nextPageToken,
      );
      expect(_ids(second), ['v2']);
      expect(second.nextPageToken, isNull);
    });

    test(
      'stays while following has more, even with nothing else left',
      () async {
        following.handler = (token) =>
            token == null ? _page(['f1'], next: 'f-next') : _page(['f2']);

        final first = await repo.load();
        expect(first.nextPageToken, isNotNull);

        final second = await repo.load(pageToken: first.nextPageToken);
        expect(_ids(second), ['f2']);
        expect(second.nextPageToken, isNull);
      },
    );

    test('stays while recommended has more', () async {
      search.exploreMediaHandler = (_) => _page(['r1'], next: 'r-next');

      final first = await repo.load();

      expect(first.nextPageToken, isNotNull);
    });
  });

  test('rebuilds the viral pool for a token from an earlier session', () async {
    search.postsHandler = (query, tab, token) => query == 'a'
        ? SearchPostsPage(
            posts: [for (var i = 0; i < 4; i++) _post('v$i', likes: 100 - i)],
          )
        : const SearchPostsPage();
    final token = const ExploreFeedCursor(viralOffset: 2).encode();

    final page = await newRepo().load(pageSize: 6, pageToken: token);

    expect(count('trends:'), 1);
    expect(_ids(page), ['v2', 'v3']);
  });
}
