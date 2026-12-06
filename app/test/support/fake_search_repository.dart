import 'dart:async';

import 'package:dzeroth/features/search/data/search_repository.dart';

/// A scriptable [SearchRepository] for widget and bloc tests. Set the
/// `*Result` fields, or `error` to make every call throw; `calls` records
/// what was asked, in order (`people:ab`, `posts:go:SEARCH_TAB_TOP`,
/// `trends:`). Set a `*Gate` completer to hold an answer.
class FakeSearchRepository implements SearchRepository {
  /// How many times [clearSession] ran.
  int clears = 0;

  @override
  void clearSession() => clears++;

  SearchPeopleResult peopleResult = const SearchPeopleResult();
  SearchPostsPage postsResult = const SearchPostsPage();
  TrendsResult trendsResult = const TrendsResult();

  /// When set, answers `searchPosts` instead of [postsResult] (per query, tab
  /// and page token), so a test can script several hashtags and pages.
  SearchPostsPage Function(String query, SearchTab tab, String? pageToken)?
  postsHandler;

  SearchListsPage listsResult = const SearchListsPage();
  SearchCommunitiesPage communitiesResult = const SearchCommunitiesPage();

  /// Per-call answers for the paged directory tabs (query, page token).
  SearchListsPage Function(String query, String? pageToken)? listsHandler;
  SearchCommunitiesPage Function(String query, String? pageToken)?
  communitiesHandler;

  /// The `fromFollowing` of every `searchPosts`, in order.
  final List<bool> postsFromFollowing = [];

  /// Thrown by every call when set.
  Object? error;

  /// When set, the matching call waits for it before answering.
  Completer<void>? peopleGate;
  Completer<void>? postsGate;
  Completer<void>? listsGate;
  Completer<void>? communitiesGate;
  Completer<void>? trendsGate;

  /// The global media feed: `exploreMediaHandler` answers per page token when
  /// set, else [exploreMediaResult].
  SearchPostsPage exploreMediaResult = const SearchPostsPage();
  SearchPostsPage Function(String? pageToken)? exploreMediaHandler;

  /// Gate for the global media feed's calls.
  Completer<void>? exploreMediaGate;

  /// The page token of every `exploreMedia`, in order (null for the first).
  final List<String?> exploreMediaTokens = [];

  /// The page size of every `exploreMedia`, in order.
  final List<int> exploreMediaPageSizes = [];

  /// The global post feed, like the media feed above.
  SearchPostsPage explorePostsResult = const SearchPostsPage();
  SearchPostsPage Function(String? pageToken)? explorePostsHandler;
  Completer<void>? explorePostsGate;
  final List<String?> explorePostsTokens = [];

  final List<String> calls = [];
  final List<String> peopleQueries = [];
  final List<String?> postsPageTokens = [];

  /// The page size of every `searchPosts`, in order.
  final List<int> postsPageSizes = [];

  @override
  Future<SearchPeopleResult> searchPeople(String query, {int limit = 5}) async {
    calls.add('people:$query');
    peopleQueries.add(query);
    await peopleGate?.future;
    final e = error;
    if (e != null) throw e;
    return peopleResult;
  }

  @override
  Future<SearchPostsPage> searchPosts(
    String query, {
    required SearchTab tab,
    String? pageToken,
    int pageSize = 20,
    bool fromFollowing = false,
  }) async {
    calls.add('posts:$query:${tab.name}');
    postsPageTokens.add(pageToken);
    postsPageSizes.add(pageSize);
    postsFromFollowing.add(fromFollowing);
    await postsGate?.future;
    final e = error;
    if (e != null) throw e;
    return postsHandler?.call(query, tab, pageToken) ?? postsResult;
  }

  @override
  Future<SearchPostsPage> exploreMedia({
    String? pageToken,
    int pageSize = 20,
  }) async {
    calls.add('explore_media');
    exploreMediaTokens.add(pageToken);
    exploreMediaPageSizes.add(pageSize);
    await exploreMediaGate?.future;
    final e = error;
    if (e != null) throw e;
    return exploreMediaHandler?.call(pageToken) ?? exploreMediaResult;
  }

  @override
  Future<SearchPostsPage> explorePosts({
    String? pageToken,
    int pageSize = 20,
  }) async {
    calls.add('explore_posts');
    explorePostsTokens.add(pageToken);
    await explorePostsGate?.future;
    final e = error;
    if (e != null) throw e;
    return explorePostsHandler?.call(pageToken) ?? explorePostsResult;
  }

  @override
  Future<SearchListsPage> searchLists(
    String query, {
    String? pageToken,
    int pageSize = 20,
  }) async {
    calls.add('lists:$query');
    await listsGate?.future;
    final e = error;
    if (e != null) throw e;
    return listsHandler?.call(query, pageToken) ?? listsResult;
  }

  @override
  Future<SearchCommunitiesPage> searchCommunities(
    String query, {
    String? pageToken,
    int pageSize = 20,
  }) async {
    calls.add('communities:$query');
    await communitiesGate?.future;
    final e = error;
    if (e != null) throw e;
    return communitiesHandler?.call(query, pageToken) ?? communitiesResult;
  }

  @override
  Future<TrendsResult> getTrends({int limit = 10, String prefix = ''}) async {
    calls.add('trends:$prefix');
    await trendsGate?.future;
    final e = error;
    if (e != null) throw e;
    return trendsResult;
  }
}
