import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/search/v1/search.pb.dart' as pb;
import '../../../gen/dzeroth/search/v1/search.pbenum.dart' as pbe;
import '../domain/explore_feed.dart';
import 'search_repository.dart' show mapSearchError;

/// The Explore grid from the server-composed `ExploreFeed` RPC (gated by the
/// `explore_feed` flag): the server weaves the following, viral and
/// recommended feeds and keeps the "not interested" set, so this holds no
/// state. Errors are mapped as `ExploreMedia`'s are ([mapSearchError]), so
/// FEATURE_DISABLED is a `SearchUnavailableException`.
class RpcExploreFeedRepository implements ExploreFeedRepository {
  RpcExploreFeedRepository({required ApiClient apiClient})
    : _apiClient = apiClient;

  final ApiClient _apiClient;

  @override
  Future<ExploreFeedPage> load({String? pageToken, int pageSize = 24}) async {
    final response = await _call(
      () => _apiClient.search.exploreFeed(
        pb.ExploreFeedRequest(pageSize: pageSize, pageToken: pageToken ?? ''),
      ),
    );
    final items = <ExploreFeedItem>[];
    for (final item in response.items) {
      final source = _sourceOf(item.source);
      // A source this app does not know (a newer server) is dropped.
      if (source == null || !item.hasPost()) continue;
      items.add(ExploreFeedItem(post: item.post, source: source));
    }
    return ExploreFeedPage(
      items: items,
      nextPageToken: response.nextPageToken.isEmpty
          ? null
          : response.nextPageToken,
    );
  }

  /// Hides [postId] from the caller's feed for good. Errors propagate.
  @override
  Future<void> markNotInterested(String postId) async {
    await _call(
      () => _apiClient.search.markNotInterested(
        pb.MarkNotInterestedRequest(postId: postId),
      ),
    );
  }

  /// Nothing is held between loads.
  @override
  void clearSession() {}

  Future<T> _call<T>(Future<T> Function() call) async {
    try {
      return await guardApiCall(call);
    } on UnknownApiException {
      rethrow;
    } on AppException catch (error) {
      throw mapSearchError(error);
    }
  }

  ExploreFeedSource? _sourceOf(pbe.ExploreFeedSource source) {
    if (source == pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_FOLLOWING) {
      return ExploreFeedSource.following;
    }
    if (source == pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_VIRAL) {
      return ExploreFeedSource.viral;
    }
    if (source == pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_RECOMMENDED) {
      return ExploreFeedSource.recommended;
    }
    return null;
  }
}
