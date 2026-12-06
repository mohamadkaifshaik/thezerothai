import 'dart:math' as math;

import '../../domain/explore_feed.dart';
import '../../domain/explore_media.dart' show kExploreTopTrends;
import '../../domain/search_feature_flags.dart';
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
/// state: a first-page load resets both, and [clearSession] (sign-out, a
/// switch of account) resets everything, the sources the server switched off
/// included. A viral pool build that fails (other than as unavailable, which
/// switches the viral feed off for the session) leaves the pool empty until
/// the next first-page load, a deliberate trade of completeness for a
/// bounded number of calls.
///
/// The viral feed is asked only while `search` and `trending_posts` are on
/// for the caller ([featureFlag], read at every load: `SearchPosts` itself
/// checks only `search`). The recommended feed's `trending_media` gate is the
/// server's (`ExploreMedia` answers unavailable). The caller's own posts
/// ([ownUserId], read at every load; null leaves nothing out) are never
/// served: the home timeline includes them.
class ComposedExploreFeedRepository implements ExploreFeedRepository {
  ComposedExploreFeedRepository({
    required SearchRepository search,
    required FollowingMediaSource following,
    required bool Function(String featureKey) featureFlag,
    required String? Function() ownUserId,
  }) : _search = search,
       _following = following,
       _featureFlag = featureFlag,
       _ownUserId = ownUserId;

  final SearchRepository _search;
  final FollowingMediaSource _following;
  final bool Function(String featureKey) _featureFlag;
  final String? Function() _ownUserId;

  final Set<String> _delivered = {};

  /// Sources the server has turned off; not asked again this session.
  final Set<ExploreFeedSource> _disabled = {};

  /// Null until built (on the first page).
  List<PostView>? _viralPool;

  /// Bumped by [clearSession]: a load that started before it leaves this
  /// session's state alone when it answers.
  int _session = 0;

  @override
  void clearSession() {
    _session++;
    _delivered.clear();
    _disabled.clear();
    _viralPool = null;
  }

  @override
  Future<ExploreFeedPage> load({String? pageToken, int pageSize = 24}) async {
    final cursor = pageToken == null
        ? const ExploreFeedCursor()
        : ExploreFeedCursor.decode(pageToken);
    final session = _session;
    if (pageToken == null) {
      _delivered.clear();
      _viralPool = null;
    }
    final me = _ownUserId();
    List<PostView> notMine(List<PostView> posts) => me == null
        ? posts
        : [
            for (final view in posts)
              if (view.post.author.userId != me) view,
          ];
    final viralOn =
        _featureFlag(kFeatureSearch) && _featureFlag(kFeatureTrendingPosts);
    // Each paged source is asked for a third of the page, rounded up; the
    // viral pool gives a third, rounded down (at least one, so it advances).
    final perSource = (pageSize + 2) ~/ 3;
    final viralTake = math.max(1, pageSize ~/ 3);
    final buildPool =
        viralOn &&
        !_disabled.contains(ExploreFeedSource.viral) &&
        (pageToken == null || (cursor.viralOffset > 0 && _viralPool == null));

    // The sources are independent: ask them together.
    final followingFetch = _fetch(
      ExploreFeedSource.following,
      cursor.following,
      session,
      (token) => _following.page(pageToken: token, pageSize: perSource),
    );
    final recommendedFetch = _fetch(
      ExploreFeedSource.recommended,
      cursor.recommended,
      session,
      (token) => _search.exploreMedia(pageToken: token, pageSize: perSource),
    );
    final viralFetch = buildPool ? _buildViralPool(session) : null;
    final followingResult = await followingFetch;
    final recommendedResult = await recommendedFetch;
    final viralError = await viralFetch;

    // With the flag off the pool is not served (its offset is kept).
    final pool = viralOn && session == _session
        ? _viralPool ?? const <PostView>[]
        : const <PostView>[];
    final start = math.min(cursor.viralOffset, pool.length);
    final viralSlice = pool.sublist(
      start,
      math.min(start + viralTake, pool.length),
    );
    final viral = notMine(viralSlice);

    _throwIfAllFailed([
      followingResult,
      recommendedResult,
      if (viralError != null) _Fetch(error: viralError),
    ], nothingElseToServe: viral.isEmpty);

    final items = interleave(
      recommended: notMine(recommendedResult.posts),
      viral: viral,
      following: notMine(followingResult.posts),
      delivered: _delivered,
    );
    if (session == _session) {
      _delivered.addAll([for (final item in items) item.post.post.postId]);
    }

    final next = ExploreFeedCursor(
      following: followingResult.cursor,
      recommended: recommendedResult.cursor,
      viralOffset: viralOn ? start + viralSlice.length : cursor.viralOffset,
    );
    final end =
        next.following.done &&
        next.recommended.done &&
        (!viralOn || next.viralOffset >= pool.length);
    return ExploreFeedPage(
      items: items,
      nextPageToken: end ? null : next.encode(),
    );
  }

  /// One page of a paged source. A failure keeps its [cursor] so the next
  /// page asks again, except an unavailable source, which is switched off,
  /// and an expired upstream token, which starts that source over on the
  /// next page (the posts already served are not served again).
  Future<_Fetch> _fetch(
    ExploreFeedSource source,
    SourceCursor cursor,
    int session,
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
      if (session == _session) _disabled.add(source);
      return _Fetch(cursor: off, error: error);
    }
    if (error is SearchInvalidQueryException &&
        error.field == 'page_token' &&
        cursor.token != null) {
      // An empty page for this round, not a failure: the feed goes on.
      return const _Fetch();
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
  /// failing among others that answered is not an error. A [clearSession]
  /// meanwhile leaves the new session's pool alone.
  Future<Exception?> _buildViralPool(int session) async {
    final trends = await _try(
      () => _search.getTrends(limit: kExploreTopTrends),
    );
    if (trends.error != null) {
      return _viralFailed(trends.error!, session);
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
    if (session == _session) {
      _viralPool = rankViral(
        mediaPostsOf([for (final page in answered) ...page.posts]),
      );
    }
    if (answered.isNotEmpty) return null;
    final error = [for (final p in pages) ?p.error].firstOrNull;
    return error == null ? null : _viralFailed(error, session);
  }

  /// The pool is empty after a failed build; an unavailable gate also stays
  /// off for the session, so a refresh does not pay for the calls again.
  Exception _viralFailed(Exception error, int session) {
    if (session != _session) return error;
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
