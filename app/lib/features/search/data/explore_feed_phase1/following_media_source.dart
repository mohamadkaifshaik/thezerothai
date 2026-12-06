import '../../../../core/network/api_client.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/timeline/v1/timeline.pb.dart' as tl;
import '../search_repository.dart' show SearchPostsPage, mapSearchError;

/// The posts of the accounts the caller follows, paged, for the Explore grid.
abstract interface class FollowingMediaSource {
  /// Throws the search exceptions of `search_repository.dart` for the typed
  /// transport errors.
  Future<SearchPostsPage> page({String? pageToken, required int pageSize});
}

/// Reads the home timeline straight from `TimelineService`, not through
/// `TimelineRepository`: its cache belongs to the Home feed.
class ConnectFollowingMediaSource implements FollowingMediaSource {
  ConnectFollowingMediaSource({required ApiClient apiClient})
    : _apiClient = apiClient;

  final ApiClient _apiClient;

  @override
  Future<SearchPostsPage> page({
    String? pageToken,
    required int pageSize,
  }) async {
    try {
      final response = await guardApiCall(
        () => _apiClient.timeline.getHomeTimeline(
          tl.GetHomeTimelineRequest(pageSize: pageSize, pageToken: pageToken),
        ),
      );
      return SearchPostsPage(
        posts: response.posts,
        nextPageToken: response.nextPageToken.isEmpty
            ? null
            : response.nextPageToken,
      );
    } on AppException catch (error) {
      throw mapSearchError(error);
    }
  }
}
