import 'dart:async';

import '../../../graph/data/graph_repository.dart' show RelationshipChange;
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
    Stream<RelationshipChange>? relationshipChanges,
    Stream<String>? removedPosts,
  }) : _repository = repository,
       super(
         const ExploreFeedState(),
         maxCalls: kExploreFeedMaxCallsPerRound,
         wantedPerMore: kExploreFeedWantedPerMore,
       ) {
    _relationshipSub = relationshipChanges?.listen((change) {
      if (isClosed) return;
      final hide = change.relationship.blocking || change.relationship.muting;
      final changed = hide
          ? _hiddenAuthors.add(change.userId)
          : _hiddenAuthors.remove(change.userId);
      if (changed) reemit();
    });
    _removedSub = removedPosts?.listen((postId) {
      if (isClosed) return;
      if (_hidden.add(postId)) reemit();
    });
  }

  final ExploreFeedRepository _repository;
  final int pageSize;
  StreamSubscription<RelationshipChange>? _relationshipSub;
  StreamSubscription<String>? _removedSub;

  /// The feed each post came from. Within one run of pages the first feed
  /// that supplied a post keeps it; page one (a start, a refresh, a restart)
  /// labels its posts afresh, so a post that moved to another feed shows the
  /// feed it comes from now. Entries of the other posts are kept, so the
  /// tiles still on screen during a refresh keep theirs.
  final Map<String, ExploreFeedSource> _sources = {};

  /// "Not interested" posts: hidden for this cubit's lifetime.
  final Set<String> _hidden = {};

  /// Authors blocked or muted during this cubit's lifetime.
  final Set<String> _hiddenAuthors = {};

  @override
  Future<SearchPostsPage> fetchPage(String? token) async {
    final page = await _repository.load(pageToken: token, pageSize: pageSize);
    for (final item in page.items) {
      final id = item.post.post.postId;
      if (token == null) {
        _sources[id] = item.source;
      } else {
        _sources.putIfAbsent(id, () => item.source);
      }
    }
    return SearchPostsPage(
      posts: [for (final item in page.items) item.post],
      nextPageToken: page.nextPageToken,
    );
  }

  /// Hides [postId] from the grid at once, and tells the server so later
  /// feeds leave it out too. The local hide stands whether or not that call
  /// succeeds: a failure is swallowed, never shown. A post already hidden
  /// sends nothing.
  void hide(String postId) {
    if (_hidden.add(postId)) {
      reemit();
      unawaited(_markNotInterested(postId));
    }
  }

  Future<void> _markNotInterested(String postId) async {
    try {
      await _repository.markNotInterested(postId);
    } on Object {
      // Best effort; the post stays hidden for this cubit's lifetime.
    }
  }

  List<ExploreFeedEntry> _entries(List<List<PostView>> pages) {
    final seen = <String>{};
    final entries = <ExploreFeedEntry>[];
    for (final page in pages) {
      for (final view in page) {
        final embeddedAuthor = view.post.hasEmbedded()
            ? view.post.embedded.author.userId
            : '';
        if (_hiddenAuthors.contains(view.post.author.userId) ||
            (embeddedAuthor.isNotEmpty &&
                _hiddenAuthors.contains(embeddedAuthor))) {
          continue;
        }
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
  Future<void> close() async {
    await _relationshipSub?.cancel();
    await _removedSub?.cancel();
    return super.close();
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
