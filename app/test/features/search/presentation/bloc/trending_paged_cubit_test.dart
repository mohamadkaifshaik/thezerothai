import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/presentation/bloc/trending_paged_cubit.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_search_repository.dart';

// The paging rules every PagedTrendingCubit shares (follow the token past
// short pages, bounded rounds, stall, expired token, refresh), run through a
// minimal cubit over `ExploreMedia`.

pb.PostView _post(String id) => pb.PostView(post: pb.Post(postId: id));

SearchPostsPage _page(List<pb.PostView> posts, String? token) =>
    SearchPostsPage(posts: posts, nextPageToken: token);

class _State {
  const _State(this.snap, this.ids);
  final PagedSnapshot snap;
  final List<String> ids;
}

class _Cubit extends PagedTrendingCubit<_State> {
  _Cubit(this._repository)
    : super(const _State(PagedSnapshot(), []), maxCalls: 3, wantedPerMore: 12);

  final SearchRepository _repository;

  @override
  Future<SearchPostsPage> fetchPage(String? token) =>
      _repository.exploreMedia(pageToken: token, pageSize: 20);

  @override
  int visibleCount(List<List<pb.PostView>> pages) => _ids(pages).length;

  @override
  _State buildState(PagedSnapshot s, List<List<pb.PostView>> pages) =>
      _State(s, _ids(pages));

  static List<String> _ids(List<List<pb.PostView>> pages) => [
    for (final page in pages)
      for (final view in page) view.post.postId,
  ];
}

void main() {
  group('PagedTrendingCubit', () {
    test('first page is ready with a next page', () async {
      final repo = FakeSearchRepository()
        ..exploreMediaHandler = (token) => token == null
            ? _page([_post('a'), _post('b')], 'next')
            : _page([_post('c')], null);
      final cubit = _Cubit(repo);
      await cubit.start();
      expect(cubit.state.snap.status, PagedStatus.ready);
      expect(cubit.state.ids, ['a', 'b']);
      expect(cubit.state.snap.hasMore, isTrue);
      expect(repo.exploreMediaTokens, [null]);
      await cubit.close();
    });

    test('start asks once', () async {
      final repo = FakeSearchRepository()
        ..exploreMediaResult = _page([_post('a')], null);
      final cubit = _Cubit(repo);
      await cubit.start();
      await cubit.start();
      expect(repo.exploreMediaTokens, [null]);
      await cubit.close();
    });

    test('an empty first page with a token follows it', () async {
      final repo = FakeSearchRepository()
        ..exploreMediaHandler = (token) =>
            token == null ? _page(const [], 'next') : _page([_post('x')], null);
      final cubit = _Cubit(repo);
      await cubit.start();
      expect(cubit.state.ids, ['x']);
      expect(cubit.state.snap.hasMore, isFalse);
      expect(repo.exploreMediaTokens, [null, 'next']);
      await cubit.close();
    });

    test(
      'feature off for the caller is unavailable and never retried',
      () async {
        final repo = FakeSearchRepository()
          ..error = const SearchUnavailableException('trending_media');
        final cubit = _Cubit(repo);
        await cubit.start();
        expect(cubit.state.snap.status, PagedStatus.unavailable);
        await cubit.retry();
        expect(cubit.state.snap.status, PagedStatus.unavailable);
        await cubit.close();
      },
    );

    test('a failed first page is failed, and retry asks again', () async {
      final repo = FakeSearchRepository()..error = Exception('boom');
      final cubit = _Cubit(repo);
      await cubit.start();
      expect(cubit.state.snap.status, PagedStatus.failed);
      repo.error = null;
      repo.exploreMediaResult = _page([_post('a')], null);
      await cubit.retry();
      expect(cubit.state.snap.status, PagedStatus.ready);
      expect(cubit.state.ids, ['a']);
      await cubit.close();
    });

    test(
      'loadMore appends the next page and clears the token at the end',
      () async {
        final repo = FakeSearchRepository()
          ..exploreMediaHandler = (token) => token == null
              ? _page([_post('a')], 'p2')
              : _page([_post('b')], null);
        final cubit = _Cubit(repo);
        await cubit.start();
        await cubit.loadMore();
        expect(cubit.state.ids, ['a', 'b']);
        expect(cubit.state.snap.hasMore, isFalse);
        expect(cubit.state.snap.loadingMore, isFalse);
        expect(repo.exploreMediaTokens, [null, 'p2']);
        await cubit.close();
      },
    );

    test(
      'a failed later page keeps the rows; retryMore answers them',
      () async {
        final repo = FakeSearchRepository()
          ..exploreMediaHandler = (token) => token == null
              ? _page([_post('a')], 'p2')
              : throw Exception('page');
        final cubit = _Cubit(repo);
        await cubit.start();
        await cubit.loadMore();
        expect(cubit.state.snap.status, PagedStatus.ready);
        expect(cubit.state.ids, ['a']);
        expect(cubit.state.snap.pagingFailed, isTrue);
        repo.exploreMediaHandler = (_) => _page([_post('b')], null);
        await cubit.retryMore();
        expect(cubit.state.ids, ['a', 'b']);
        expect(cubit.state.snap.pagingFailed, isFalse);
        await cubit.close();
      },
    );

    test('loadMore does nothing without a next page', () async {
      final repo = FakeSearchRepository()
        ..exploreMediaResult = _page([_post('a')], null);
      final cubit = _Cubit(repo);
      await cubit.start();
      await cubit.loadMore();
      expect(repo.exploreMediaTokens, [null]);
      await cubit.close();
    });

    test('empty pages with a token stall after 3 calls; only '
        'continueAfterStall asks again', () async {
      var round = 0;
      final repo = FakeSearchRepository()
        ..exploreMediaHandler = (_) =>
            ++round <= 3 ? _page(const [], 'n') : _page([_post('a')], null);
      final cubit = _Cubit(repo);
      await cubit.start();
      expect(repo.exploreMediaTokens, [null, 'n', 'n']);
      expect(cubit.state.snap.stalled, isTrue);
      await cubit.loadMore();
      expect(repo.exploreMediaTokens, hasLength(3));
      await cubit.continueAfterStall();
      expect(cubit.state.ids, ['a']);
      expect(cubit.state.snap.stalled, isFalse);
      await cubit.close();
    });

    test('an expired token restarts from page one silently', () async {
      var expired = true;
      final repo = FakeSearchRepository()
        ..exploreMediaHandler = (t) {
          if (t == null) return _page([_post('a')], 'old');
          if (expired) {
            expired = false;
            throw const SearchInvalidQueryException(field: 'page_token');
          }
          return _page(const [], null);
        };
      final cubit = _Cubit(repo);
      await cubit.start();
      await cubit.loadMore();
      expect(repo.exploreMediaTokens, [null, 'old', null, 'old']);
      expect(cubit.state.snap.pagingFailed, isFalse);
      expect(cubit.state.snap.resetSerial, 1);
      expect(cubit.state.ids, ['a']);
      await cubit.close();
    });

    test('refresh keeps the rows when it fails', () async {
      final repo = FakeSearchRepository()
        ..exploreMediaResult = _page([_post('a')], null);
      final cubit = _Cubit(repo);
      await cubit.start();
      repo.error = Exception('down');
      await cubit.refresh();
      expect(cubit.state.ids, ['a']);
      expect(cubit.state.snap.notice, isNotNull);
      repo.error = null;
      repo.exploreMediaResult = _page([_post('b'), _post('a')], null);
      await cubit.refresh();
      expect(cubit.state.ids, ['b', 'a']);
      expect(cubit.state.snap.notice, isNull);
      await cubit.close();
    });
  });
}
