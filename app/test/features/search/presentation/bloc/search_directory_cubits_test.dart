import 'dart:async';

import 'package:dzeroth/features/search/data/recent_searches_store.dart';
import 'package:dzeroth/features/search/presentation/bloc/search_suggestions_cubit.dart';
import 'package:mocktail/mocktail.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/search_filters.dart';
import 'package:dzeroth/features/search/domain/search_query.dart';
import 'package:dzeroth/features/search/domain/search_results_tab.dart';
import 'package:dzeroth/features/search/presentation/bloc/search_communities_cubit.dart';
import 'package:dzeroth/features/search/presentation/bloc/search_results_cubit.dart';
import 'package:dzeroth/features/search/presentation/bloc/search_results_state.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_search_repository.dart';
import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/rigs/search_directory_rig.dart';

class _History extends Mock implements RecentSearchesStore {}

void main() {
  test('late reads after clear and close are ignored', () async {
    final store = _History();
    final c = SearchSuggestionsCubit(
      repository: FakeSearchRepository(),
      store: store,
      uid: 'u',
      trendsEnabled: false,
    );
    final first = Completer<List<String>>();
    final last = Completer<List<String>>();
    var reads = 0;
    when(() => store.read('u'))
        .thenAnswer((_) => ++reads == 1 ? first.future : last.future);
    when(() => store.clear('u')).thenAnswer((_) async {});
    when(() => store.add('u', 'x')).thenAnswer((_) async {});
    final initial = c.loadRecents();
    await c.clearRecents();
    first.complete(['stale']);
    await initial;
    expect(c.state.recents, isEmpty);
    final pending = c.remember('x');
    await pumpEventQueue();
    await c.close();
    last.complete(['x']);
    await pending;
    expect(c.state.recents, isEmpty);
  });

  test('communities: an expired token starts the results again', () async {
    final asked = <String?>[];
    final repo = FakeSearchRepository()
      ..communitiesHandler = (query, token) {
        asked.add(token);
        if (token == 'old') {
          throw const ValidationException('expired', field: 'page_token');
        }
        return SearchCommunitiesPage(
          nextPageToken: asked.length == 1 ? 'old' : null,
        );
      };
    final c = SearchCommunitiesCubit(repository: repo, query: 'go');
    addTearDown(c.close);
    await c.load();
    await c.loadMore();
    expect(asked, [null, 'old', null]);
    expect(c.state.loadMoreFailed, isFalse);
  });

  group('SearchResultsCubit from_following', () {
    late FakeSearchRepository repo;

    SearchResultsCubit cubit(SearchResultsTab tab) => SearchResultsCubit(
      repository: repo,
      tab: tab,
      query: SearchQuery.parse('#go'),
    );

    setUp(() {
      repo = FakeSearchRepository()
        ..postsHandler = (q, tab, token) => SearchPostsPage(
          posts: [postView(token == null ? 1 : 2, text: 'x')],
          nextPageToken: token == null ? 'next' : null,
        );
    });

    test(
      'setting it reloads from page 1 with the flag; paging keeps it',
      () async {
        final c = cubit(SearchResultsTab.latest);
        await c.load();
        await c.loadMore();
        expect(c.state.posts, hasLength(2));
        expect(repo.postsFromFollowing, [false, false]);

        await c.setFilters(const SearchFilters(fromFollowing: true));
        expect(repo.postsPageTokens.last, isNull);
        expect(c.state.posts, hasLength(1));
        expect(c.state.nextPageToken, 'next');
        await c.loadMore();
        expect(repo.postsFromFollowing, [false, false, true, true]);
        await c.close();
      },
    );

    test('unchanged value and tabs that ignore it ask nothing', () async {
      final latest = cubit(SearchResultsTab.latest);
      await latest.load();
      await latest.setFilters(const SearchFilters());
      final people = cubit(SearchResultsTab.people);
      await people.load();
      await people.setFilters(const SearchFilters(fromFollowing: true));
      expect(repo.calls, hasLength(1));
      await latest.close();
      await people.close();
    });

    test('a failure with the filter on keeps it for Retry', () async {
      final c = cubit(SearchResultsTab.media);
      await c.load();
      repo.error = const NetworkException('offline');
      await c.setFilters(const SearchFilters(fromFollowing: true));
      expect(c.state.status, SearchResultsStatus.error);
      repo.error = null;
      await c.load();
      expect(repo.postsFromFollowing.last, isTrue);
      await c.close();
    });
  });

  group('SearchCommunitiesCubit', () {
    late FakeSearchRepository repo;
    setUp(() => repo = FakeSearchRepository());

    SearchCommunitiesCubit make() =>
        SearchCommunitiesCubit(repository: repo, query: 'co');

    blocTest<SearchCommunitiesCubit, SearchCommunitiesState>(
      'load then page, no duplicates, the last page ends it',
      build: () {
        repo.communitiesHandler = (q, token) => token == null
            ? SearchCommunitiesPage(
                communities: [searchCommunity('1')],
                nextPageToken: 't',
              )
            : SearchCommunitiesPage(
                communities: [searchCommunity('1'), searchCommunity('2')],
              );
        return make();
      },
      act: (c) async {
        await c.load();
        await c.loadMore();
        await c.loadMore();
      },
      verify: (c) {
        expect(c.state.communities.map((x) => x.communityId), ['1', '2']);
        expect(c.state.hasMore, isFalse);
        expect(repo.calls, ['communities:co', 'communities:co']);
      },
    );

    test(
      'first page failure is an error; a next page failure keeps rows',
      () async {
        repo.error = const SearchRateLimitedException();
        final c = make();
        await c.load();
        expect(c.state.status, SearchCommunitiesStatus.error);
        expect(c.state.error, isA<RateLimitedException>());

        repo.error = null;
        repo.communitiesHandler = (q, token) => SearchCommunitiesPage(
          communities: [searchCommunity('1')],
          nextPageToken: 't',
        );
        await c.load();
        repo.error = const NetworkException('offline');
        await c.loadMore();
        expect(c.state.communities, hasLength(1));
        expect(c.state.loadMoreFailed, isTrue);
        expect(c.state.hasMore, isTrue);
        await c.close();
      },
    );
  });
}
