import 'dart:async';

import 'package:connectrpc/connect.dart' as connect;

import '../../../core/feature_flags/service_feature_gate.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/rate_limit_hold.dart';
import '../../../gen/dzeroth/communities/v1/communities.pb.dart'
    as communities_pb;
import '../../../gen/dzeroth/lists/v1/lists.pb.dart' as lists_pb;
import '../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../gen/dzeroth/timeline/v1/timeline.pb.dart' as tl;
import '../../../shared/media/media_link_expiry.dart';
import '../../communities/domain/communities_feature_flag.dart';
import '../../lists/domain/lists_feature_flag.dart';
import '../../posts/domain/posts_feature_flag.dart';
import '../domain/feed_key.dart';
import '../domain/profile_tabs_feature_flag.dart';
import 'timeline_store.dart';

/// How many of a feed's newest saved posts are checked for expired media
/// links before a refresh (about two screens).
const kExpiredLinkWindow = 20;

/// How long one timeline read may take, retries included, before it fails as
/// a [NetworkException]. Calls for a feed run one at a time, so a stalled
/// connection would otherwise hold every later refresh of that feed.
const kTimelineRequestTimeout = Duration(seconds: 15);

/// Talks to `TimelineService` and keeps feeds in drift (project rule: the client
/// is the cheapest cache).
///
/// - [cached] renders from disk with no network call (offline cold start).
/// - [refresh] sends the stored `since_token` (never refetches what it has),
///   dedupes by `post_id`, and persists a gap marker for `gap_page_token`.
/// - A token the server rejects (INVALID_ARGUMENT + VALIDATION with
///   `field` = `since_token` / `page_token`) is dropped and exactly one cold
///   open is sent that REPLACES the cached feed (amendment
///   2026-10-18: a since_token is also rejected when the removal log cannot
///   list `removed_ids`, so merging could keep a removed card). Cached items
///   stay visible until that cold open succeeds.
/// - A `since_token` refresh also drops the post ids in `removed_ids`
///   (moderation removals) from the cached feed; the field is
///   empty while `FEATURE_REMOVED_IDS` is off, so that is a no-op.
/// - Every call goes through [PostsFeatureGate.run]: with the posts flag off
///   no timeline RPC is ever sent.
/// - Each tab of a user's timeline is its own feed ([FeedKey.tab]): its own
///   rows, tokens and refresh clock, so a token is never sent to another tab
///Posts and Replies are requested with `include_replies`
///   only; Reposts and Media set `tab` and need `profile_tabs` (after one
///   FEATURE_DISABLED answer for it no further call is sent).
///
/// Calls for one feed are serialized, and an identical call already in
/// flight is shared, so a double pull-to-refresh costs one request.
class TimelineRepository {
  TimelineRepository({
    required ApiClient apiClient,
    required TimelineStore store,
    required PostsFeatureGate gate,
    int pageSize = 0,
    Duration Function()? monotonic,
    RateLimitHold? rateLimitHold,
    ServiceFeatureGate? listsGate,
    void Function(lists_pb.ListInfo list)? onListSeen,
    ServiceFeatureGate? communitiesGate,
    void Function(communities_pb.Community community)? onCommunitySeen,
    Duration requestTimeout = kTimelineRequestTimeout,
  }) : _apiClient = apiClient,
       _requestTimeout = requestTimeout,
       _store = store,
       _gate = gate,
       _listsGate = listsGate,
       _onListSeen = onListSeen,
       _communitiesGate = communitiesGate,
       _onCommunitySeen = onCommunitySeen,
       _pageSize = pageSize,
       _elapsed = monotonic ?? _stopwatchClock() {
    _hold = rateLimitHold ?? RateLimitHold(monotonic: _elapsed);
  }

  final ApiClient _apiClient;
  final TimelineStore _store;
  final PostsFeatureGate _gate;

  /// How long one read waits for an answer ([kTimelineRequestTimeout]).
  final Duration _requestTimeout;

  /// The `lists` gate: a list feed is fetched through it, never the
  /// posts gate. Null = lists are not wired, a list feed is "not available".
  final ServiceFeatureGate? _listsGate;

  /// Every list header a `GetListTimeline` answer carries.
  final void Function(lists_pb.ListInfo list)? _onListSeen;

  /// The `communities` gate: a community feed is fetched through it,
  /// never the posts gate. Null = communities are not wired, a community feed
  /// is "not available".
  final ServiceFeatureGate? _communitiesGate;

  /// Every community header a `GetCommunityTimeline` answer carries.
  final void Function(communities_pb.Community community)? _onCommunitySeen;

  /// The last `pinned` list of each community feed, with the store session
  /// it was read in (a list read before a sign-out is never handed on).
  final Map<String, (int, List<pb.PostView>)> _pins = {};

  // App-lifetime, like the repository itself: never closed.
  // ignore: close_sinks
  final StreamController<String> _pinsChanged =
      StreamController<String>.broadcast();

  /// The pinned posts of [communityId] from the newest first load or refresh
  /// of its feed (`GetCommunityTimelineResponse.pinned`), newest pin first;
  /// empty when none or not read yet in this session. Nullable so a test
  /// double that does not stub it reads as "no pins".
  List<pb.PostView>? communityPins(String communityId) {
    final entry = _pins[communityId];
    if (entry == null || entry.$1 != _store.session) return const [];
    return entry.$2;
  }

  /// The id of a community whose [communityPins] just changed (nullable for
  /// the same reason).
  Stream<String>? get communityPinsChanged => _pinsChanged.stream;

  /// 0 lets the server pick its default (20).
  final int _pageSize;

  /// Monotonic time (never wall-clock: a clock change must not suppress or
  /// double a refresh).
  final Duration Function() _elapsed;
  final Map<String, Duration> _refreshedAt = {};
  final Map<String, Duration> _attemptedAt = {};

  /// The RATE_LIMITED hold shared with the other read repositories.
  late final RateLimitHold _hold;

  final Map<String, Future<void>> _lockTails = {};

  /// Authors the server reported as protected for this viewer (`author_protected`), with the session they were learned in. Memory only: the
  /// cached rows of such an author are deleted, so a screen opened inside the
  /// refresh throttle still knows to show the protected view, not an empty feed.
  final Map<String, int> _protectedAuthors = {};
  final Map<String, Future<TimelineSnapshot>> _inflight = {};

  /// Sign-out: forget in-flight and queued work and invalidate every write
  /// it would still make, so nothing of the signed-out user lands in the
  /// database after it is wiped. Call before wiping the database.
  void clearSession() {
    _store.endSession();
    _inflight.clear();
    _lockTails.clear();
    _refreshedAt.clear();
    _attemptedAt.clear();
    _protectedAuthors.clear();
    _hold.clear();
  }

  /// Drops everything kept of [feed]: its rows, its tokens and its refresh
  /// throttle, so the next refresh starts from page one. For a feed whose
  /// source changed under it (a List's members): a stored `since_token` would
  /// only ever bring posts newer than what was seen before the change.
  ///
  /// It waits for work already running on the feed, so a refresh that started
  /// before the change cannot write its old rows and marker back afterwards.
  Future<void> forgetFeed(FeedKey feed) async {
    // New callers must not share a call that is about to be stale.
    _inflight.removeWhere((key, _) => key.startsWith('${feed.value}|'));
    await _single(feed, 'forget', () async {
      // Inside the queue: the running call stamps these when it ends.
      _refreshedAt.remove(feed.value);
      _attemptedAt.remove(feed.value);
      await _store.removeFeed(feed);
      return _store.read(feed);
    });
    _refreshedAt.remove(feed.value);
    _attemptedAt.remove(feed.value);
  }

  /// `public_ids` flipped: the ids in memory are of the other kind. Forgets the
  /// per-feed work, throttles and protected-author ids so the next load
  /// refetches, without ending the session (the account is still signed in;
  /// the caller invalidates writes of requests started before the flip).
  void forgetIdKinds() {
    _inflight.clear();
    _lockTails.clear();
    _refreshedAt.clear();
    _attemptedAt.clear();
    _protectedAuthors.clear();
  }

  /// Time since the last successful [refresh] of [feed] in this session, or
  /// null when it was never refreshed. Screens use it to throttle automatic
  /// refreshes (at most one per 60 s) across screen re-creations.
  Duration? sinceRefresh(FeedKey feed) {
    final at = _refreshedAt[feed.value];
    return at == null ? null : _elapsed() - at;
  }

  /// Time since the last [refresh] of [feed] was *attempted*, whether it
  /// succeeded or failed; null when none was. The foreground tick throttles
  /// on this, so an outage retries at most once per interval instead of
  /// every tick.
  Duration? sinceRefreshAttempt(FeedKey feed) {
    final at = _attemptedAt[feed.value];
    return at == null ? null : _elapsed() - at;
  }

  /// The RATE_LIMITED answer timeline calls are still held back for
  /// (no timeline RPC before `retry_after`), with `retryAfter`
  /// reduced to the time left; null when nothing is held back. The short
  /// in-flight hold is excluded: the API client already retries it once.
  RateLimitedException? rateLimitedFor() => _hold.check();

  /// What is on disk for [feed]. Never touches the network.
  ///
  /// The first read of a session also drops feeds unused for
  /// [kTimelineFeedEvictionAge], and the first read of each feed cuts it back
  /// to [kTimelineRetention] rows: older pages are added without a cut while
  /// the user scrolls, and an automatic refresh deep in a feed does not cut
  /// either, so this is where a long session's rows leave the disk.
  Future<TimelineSnapshot> cached(FeedKey feed) async {
    if (_isProtected(feed)) {
      return const TimelineSnapshot(authorProtected: true);
    }
    final session = _store.session;
    if (_evictedIn != session) {
      _evictedIn = session;
      await _store.evictUnusedFeeds(
        before: DateTime.now().subtract(kTimelineFeedEvictionAge),
        keep: {const FeedKey.home().value},
        session: session,
      );
    }
    if (_trimmed.add('$session|${feed.value}')) {
      await _store.trim(feed, session: session);
    }
    return _store.read(feed);
  }

  /// The newest post this device has shown of each community, by community id.
  Future<Map<String, String>> newestCommunityPosts() =>
      _store.newestCommunityPosts();

  /// The session whose stale feeds were evicted, and the feeds trimmed in a
  /// session (see [cached]).
  int? _evictedIn;
  final Set<String> _trimmed = {};

  /// The caller muted or blocked [userId]: their posts, and reposts and
  /// quotes of them, leave the stored Home feed at once, so a restart cannot
  /// show them again before the next refresh. The open Home hides them in
  /// memory already (`TimelineCubit.hideAuthor`).
  Future<void> forgetAuthor(String userId) => _store.removeAuthorPosts(
    const FeedKey.home(),
    userId,
    session: _store.session,
  );

  bool _isProtected(FeedKey feed) {
    final userId = feed.userId;
    return userId != null && _protectedAuthors[userId] == _store.session;
  }

  /// The server answered `author_protected` for [userId]: forget the cached
  /// rows of every tab (a warm start must never show what the server now
  /// hides) and remember the answer for this session.
  Future<void> _markProtected(String userId, int session) async {
    if (_store.session != session) return;
    _protectedAuthors[userId] = session;
    for (final tab in UserFeedTab.values) {
      await _store.removeFeed(FeedKey.user(userId, tab: tab));
    }
  }

  /// Pull-to-refresh / app resume / first open. Returns the merged feed.
  ///
  /// [trim] false keeps every stored row (no retention cut): an automatic
  /// refresh while the user reads deep in the feed.
  Future<TimelineSnapshot> refresh(FeedKey feed, {bool trim = true}) {
    final session = _store.session;
    return _single(feed, 'refresh', () async {
      try {
        final snapshot = await _refresh(feed, session, trim: trim);
        if (_store.session == session) _refreshedAt[feed.value] = _elapsed();
        return snapshot;
      } finally {
        if (_store.session == session) _attemptedAt[feed.value] = _elapsed();
      }
    });
  }

  Future<TimelineSnapshot> _refresh(
    FeedKey feed,
    int session, {
    required bool trim,
  }) async {
    final state = await _store.read(feed);
    if (state.sinceToken.isEmpty) return _coldOpen(feed, session);

    // A since-refresh never re-sends saved rows, and their signed media links
    // last 30 minutes. When the newest rows hold an expired link, rebuild
    // the feed from a fresh first page; the old rows stay up if that fails.
    // An automatic refresh deep in the feed ([trim] false) must not take the
    // rows being read away: it refreshes as usual, then rewrites the saved
    // rows that a fresh first page carries again (see [_relinkTop]).
    final relink = _topLinksExpired(state);
    if (relink && trim) {
      return _coldOpen(feed, session, replace: true);
    } // A List saved empty has nothing a marker could protect, and its members
    // may have changed before the app learned of it (a marker saved while it
    // was empty would hide a new member's older posts for good).
    if (feed.listId != null && state.entries.isEmpty) {
      return _coldOpen(feed, session, replace: true);
    }
    final page = await _fetchUnlessRejected(
      feed,
      'since_token',
      sinceToken: state.sinceToken,
      session: session,
    );
    if (page == null) {
      await _store.clearSince(feed, session: session);
      // Replace, never merge.
      return _coldOpen(feed, session, replace: true);
    }
    await _store.applyRefresh(
      feed,
      posts: page.posts,
      removedIds: page.removedIds,
      sinceToken: page.sinceToken,
      gapPageToken: page.gapPageToken,
      session: session,
      trim: trim,
    );
    if (relink) await _relinkTop(feed, session);
    return _store.read(feed);
  }

  /// Reads page one again and rewrites the saved rows of [feed] it carries,
  /// so their signed media links work again, without adding or deleting a
  /// row. Best effort: the since-refresh before it already landed, so a
  /// failure here leaves the old links for the next refresh to retry.
  Future<void> _relinkTop(FeedKey feed, int session) async {
    try {
      final page = await _fetch(feed, session: session);
      await _store.relinkRows(feed, posts: page.posts, session: session);
    } on AppException {
      // Keep the refresh's result; the links are retried next time.
    }
  }

  /// Whether one of the first [kExpiredLinkWindow] saved posts carries a
  /// signed media link that has run out (photos, avatars, article covers).
  static bool _topLinksExpired(TimelineSnapshot snapshot) => snapshot.entries
      .where((e) => !e.isGap)
      .take(kExpiredLinkWindow)
      .any((e) => hasExpiredMediaLink(e.postView!));

  /// Infinite scroll: the page below the oldest cached item. No call when
  /// there is nothing older.
  Future<TimelineSnapshot> loadOlder(FeedKey feed) {
    final session = _store.session;
    return _single(feed, 'older', () async {
      final token = await _store.olderPageToken(feed);
      if (token.isEmpty) return _store.read(feed);
      final page = await _fetchUnlessRejected(
        feed,
        'page_token',
        pageToken: token,
        session: session,
      );
      if (page == null) return _coldOpen(feed, session, replace: true);
      await _store.applyOlderPage(
        feed,
        posts: page.posts,
        nextPageToken: page.nextPageToken,
        session: session,
      );
      return _store.read(feed);
    });
  }

  /// Fills the gap marker row [gapItemKey] (`TimelineEntry.itemKey`).
  Future<TimelineSnapshot> fillGap(FeedKey feed, String gapItemKey) {
    final session = _store.session;
    return _single(feed, 'gap:$gapItemKey', () async {
      final state = await _store.read(feed);
      final gap = state.entries
          .where((e) => e.isGap && e.itemKey == gapItemKey)
          .firstOrNull;
      if (gap == null) return state;
      final page = await _fetchUnlessRejected(
        feed,
        'page_token',
        pageToken: gap.gapToken!,
        session: session,
      );
      if (page == null) return _coldOpen(feed, session, replace: true);
      await _store.applyGapPage(
        feed,
        gapItemKey,
        posts: page.posts,
        nextPageToken: page.nextPageToken,
        session: session,
      );
      return _store.read(feed);
    });
  }

  Future<TimelineSnapshot> _coldOpen(
    FeedKey feed,
    int session, {
    bool replace = false,
  }) async {
    final page = await _fetch(feed, session: session);
    await _store.applyColdOpen(
      feed,
      posts: page.posts,
      sinceToken: page.sinceToken,
      nextPageToken: page.nextPageToken,
      replace: replace,
      session: session,
    );
    return _store.read(feed);
  }

  /// [_fetch], or null when the server rejected the token named [field]
  ///The caller drops that token and cold-opens.
  Future<_Page?> _fetchUnlessRejected(
    FeedKey feed,
    String field, {
    String sinceToken = '',
    String pageToken = '',
    required int session,
  }) async {
    try {
      return await _fetch(
        feed,
        sinceToken: sinceToken,
        pageToken: pageToken,
        session: session,
      );
    } on ValidationException catch (error) {
      if (error.field == field) return null;
      rethrow;
    }
  }

  /// Runs one timeline read with a deadline: after [_requestTimeout] its
  /// signal is cancelled (the HTTP client drops the request) and it fails as
  /// a [NetworkException], so the feed's queue moves on.
  Future<T> _withDeadline<T>(
    Future<T> Function(connect.AbortSignal signal) call,
  ) {
    final signal = connect.CancelableSignal();
    return call(signal).timeout(
      _requestTimeout,
      onTimeout: () {
        signal.cancel();
        throw const NetworkException('The feed did not answer in time.');
      },
    );
  }

  /// One RPC. Exactly one of the tokens may be set (both is a server error).
  Future<_Page> _fetch(
    FeedKey feed, {
    String sinceToken = '',
    String pageToken = '',
    required int session,
  }) async {
    // A held RATE_LIMITED answer applies to every read: send nothing.
    final held = _hold.check();
    if (held != null) throw held;
    try {
      if (feed.isHome) {
        final r = await _gate.run(
          () => _withDeadline(
            (signal) => _apiClient.timeline.getHomeTimeline(
              tl.GetHomeTimelineRequest(
                pageSize: _pageSize,
                sinceToken: sinceToken,
                pageToken: pageToken,
              ),
              signal: signal,
            ),
          ),
        );
        return _Page(
          r.posts.toList(),
          r.nextPageToken,
          r.sinceToken,
          r.gapPageToken,
          r.removedIds.toList(),
        );
      }
      if (feed.isList) {
        return await _fetchList(feed.listId!, sinceToken, pageToken, session);
      }
      if (feed.isCommunity) {
        // Never the user-timeline path below (a community key has no user or
        // tab).
        return await _fetchCommunity(
          feed.communityId!,
          sinceToken,
          pageToken,
          session,
        );
      }
      final tab = feed.tab!;
      final r = await _gate.run(
        () => _withDeadline(
          (signal) => _apiClient.timeline.getUserTimeline(
            tl.GetUserTimelineRequest(
              userId: feed.userId,
              includeReplies: feed.includeReplies,
              tab: _wireTab(tab),
              pageSize: _pageSize,
              sinceToken: sinceToken,
              pageToken: pageToken,
            ),
            signal: signal,
          ),
        ),
        // A tab the server serves only with profile_tabs on: once it said
        // FEATURE_DISABLED, no further call is sent (0 RPCs) until a fresh
        // GetMe resets the gate.
        requires: [if (tab.requiresProfileTabs) kFeatureProfileTabs],
      );
      if (r.authorProtected) {
        await _markProtected(feed.userId!, session);
        throw const _AuthorProtected();
      }
      _protectedAuthors.remove(feed.userId);
      return _Page(
        r.posts.toList(),
        r.nextPageToken,
        r.sinceToken,
        r.gapPageToken,
        r.removedIds.toList(),
      );
    } on RateLimitedException catch (error) {
      _hold.record(error);
      rethrow;
    } on NotFoundException {
      // The user vanished or blocks the caller: forget their feed so a
      // warm start never shows what the server now hides.
      if (!feed.isHome) await _store.removeFeed(feed);
      rethrow;
    }
  }

  /// `GetListTimeline` through the `lists` gate. UNIMPLEMENTED (the
  /// server does not have it yet) is read inside the gate callback and turned
  /// into "not available yet" after the gate returns, so it neither trips the
  /// gate shared with `ListService` / `SetHomeTabs` nor reaches the crash
  /// reporter. Every answer's `list` header goes to `onListSeen` (tab label,
  /// list detail header).
  Future<_Page> _fetchList(
    String listId,
    String sinceToken,
    String pageToken,
    int session,
  ) async {
    final gate = _listsGate;
    if (gate == null) throw _listsNotYet();
    final r = await gate.run<tl.GetListTimelineResponse?>(() async {
      try {
        return await _withDeadline(
          (signal) => _apiClient.timeline.getListTimeline(
            tl.GetListTimelineRequest(
              listId: listId,
              pageSize: _pageSize,
              sinceToken: sinceToken,
              pageToken: pageToken,
            ),
            signal: signal,
          ),
        );
      } on connect.ConnectException catch (error) {
        if (error.code == connect.Code.unimplemented) return null;
        rethrow;
      }
    });
    if (r == null) throw _listsNotYet();
    // Privacy: a header that lands after sign-out or a switch of account is
    // not handed to the next one.
    if (r.hasList() && _store.session == session) _onListSeen?.call(r.list);
    return _Page(
      r.posts.toList(),
      r.nextPageToken,
      r.sinceToken,
      r.gapPageToken,
      r.removedIds.toList(),
    );
  }

  /// `GetCommunityTimeline` through the `communities` gate, the
  /// twin of [_fetchList]: UNIMPLEMENTED is "not available yet", not reported
  /// and not tripping the gate. Every answer's `community` header goes to
  /// `onCommunitySeen`.
  Future<_Page> _fetchCommunity(
    String communityId,
    String sinceToken,
    String pageToken,
    int session,
  ) async {
    final gate = _communitiesGate;
    if (gate == null) throw _communitiesNotYet();
    final r = await gate.run<tl.GetCommunityTimelineResponse?>(() async {
      try {
        return await _withDeadline(
          (signal) => _apiClient.timeline.getCommunityTimeline(
            tl.GetCommunityTimelineRequest(
              communityId: communityId,
              pageSize: _pageSize,
              sinceToken: sinceToken,
              pageToken: pageToken,
            ),
            signal: signal,
          ),
        );
      } on connect.ConnectException catch (error) {
        if (error.code == connect.Code.unimplemented) return null;
        rethrow;
      }
    });
    if (r == null) throw _communitiesNotYet();
    if (r.hasCommunity() && _store.session == session) {
      _onCommunitySeen?.call(r.community);
    }
    // `pinned` rides on a first load and a refresh only; an older page keeps
    // what the section shows.
    if (pageToken.isEmpty && _store.session == session) {
      _pins[communityId] = (session, r.pinned.toList());
      _pinsChanged.add(communityId);
    }
    return _Page(
      r.posts.toList(),
      r.nextPageToken,
      r.sinceToken,
      r.gapPageToken,
      r.removedIds.toList(),
    );
  }

  FeatureDisabledException _communitiesNotYet() =>
      const FeatureDisabledException(
        "Communities aren't available yet.",
        feature: kFeatureCommunities,
      );

  FeatureDisabledException _listsNotYet() => const FeatureDisabledException(
    "Lists aren't available yet.",
    feature: kFeatureLists,
  );

  /// Serializes calls per feed and shares an identical in-flight call.
  Future<TimelineSnapshot> _single(
    FeedKey feed,
    String op,
    Future<TimelineSnapshot> Function() body,
  ) {
    final key = '${feed.value}|$op';
    final running = _inflight[key];
    if (running != null) return running;
    final previous = _lockTails[feed.value] ?? Future<void>.value();
    final future = previous
        .catchError((Object _) {})
        .then((_) => body())
        .catchError(
          (Object _) => const TimelineSnapshot(authorProtected: true),
          test: (error) => error is _AuthorProtected,
        );
    _inflight[key] = future;
    final tail = future.then<void>((_) {}, onError: (Object _) {});
    _lockTails[feed.value] = tail;
    future.whenComplete(() {
      if (identical(_inflight[key], future)) _inflight.remove(key);
      if (identical(_lockTails[feed.value], tail)) {
        _lockTails.remove(feed.value);
      }
    }).ignore();
    return future;
  }
}

/// The `tab` field of a GetUserTimeline request, or null (UNSPECIFIED: the
/// field is not sent) for the two tabs the server also reaches through
/// `include_replies`. Posts and Replies therefore go out exactly as they did
/// before the field existed, so an older server (or a cache of an older
/// client) answers them identically; Reposts, Media and Articles set it.
/// Reposts and Media additionally need `profile_tabs`; Articles uses `posts`.
tl.UserTimelineTab? _wireTab(UserFeedTab tab) => switch (tab) {
  UserFeedTab.posts || UserFeedTab.replies => null,
  UserFeedTab.reposts => tl.UserTimelineTab.USER_TIMELINE_TAB_REPOSTS,
  UserFeedTab.media => tl.UserTimelineTab.USER_TIMELINE_TAB_MEDIA,
  UserFeedTab.articles => tl.UserTimelineTab.USER_TIMELINE_TAB_ARTICLES,
};

Duration Function() _stopwatchClock() {
  final stopwatch = Stopwatch()..start();
  return () => stopwatch.elapsed;
}

/// Thrown inside the repository when a page says `author_protected`; [_single]
/// turns it into a snapshot with [TimelineSnapshot.authorProtected].
class _AuthorProtected implements Exception {
  const _AuthorProtected();
}

class _Page {
  _Page(
    this.posts,
    this.nextPageToken,
    this.sinceToken,
    this.gapPageToken, [
    this.removedIds = const [],
  ]);
  final List<pb.PostView> posts;
  final String nextPageToken;
  final String sinceToken;
  final String gapPageToken;
  final List<String> removedIds;
}
