import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/rate_limit_hold.dart';
import '../../../gen/dzeroth/communities/v1/communities.pb.dart' show Community;
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' show UserListItem;
import '../../../gen/dzeroth/lists/v1/lists.pb.dart' show ListInfo;
import '../../../gen/dzeroth/posts/v1/posts.pb.dart' show PostView;
import '../../../gen/dzeroth/search/v1/search.pb.dart' as pb;
import '../../../gen/dzeroth/search/v1/search.pb.dart' show Trend;
import '../../../gen/dzeroth/search/v1/search.pbenum.dart' show SearchTab;

export '../../../gen/dzeroth/communities/v1/communities.pb.dart' show Community;
export '../../../gen/dzeroth/graph/v1/graph.pb.dart' show UserListItem;
export '../../../gen/dzeroth/lists/v1/lists.pb.dart' show ListInfo;
export '../../../gen/dzeroth/posts/v1/posts.pb.dart' show PostView;
export '../../../gen/dzeroth/search/v1/search.pb.dart' show Trend;
export '../../../gen/dzeroth/search/v1/search.pbenum.dart' show SearchTab;

/// Search is off for this caller or for everyone (FAILED_PRECONDITION +
/// FEATURE_DISABLED). Hide the entry points; never retry.
class SearchUnavailableException implements Exception {
  const SearchUnavailableException([this.feature]);

  /// The server's `metadata["feature"]`: `search` or `trends`.
  final String? feature;

  @override
  String toString() => 'Search is not available.';
}

/// RATE_LIMITED (a per-minute bucket or the `search_people_daily` cap). Show a friendly message; offer retry after
/// [retryAfter] when known. [isDaily] limits reset at IST midnight.
class SearchRateLimitedException implements Exception {
  const SearchRateLimitedException({this.retryAfter, this.isDaily = false});

  final Duration? retryAfter;
  final bool isDaily;

  @override
  String toString() => 'Too many searches. Try again later.';
}

/// VALIDATION on `query` (or page_token, which a caller answers by searching
/// again with no token). [field] is the server's `metadata["field"]`.
class SearchInvalidQueryException implements Exception {
  const SearchInvalidQueryException({this.field});

  final String? field;

  @override
  String toString() => 'That search is not valid.';
}

/// Maps the typed transport errors to the search ones; everything else
/// (network, paused, unavailable, unknown) is passed through unchanged for
/// the shared error views.
Object mapSearchError(Object error) {
  if (error is FeatureDisabledException) {
    return SearchUnavailableException(error.feature);
  }
  if (error is RateLimitedException) {
    return SearchRateLimitedException(
      retryAfter: error.retryAfter,
      isDaily: error.isDaily,
    );
  }
  if (error is ValidationException) {
    return SearchInvalidQueryException(field: error.field);
  }
  return error;
}

class SearchPeopleResult {
  const SearchPeopleResult({
    this.users = const [],
    this.unsupportedQuery = false,
  });

  final List<UserListItem> users;
  final bool unsupportedQuery;
}

class SearchPostsPage {
  const SearchPostsPage({
    this.posts = const [],
    this.nextPageToken,
    this.normalizedTag = '',
    this.unsupportedQuery = false,
  });

  final List<PostView> posts;

  /// Null when there is no more; a MEDIA page can be empty while this is set.
  final String? nextPageToken;
  final String normalizedTag;
  final bool unsupportedQuery;
}

/// One page of SearchLists. A page can be short or empty while
/// [nextPageToken] is set (the server drops rows after the query).
class SearchListsPage {
  const SearchListsPage({this.lists = const [], this.nextPageToken});

  final List<ListInfo> lists;

  /// Null when there is no more.
  final String? nextPageToken;
}

/// One page of SearchCommunities (short only at the end).
class SearchCommunitiesPage {
  const SearchCommunitiesPage({
    this.communities = const [],
    this.nextPageToken,
  });

  final List<Community> communities;
  final String? nextPageToken;
}

class TrendsResult {
  const TrendsResult({this.trends = const [], this.computedAt, this.latest});

  final List<Trend> trends;

  /// When the server computed the list; null when there is no list yet.
  final DateTime? computedAt;

  /// The newest hashtag (the Latest row), null when the server has none or the
  /// answer is for a prefix.
  final Trend? latest;
}

/// The only caller of SearchService. Read-only: no idempotency
/// keys, no retries beyond the transport's.
abstract class SearchRepository {
  /// Handle-prefix people (`limit` 0 => 10 server side; no pagination).
  /// Throws [SearchUnavailableException], [SearchRateLimitedException],
  /// [SearchInvalidQueryException].
  Future<SearchPeopleResult> searchPeople(String query, {int limit = 5});

  /// Posts for one hashtag; pass the previous page's token for the next page.
  /// [fromFollowing] (the `search_filters` flag is the caller's to check)
  /// keeps only posts by accounts the caller follows; a token is bound to it.
  Future<SearchPostsPage> searchPosts(
    String query, {
    required SearchTab tab,
    String? pageToken,
    int pageSize = 20,
    bool fromFollowing = false,
  });

  /// The global media feed (Trending): the newest photos of every public
  /// author, paged. A page can be short or empty while the token is set. The
  /// caller checks `search` and `trending_media`.
  Future<SearchPostsPage> exploreMedia({String? pageToken, int pageSize = 20});

  /// Public Lists whose name starts with [query] (1-30 code points, the
  /// caller checks `search_lists` and `lists`).
  Future<SearchListsPage> searchLists(
    String query, {
    String? pageToken,
    int pageSize = 20,
  });

  /// Communities whose name starts with [query] (the caller checks
  /// `search_lists` and `communities`).
  Future<SearchCommunitiesPage> searchCommunities(
    String query, {
    String? pageToken,
    int pageSize = 20,
  });

  /// Trending hashtags; [prefix] filters for typeahead.
  Future<TrendsResult> getTrends({int limit = 10, String prefix = ''});

  /// Sign-out or a switch of account: the next account must not inherit the
  /// previous one's rate-limit hold.
  void clearSession();
}

/// One [RateLimitHold] per server bucket the search RPCs are charged to, so a
/// RATE_LIMITED answer only holds back the reads that share its bucket.
///
/// The server's buckets (ratelimit_config.go): SearchPeople has its own
/// per-minute bucket and the only daily cap (`search_people_daily`, held until
/// IST midnight); SearchPosts, ExploreMedia, ExplorePosts and ExploreFeed share
/// one; SearchLists and SearchCommunities share one; GetTrends is on the
/// default per-user bucket. A per-minute RATE_LIMITED answer carries no limit
/// name, so the hold is chosen by the RPC that got it, never by the answer.
class SearchRateLimitHolds {
  SearchRateLimitHolds({Duration Function()? monotonic})
    : people = RateLimitHold(monotonic: monotonic),
      posts = RateLimitHold(monotonic: monotonic),
      directory = RateLimitHold(monotonic: monotonic),
      trends = RateLimitHold(monotonic: monotonic);

  /// SearchPeople (per-minute bucket and the daily cap).
  final RateLimitHold people;

  /// SearchPosts, ExploreMedia, ExplorePosts and ExploreFeed.
  final RateLimitHold posts;

  /// SearchLists and SearchCommunities.
  final RateLimitHold directory;

  /// GetTrends.
  final RateLimitHold trends;

  /// Forgets every hold (sign-out or a switch of account).
  void clear() {
    people.clear();
    posts.clear();
    directory.clear();
    trends.clear();
  }
}

class ConnectSearchRepository implements SearchRepository {
  /// [rateLimitHolds] is shared with the ExploreFeed repository (which takes
  /// its `posts` hold); without one the repository keeps its own.
  ConnectSearchRepository({
    required ApiClient apiClient,
    SearchRateLimitHolds? rateLimitHolds,
    void Function(Object error, StackTrace stack)? onUnexpectedError,
  }) : _apiClient = apiClient,
       _holds = rateLimitHolds ?? SearchRateLimitHolds(),
       _onUnexpectedError = onUnexpectedError;

  final ApiClient _apiClient;
  final SearchRateLimitHolds _holds;
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;

  @override
  void clearSession() => _holds.clear();

  /// Sends [call] unless [hold] is still holding back a RATE_LIMITED answer,
  /// and records a new one on [hold] alone.
  Future<T> _read<T>(RateLimitHold hold, Future<T> Function() call) async {
    final held = hold.check();
    if (held != null) throw mapSearchError(held);
    try {
      return await guardApiCall(call);
    } on RateLimitedException catch (error) {
      hold.record(error);
      throw mapSearchError(error);
    } on UnknownApiException catch (error, stack) {
      _onUnexpectedError?.call(error, stack);
      rethrow;
    } on AppException catch (error) {
      throw mapSearchError(error);
    }
  }

  @override
  Future<SearchPeopleResult> searchPeople(String query, {int limit = 5}) async {
    final response = await _read(
      _holds.people,
      () => _apiClient.search.searchPeople(
        pb.SearchPeopleRequest(query: query, limit: limit),
      ),
    );
    return SearchPeopleResult(
      users: response.users,
      unsupportedQuery: response.unsupportedQuery,
    );
  }

  @override
  Future<SearchPostsPage> searchPosts(
    String query, {
    required SearchTab tab,
    String? pageToken,
    int pageSize = 20,
    bool fromFollowing = false,
  }) async {
    final response = await _read(
      _holds.posts,
      () => _apiClient.search.searchPosts(
        pb.SearchPostsRequest(
          query: query,
          tab: tab,
          pageSize: pageSize,
          pageToken: pageToken ?? '',
          // Left unset when off, so the server never checks the flag.
          fromFollowing: fromFollowing ? true : null,
        ),
      ),
    );
    return SearchPostsPage(
      posts: response.posts,
      nextPageToken: response.nextPageToken.isEmpty
          ? null
          : response.nextPageToken,
      normalizedTag: response.normalizedTag,
      unsupportedQuery: response.unsupportedQuery,
    );
  }

  @override
  Future<SearchPostsPage> exploreMedia({
    String? pageToken,
    int pageSize = 20,
  }) async {
    final response = await _read(
      _holds.posts,
      () => _apiClient.search.exploreMedia(
        pb.ExploreMediaRequest(pageSize: pageSize, pageToken: pageToken ?? ''),
      ),
    );
    return SearchPostsPage(
      posts: response.posts,
      nextPageToken: response.nextPageToken.isEmpty
          ? null
          : response.nextPageToken,
    );
  }

  @override
  Future<SearchListsPage> searchLists(
    String query, {
    String? pageToken,
    int pageSize = 20,
  }) async {
    final response = await _read(
      _holds.directory,
      () => _apiClient.search.searchLists(
        pb.SearchListsRequest(
          query: query,
          pageSize: pageSize,
          pageToken: pageToken ?? '',
        ),
      ),
    );
    return SearchListsPage(
      lists: response.lists,
      nextPageToken: response.nextPageToken.isEmpty
          ? null
          : response.nextPageToken,
    );
  }

  @override
  Future<SearchCommunitiesPage> searchCommunities(
    String query, {
    String? pageToken,
    int pageSize = 20,
  }) async {
    final response = await _read(
      _holds.directory,
      () => _apiClient.search.searchCommunities(
        pb.SearchCommunitiesRequest(
          query: query,
          pageSize: pageSize,
          pageToken: pageToken ?? '',
        ),
      ),
    );
    return SearchCommunitiesPage(
      communities: response.communities,
      nextPageToken: response.nextPageToken.isEmpty
          ? null
          : response.nextPageToken,
    );
  }

  @override
  Future<TrendsResult> getTrends({int limit = 10, String prefix = ''}) async {
    final response = await _read(
      _holds.trends,
      () => _apiClient.search.getTrends(
        pb.GetTrendsRequest(limit: limit, prefix: prefix),
      ),
    );
    return TrendsResult(
      trends: response.trends,
      computedAt: response.hasComputedAt()
          ? response.computedAt.toDateTime()
          : null,
      latest: response.hasLatest() ? response.latest : null,
    );
  }
}
