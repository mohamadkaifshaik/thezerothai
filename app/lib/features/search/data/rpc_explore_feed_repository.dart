import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/rate_limit_hold.dart';
import '../../../gen/dzeroth/search/v1/search.pb.dart' as pb;
import '../../../gen/dzeroth/search/v1/search.pbenum.dart' as pbe;
import '../domain/explore_feed.dart';
import 'search_repository.dart' show mapSearchError;

/// The Explore grid from the server-composed `ExploreFeed` RPC (gated by the
/// `explore_feed` flag): the server weaves the following, viral and
/// recommended feeds and keeps the "not interested" set, so this holds no
/// feed state. Errors are mapped as `ExploreMedia`'s are ([mapSearchError]),
/// so FEATURE_DISABLED is a `SearchUnavailableException`.
///
/// [rateLimitHold] is the search repository's `posts` hold
/// (`SearchRateLimitHolds.posts`; ExploreFeed shares the SearchPosts bucket
/// on the server): after a RATE_LIMITED answer, [load]
/// short-circuits until the hold expires, as `ConnectSearchRepository` reads
/// do. [markNotInterested] is on another bucket and ignores it. Without a
/// hold nothing is held. [onUnexpectedError] receives an
/// [UnknownApiException] before it is rethrown, as in the search repository.
class RpcExploreFeedRepository implements ExploreFeedRepository {
  RpcExploreFeedRepository({
    required ApiClient apiClient,
    RateLimitHold? rateLimitHold,
    void Function(Object error, StackTrace stack)? onUnexpectedError,
  }) : _apiClient = apiClient,
       _hold = rateLimitHold,
       _onUnexpectedError = onUnexpectedError;

  final ApiClient _apiClient;
  final RateLimitHold? _hold;
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;

  @override
  Future<ExploreFeedPage> load({String? pageToken, int pageSize = 24}) async {
    final held = _hold?.check();
    if (held != null) throw mapSearchError(held);
    final response = await _call(
      () => _apiClient.search.exploreFeed(
        pb.ExploreFeedRequest(pageSize: pageSize, pageToken: pageToken ?? ''),
      ),
      hold: _hold,
    );
    final items = <ExploreFeedItem>[];
    for (final item in response.items) {
      if (!item.hasPost()) continue;
      items.add(
        ExploreFeedItem(post: item.post, source: _sourceOf(item.source)),
      );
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

  /// Sign-out or a switch of account: releases the rate-limit hold (shared
  /// with the search repository, so the next account starts clear).
  @override
  void clearSession() => _hold?.clear();

  /// [hold], when given, records a RATE_LIMITED answer.
  Future<T> _call<T>(Future<T> Function() call, {RateLimitHold? hold}) async {
    try {
      return await guardApiCall(call);
    } on RateLimitedException catch (error) {
      hold?.record(error);
      throw mapSearchError(error);
    } on UnknownApiException catch (error, stack) {
      _onUnexpectedError?.call(error, stack);
      rethrow;
    } on AppException catch (error) {
      throw mapSearchError(error);
    }
  }

  /// UNSPECIFIED, and a source this app does not know (a newer server's value
  /// decodes as UNSPECIFIED), is treated as viral, as the proto says.
  ExploreFeedSource _sourceOf(pbe.ExploreFeedSource source) {
    if (source == pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_FOLLOWING) {
      return ExploreFeedSource.following;
    }
    if (source == pbe.ExploreFeedSource.EXPLORE_FEED_SOURCE_RECOMMENDED) {
      return ExploreFeedSource.recommended;
    }
    return ExploreFeedSource.viral;
  }
}
