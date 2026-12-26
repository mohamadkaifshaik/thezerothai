import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/search_filters.dart';
import 'package:dzeroth/features/search/domain/search_query.dart';
import 'package:dzeroth/features/search/domain/search_results_tab.dart';
import 'package:dzeroth/features/search/presentation/bloc/search_results_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../../support/fakes/fake_search_repository.dart';
import '../../../../support/fixtures/posts_fixtures.dart';

/// Automatic paging of a post tab: it follows the token through short pages
/// but pauses after [SearchResultsCubit.maxEmptyPagesInARow] pages in a row
/// that add no row, so a sparse tag is not walked to its end on its own.
void main() {
  late FakeSearchRepository repo;
  late Map<String?, SearchPostsPage> pages;

  SearchPostsPage page(List<int> ids, {String? token}) => SearchPostsPage(
    posts: [for (final n in ids) postView(n, text: 'tagged $n')],
    nextPageToken: token,
  );

  SearchResultsCubit cubit({SearchResultsTab tab = SearchResultsTab.media}) =>
      SearchResultsCubit(
        repository: repo,
        tab: tab,
        query: SearchQuery.parse('#go'),
      );

  setUp(() {
    pages = {};
    repo = FakeSearchRepository()
      ..postsHandler = (query, tab, token) =>
          pages[token] ?? const SearchPostsPage();
  });

  /// Page 1 has one row; every later page is empty with a token, up to [n].
  void emptyPagesAfterFirst(int n) {
    pages[null] = page([1], token: 'p1');
    for (var i = 1; i <= n; i++) {
      pages['p$i'] = page([], token: 'p${i + 1}');
    }
  }

  test('pauses after three empty pages in a row with a token left', () async {
    emptyPagesAfterFirst(10);
    final c = cubit();
    await c.load();
    for (var i = 0; i < 10; i++) {
      await c.loadMore();
    }

    expect(repo.postsPageTokens, [null, 'p1', 'p2', 'p3']);
    expect(c.state.pagingPaused, isTrue);
    expect(c.state.hasMore, isTrue);
    expect(c.state.posts, hasLength(1));
    await c.close();
  });

  test('showMore asks the next page and allows three more', () async {
    emptyPagesAfterFirst(10);
    final c = cubit();
    await c.load();
    for (var i = 0; i < 5; i++) {
      await c.loadMore();
    }

    await c.showMore();
    expect(c.state.pagingPaused, isFalse);
    for (var i = 0; i < 5; i++) {
      await c.loadMore();
    }

    expect(repo.postsPageTokens, [null, 'p1', 'p2', 'p3', 'p4', 'p5', 'p6']);
    expect(c.state.pagingPaused, isTrue);
    await c.close();
  });

  test('showMore does nothing while paging is not paused', () async {
    pages[null] = page([1], token: 'p1');
    pages['p1'] = page([2]);
    final c = cubit();
    await c.load();
    await c.showMore();

    expect(repo.postsPageTokens, [null]);
    await c.close();
  });

  test('a page that adds a row starts the count again', () async {
    pages[null] = page([1], token: 'p1');
    pages['p1'] = page([], token: 'p2');
    pages['p2'] = page([], token: 'p3');
    pages['p3'] = page([2], token: 'p4');
    pages['p4'] = page([], token: 'p5');
    pages['p5'] = page([], token: 'p6');
    pages['p6'] = page([3]);
    final c = cubit();
    await c.load();
    for (var i = 0; i < 10; i++) {
      await c.loadMore();
    }

    expect(repo.postsPageTokens, hasLength(7));
    expect(c.state.pagingPaused, isFalse);
    expect(c.state.hasMore, isFalse);
    expect(c.state.posts, hasLength(3));
    await c.close();
  });

  test('a page of rows already shown counts as empty', () async {
    pages[null] = page([1], token: 'p1');
    pages['p1'] = page([1], token: 'p2');
    pages['p2'] = page([1], token: 'p3');
    pages['p3'] = page([1], token: 'p4');
    pages['p4'] = page([2]);
    final c = cubit(tab: SearchResultsTab.latest);
    await c.load();
    for (var i = 0; i < 10; i++) {
      await c.loadMore();
    }

    expect(repo.postsPageTokens, [null, 'p1', 'p2', 'p3']);
    expect(c.state.pagingPaused, isTrue);
    expect(c.state.posts, hasLength(1));
    await c.close();
  });

  test('an empty last page ends the list without pausing', () async {
    pages[null] = page([1], token: 'p1');
    pages['p1'] = page([], token: 'p2');
    pages['p2'] = page([], token: 'p3');
    pages['p3'] = page([]);
    final c = cubit();
    await c.load();
    for (var i = 0; i < 5; i++) {
      await c.loadMore();
    }

    expect(c.state.hasMore, isFalse);
    expect(c.state.pagingPaused, isFalse);
    await c.close();
  });

  test('refresh and load start the count again', () async {
    emptyPagesAfterFirst(10);
    final c = cubit();
    await c.load();
    for (var i = 0; i < 5; i++) {
      await c.loadMore();
    }
    expect(c.state.pagingPaused, isTrue);

    await c.refresh();
    expect(c.state.pagingPaused, isFalse);
    await c.loadMore();
    expect(repo.postsPageTokens.last, 'p1');

    await c.load();
    expect(c.state.pagingPaused, isFalse);
    await c.close();
  });

  group('the date filter', () {
    final now = DateTime.now();
    SearchPostsPage aged(List<int> days, {String? token}) => SearchPostsPage(
      posts: [
        for (final d in days)
          postView(d + 1)
            ..post.createdAt = Timestamp.fromDateTime(
              DateTime(now.year, now.month, now.day - d, 0, 0, 1),
            ),
      ],
      nextPageToken: token,
    );

    SearchResultsCubit filtered(SearchWhen when) => SearchResultsCubit(
      repository: repo,
      tab: SearchResultsTab.latest,
      query: SearchQuery.parse('#go'),
      filters: SearchFilters(when: when),
    );

    test(
      'keeps today, or seven days, and stops at the first older page',
      () async {
        pages
          ..[null] = aged([0, 3], token: 'p1')
          ..['p1'] = aged([6, 7], token: 'p2');
        final today = filtered(SearchWhen.today);
        await today.load();
        expect(
          [for (final v in today.state.posts) int.parse(v.post.postId)],
          [1],
        );
        // The page ended before today: no later one has a post of today.
        expect(today.state.hasMore, isFalse);

        final week = filtered(SearchWhen.week);
        await week.load();
        expect(week.state.hasMore, isTrue);
        await week.loadMore();
        expect(
          [for (final v in week.state.posts) int.parse(v.post.postId)],
          [1, 4, 7],
        );
        expect(week.state.hasMore, isFalse);
        await today.close();
        await week.close();
      },
    );
  });

  test('an expired token starts the results again', () async {
    pages[null] = page([1], token: 'old');
    repo.postsHandler = (query, tab, token) => token == 'old'
        ? throw const ValidationException('expired', field: 'page_token')
        : pages[token]!;
    final c = cubit();
    await c.load();
    pages[null] = page([2]);
    await c.loadMore();
    expect(repo.postsPageTokens, [null, 'old', null]);
    expect(c.state.notice, isNull);
    expect(c.state.hasMore, isFalse);
    await c.close();
  });
}
