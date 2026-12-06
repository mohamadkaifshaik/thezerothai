import 'dart:math' as math;

import '../../domain/explore_feed.dart';
import '../../domain/explore_media.dart' show kExploreTopTrends;
import '../search_repository.dart';
import 'explore_feed_cursor.dart';
import 'explore_feed_merge.dart';
import 'following_media_source.dart';

/// What one source gave a page: its posts, where it stands now, and the error
/// when it failed. A source that was not asked ([asked] false) gave nothing.
class _Fetch {
  const _Fetch({
    this.posts = const [],
    this.cursor = const SourceCursor(),
    this.error,
    this.asked = true,
  });

  final List<PostView> posts;
  final SourceCursor cursor;
  final Exception? error;
  final bool asked;
}

Future<({T? value, Exception? error})> _try<T>(
  Future<T> Function() call,
) async {
  try {
    return (value: await call(), error: null);
  } on Exception catch (error) {
    return (value: null, error: error);
  }
}

/// Phase 1 of the Explore grid: the following feed, the recommended (global
/// media) feed and a viral pool built from the top trends' posts, woven into
/// one paged feed with no backend support of its own. The page token is an
/// [ExploreFeedCursor].
///
/// It holds the posts it has served and the viral pool, so it is one feed's
/// state: a first-page load resets both. A viral pool build that fails (other
/// than as unavailable, which switches the viral feed off for the session)
/// leaves the pool empty until the next first-page load, a deliberate trade
/// of completeness for a bounded number of calls.
class ComposedExploreFeedRepository implements ExploreFeedRepository {
  ComposedExploreFeedRepository({
    required SearchRepository search,
    required FollowingMediaSource following,
  }) : _search = search,
       _following = following;

  final SearchRepository _search;
  final FollowingMediaSource _following;

  final Set<String> _delivered = {};

  /// Sources the server has turned off; never asked again.
  final Set<ExploreFeedSource> _disabled = {};

  /// Null until built (on the first page).
  List<PostView>? _viralPool;

  @override
  Future<ExploreFeedPage> load({String? pageToken, int pageSize = 24}) async {
    final cursor = pageToken == null
        ? const ExploreFeedCursor()
        : ExploreFeedCursor.decode(pageToken);
    if (pageToken == null) {
      _delivered.clear();
      _viralPool = null;
    }
    // Each paged source is asked for a third of the page, rounded up; the
    // viral pool gives a third, rounded down (at least one, so it advances).
    final perSource = (pageSize + 2) ~/ 3;
    final viralTake = math.max(1, pageSize ~/ 3);
    final buildPool =
        !_disabled.contains(ExploreFeedSource.viral) &&
        (pageToken == null || (cursor.viralOffset > 0 && _viralPool == null));

    // The sources are independent: ask them together.
    final followingFetch = _fetch(
      ExploreFeedSource.following,
      cursor.following,
      (token) => _following.page(pageToken: token, pageSize: perSource),
    );
    final recommendedFetch = _fetch(
      ExploreFeedSource.recommended,
      cursor.recommended,
      (token) => _search.exploreMedia(pageToken: token, pageSize: perSource),
    );
    final viralFetch = buildPool ? _buildViralPool() : null;
    final followingResult = await followingFetch;
    final recommendedResult = await recommendedFetch;
    final viralError = await viralFetch;

    final pool = _viralPool ?? const <PostView>[];
    final start = math.min(cursor.viralOffset, pool.length);
    final viral = pool.sublist(start, math.min(start + viralTake, pool.length));

    _throwIfAllFailed([
      followingResult,
      recommendedResult,
      if (viralError != null) _Fetch(error: viralError),
    ], nothingElseToServe: viral.isEmpty);

    final items = interleave(
      recommended: recommendedResult.posts,
      viral: viral,
      following: followingResult.posts,
      delivered: _delivered,
    );
    _delivered.addAll([for (final item in items) item.post.post.postId]);

    final next = ExploreFeedCursor(
      following: followingResult.cursor,
      recommended: recommendedResult.cursor,
      viralOffset: start + viral.length,
    );
    final end =
        next.following.done &&
        next.recommended.done &&
        next.viralOffset >= pool.length;
    return ExploreFeedPage(
      items: items,
      nextPageToken: end ? null : next.encode(),
    );
  }

  /// One page of a paged source. A failure keeps its [cursor] so the next
  /// page asks again, except an unavailable source, which is switched off.
  Future<_Fetch> _fetch(
    ExploreFeedSource source,
    SourceCursor cursor,
    Future<SearchPostsPage> Function(String? token) ask,
  ) async {
    const off = SourceCursor(done: true);
    if (_disabled.contains(source)) {
      return const _Fetch(cursor: off, asked: false);
    }
    if (cursor.done) return _Fetch(cursor: cursor, asked: false);
    final result = await _try(() => ask(cursor.token));
    final error = result.error;
    if (error is SearchUnavailableException) {
      _disabled.add(source);
      return _Fetch(cursor: off, error: error);
    }
    if (error != null) return _Fetch(cursor: cursor, error: error);
    final page = result.value!;
    return _Fetch(
      posts: mediaPostsOf(page.posts),
      cursor: SourceCursor(
        token: page.nextPageToken,
        done: page.nextPageToken == null,
      ),
    );
  }

  /// Fills [_viralPool] from the top posts of the top trends. Returns the
  /// error when nothing could be read; the pool is then empty. One trend
  /// failing among others that answered is not an error.
  Future<Exception?> _buildViralPool() async {
    final trends = await _try(
      () => _search.getTrends(limit: kExploreTopTrends),
    );
    if (trends.error != null) {
      return _viralFailed(trends.error!);
    }
    final tags = [
      for (final trend in trends.value!.trends.take(kExploreTopTrends))
        trend.tag,
    ];
    final pages = await Future.wait([
      for (final tag in tags)
        _try(() => _search.searchPosts(tag, tab: SearchTab.SEARCH_TAB_TOP)),
    ]);
    final answered = [for (final p in pages) ?p.value];
    _viralPool = rankViral(
      mediaPostsOf([for (final page in answered) ...page.posts]),
    );
    if (answered.isNotEmpty) return null;
    final error = [for (final p in pages) ?p.error].firstOrNull;
    return error == null ? null : _viralFailed(error);
  }

  /// The pool is empty after a failed build; an unavailable gate also stays
  /// off for the session, so a refresh does not pay for the calls again.
  Exception _viralFailed(Exception error) {
    _viralPool = const [];
    if (error is SearchUnavailableException) {
      _disabled.add(ExploreFeedSource.viral);
    }
    return error;
  }

  /// Throws when every source that was asked failed and there is nothing left
  /// to serve: [SearchUnavailableException] if they are all unavailable, else
  /// the first of the other errors.
  void _throwIfAllFailed(
    List<_Fetch> fetches, {
    required bool nothingElseToServe,
  }) {
    final asked = [
      for (final fetch in fetches)
        if (fetch.asked) fetch,
    ];
    if (!nothingElseToServe ||
        asked.isEmpty ||
        asked.any((fetch) => fetch.error == null)) {
      return;
    }
    final errors = [for (final fetch in asked) fetch.error!];
    throw errors.firstWhere(
      (error) => error is! SearchUnavailableException,
      orElse: () => errors.first,
    );
  }
}
