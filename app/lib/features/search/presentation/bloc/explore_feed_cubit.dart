import '../../data/search_repository.dart';
import '../../domain/explore_feed.dart';
import '../../domain/explore_media.dart';
import 'explore_feed_state.dart';
import 'trending_paged_cubit.dart';

/// Posts asked per Explore feed call.
const kExploreFeedPageSize = 24;

/// Calls one round may make: a short or empty page with a token is followed,
/// but never without end.
const kExploreFeedMaxCallsPerRound = 2;

/// New entries a [ExploreFeedCubit.loadMore] stops at.
const kExploreFeedWantedPerMore = 12;

/// The Explore grid: the composed feed ([ExploreFeedRepository]) as photo
/// entries, each with the feed it came from. Paging, stall and token rules are
/// [PagedTrendingCubit]'s.
class ExploreFeedCubit extends PagedTrendingCubit<ExploreFeedState> {
  ExploreFeedCubit({
    required ExploreFeedRepository repository,
    this.pageSize = kExploreFeedPageSize,
  }) : _repository = repository,
       super(
         const ExploreFeedState(),
         maxCalls: kExploreFeedMaxCallsPerRound,
         wantedPerMore: kExploreFeedWantedPerMore,
       );

  final ExploreFeedRepository _repository;
  final int pageSize;

  /// The feed each post came from (the first one that supplied it). Kept
  /// across refreshes, so the posts still shown keep theirs.
  final Map<String, ExploreFeedSource> _sources = {};

  /// "Not interested" posts: hidden for this cubit's lifetime.
  final Set<String> _hidden = {};

  @override
  Future<SearchPostsPage> fetchPage(String? token) async {
    final page = await _repository.load(pageToken: token, pageSize: pageSize);
    for (final item in page.items) {
      _sources.putIfAbsent(item.post.post.postId, () => item.source);
    }
    return SearchPostsPage(
      posts: [for (final item in page.items) item.post],
      nextPageToken: page.nextPageToken,
    );
  }

  /// Hides [postId] from the grid. Local: nothing is asked or stored.
  void hide(String postId) {
    if (_hidden.add(postId)) reemit();
  }

  List<ExploreFeedEntry> _entries(List<List<PostView>> pages) {
    final seen = <String>{};
    final entries = <ExploreFeedEntry>[];
    for (final page in pages) {
      for (final view in page) {
        final tile = exploreMediaTileOf(view);
        final source = tile == null ? null : _sources[tile.postId];
        if (tile == null ||
            source == null ||
            _hidden.contains(tile.postId) ||
            !seen.add(tile.postId)) {
          continue;
        }
        entries.add(ExploreFeedEntry(post: view, tile: tile, source: source));
      }
    }
    return entries;
  }

  @override
  int visibleCount(List<List<PostView>> pages) => _entries(pages).length;

  @override
  ExploreFeedState buildState(PagedSnapshot s, List<List<PostView>> pages) =>
      ExploreFeedState(
        status: s.status,
        entries: _entries(pages),
        loadingMore: s.loadingMore,
        hasMore: s.hasMore,
        pagingFailed: s.pagingFailed,
        refreshing: s.refreshing,
        stalled: s.stalled,
        error: s.error,
        notice: s.notice,
        resetSerial: s.resetSerial,
      );
}
