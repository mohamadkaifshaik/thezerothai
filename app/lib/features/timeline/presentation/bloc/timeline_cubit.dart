import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import '../../../../gen/dzeroth/posts/v1/posts.pbenum.dart' show PostKind;
import '../../../engagement/domain/engagement_entry.dart';
import '../../../engagement/presentation/bloc/engagement_cubit.dart';
import '../../../engagement/presentation/bloc/engagement_state.dart';
import '../../../graph/data/graph_repository.dart' show RelationshipChange;
import '../../../posts/data/posts_repository.dart';
import '../../data/timeline_repository.dart';
import '../../data/timeline_store.dart';
import '../../domain/feed_key.dart';
import 'timeline_state.dart';

/// Automatic refreshes happen at most this often (section 7).
const kAutoRefreshInterval = Duration(seconds: 60);

/// Each automatic refresh in a row that brings no new post doubles the wait
/// before the next one, at most this many times (60 s, 2, 4, then 8 minutes).
/// A refresh that brings a new post, or a pull, starts again at 60 s. An open
/// app on a quiet Home otherwise costs the server one read per followed
/// 30-author chunk every minute.
const kMaxQuietRefreshDoublings = 3;

/// At most this many posts missing from one counters answer are read again
/// per tick to learn whether they were deleted
/// (see [TimelineCubit.refreshCounters]).
const kMaxMissingChecks = 2;

/// Lightweight live-counter refreshes happen at most this often per feed.
const kCountersRefreshInterval = Duration(seconds: 20);

/// Drives one cached feed (Home, or one tab of a profile) over
/// [TimelineRepository] (section 7).
///
/// - [load] renders the cache at once (one `cached` read per screen open),
///   then refreshes unless this feed was refreshed less than
///   [kAutoRefreshInterval] ago (the stamp lives in the repository, so
///   re-opening Home does not cost an RPC each time).
/// - Automatic refreshes ([refreshIfStale]: resume, the 30 s foreground
///   tick) never insert posts above what the user reads: new posts are held
///   back and counted in [TimelineState.newPosts] (the pill) until
///   [showNewPosts]. A pull ([refresh]) shows them directly. Posts are
///   counted by `post_id`, so a post returned by two refreshes (settle
///   window, D13) counts once.
/// - Automatic refreshes go on however many rows are loaded. Once the list
///   holds [kTimelineRetention] rows or more they keep every stored row (no
///   retention cut under the reader); the cut waits for a pull or the next
///   screen open. They are skipped while the server asked us to wait
///   (RATE_LIMITED): the cache stays visible under a non-blocking notice,
///   with no retry storm.
/// - Errors with nothing cached are blocking ([TimelineStatus.error]);
///   otherwise they are a [TimelineState.notice].
/// - Blocked/muted authors are hidden locally ([hideAuthor], D6) and a
///   deleted post is removed optimistically ([deletePost]), both without a
///   refetch.
class TimelineCubit extends Cubit<TimelineState> {
  TimelineCubit({
    required FeedKey feed,
    required TimelineRepository timeline,
    required PostsRepository posts,
    this.viewerUserId,
    this.onPostDeleted,
    EngagementCubit? engagement,
    Stream<RelationshipChange>? relationshipChanges,
    Uuid? uuid,
  }) : _feed = feed,
       _timeline = timeline,
       _posts = posts,
       _engagement = engagement,
       _uuid = uuid ?? const Uuid(),
       super(const TimelineState()) {
    _removedSub = _posts.removedPosts.listen((postId) {
      _removed.add(postId);
      _emitVisible();
    });
    _engagementSub = engagement?.stream.listen(_onEngagement);
    _relationshipSub = relationshipChanges?.listen((change) {
      if (isClosed) return;
      if (change.relationship.blocking || change.relationship.muting) {
        hideAuthor(change.userId);
      } else {
        restoreAuthor(change.userId);
      }
      // Home is built from who you follow: after a follow or unfollow, ask
      // again (once, for a burst of follows from a suggestions list) instead
      // of keeping the pre-follow page, which for a new account is "Your
      // timeline is empty" while the person you just followed has posts.
      // The viewer asked for this change, so the new author's posts are shown
      // in place rather than held behind the "N new posts" pill.
      if (change.followDelta != 0 && _feed == const FeedKey.home()) {
        if (_closing) return;
        _followPending = true;
        _followRefresh?.cancel();
        _followRefresh = Timer(kFollowRefreshDelay, _flushFollowRefresh);
      }
    });
  }

  /// How long a follow waits before Home asks again, so a run of follows
  /// costs one refresh.
  static const kFollowRefreshDelay = Duration(milliseconds: 800);

  /// Removed and checked post ids kept past the stored feed before the sets
  /// are cut back to the feed's own ids.
  static const kMaxTrackedIds = 500;
  Timer? _followRefresh;
  bool _followPending = false;
  bool _closing = false;

  void _flushFollowRefresh() {
    if (_closing ||
        isClosed ||
        !_followPending ||
        (_followRefresh?.isActive ?? false) ||
        _inFlight != null) {
      return;
    }
    final limit = _timeline.rateLimitedFor();
    if (limit != null) {
      final delay = limit.retryAfter ?? kAutoRefreshInterval;
      _followRefresh = Timer(
        delay > Duration.zero ? delay : kFollowRefreshDelay,
        _flushFollowRefresh,
      );
      return;
    }
    unawaited(_refresh(userInitiated: true));
  }

  final FeedKey _feed;
  final TimelineRepository _timeline;
  final PostsRepository _posts;
  final EngagementCubit? _engagement;
  final Uuid _uuid;

  /// The signed-in user: their own posts are never held behind the pill. It
  /// can arrive after the cubit is created (the profile loads asynchronously),
  /// so the screen updates it when the profile appears.
  String? viewerUserId;

  /// Called after a post deleted through this cubit was confirmed by the
  /// server (the profile decrements its post count).
  final void Function(pb.PostView post)? onPostDeleted;

  late final StreamSubscription<String> _removedSub;
  StreamSubscription<EngagementState>? _engagementSub;
  StreamSubscription<RelationshipChange>? _relationshipSub;

  TimelineSnapshot _snapshot = const TimelineSnapshot();
  // Only feeds subscribed to engagement build this index. The viewer can
  // arrive after load, so check the author when an update is reconciled.
  Map<String, List<pb.PostView>>? _repostsByTarget;
  final Set<String> _known = {};
  final Set<String> _held = {};
  final Set<String> _removed = {};
  final Set<String> _hiddenAuthors = {};
  String? _excludedPostId;
  final Map<String, String> _deleteKeys = {};
  bool _refreshingCounters = false;
  // Automatic refreshes in a row that brought no new post (see
  // [kMaxQuietRefreshDoublings]).
  int _quietRefreshes = 0;
  // Post ids a counters answer left out that were already read again: each is
  // checked once per cubit.
  final Set<String> _missingChecked = {};
  DateTime? _lastCountersRefresh;
  // Originals of repost rows whose counts were asked for as the row arrived
  // (see [_countReposts]): each is asked for once per cubit.
  final Set<String> _countedReposts = {};

  /// Opens the feed: cache first, then (throttled) one refresh.
  Future<void> load() async {
    TimelineSnapshot cached;
    try {
      cached = await _timeline.cached(_feed);
    } on Object {
      cached = const TimelineSnapshot();
    }
    if (isClosed) return;
    _snapshot = cached;
    _repostsByTarget = null;
    _known.addAll(_postIds(cached));
    final visible = _visible(cached);
    emit(
      state.copyWith(
        status: visible.any((e) => !e.isGap)
            ? TimelineStatus.ready
            : TimelineStatus.loading,
        entries: visible,
        hasMore: cached.hasMore,
        authorProtected: cached.authorProtected,
      ),
    );
    unawaited(_countReposts());
    final since = _timeline.sinceRefresh(_feed);
    if (since != null && since < kAutoRefreshInterval) {
      // Refreshed moments ago (another screen instance): nothing to ask.
      if (state.status == TimelineStatus.loading) {
        emit(state.copyWith(status: TimelineStatus.ready));
      }
      return;
    }
    await _refresh(userInitiated: false);
  }

  /// Pull-to-refresh: new posts are shown directly.
  Future<void> refresh() => _refresh(userInitiated: true);

  /// The viewer's standing in the feed's source changed (a community joined
  /// or left): per-viewer fields of the saved rows, such as the reply
  /// permission, are out of date and a since-refresh never re-sends them.
  /// Drops the stored rows and tokens, then reads page one again. The rows
  /// on screen stay until the new page lands, and stay if it fails.
  ///
  /// A refresh already running would make the new one a no-op, and it reads
  /// with the tokens being dropped: wait for it to end, then start over. A
  /// refresh that starts while the feed is being forgotten is waited for too.
  Future<void> reloadFromServer() async {
    while (!isClosed) {
      final running = _inFlight;
      if (running != null) {
        await running;
        continue;
      }
      await _timeline.forgetFeed(_feed);
      if (isClosed) return;
      if (_inFlight != null) continue;
      await _refresh(userInitiated: true);
      return;
    }
  }

  /// Resume / foreground tick: throttled, and held behind the pill.
  Future<void> refreshIfStale() async {
    if (isClosed ||
        state.unavailable ||
        state.refreshing ||
        state.loadingMore) {
      return;
    }
    if (_timeline.rateLimitedFor() != null) return;
    // Throttle on the last attempt, not the last success: during an outage the
    // tick must not retry every 30 s.
    final since = _timeline.sinceRefreshAttempt(_feed);
    if (since != null && since < autoRefreshWait) return;
    final fresh = await _refresh(userInitiated: false);
    if (fresh == null) return; // failed or skipped: the throttle above holds
    _quietRefreshes = fresh ? 0 : _quietRefreshes + 1;
  }

  /// How long [refreshIfStale] waits after the last attempt: 60 s, doubled for
  /// each automatic refresh in a row that brought no new post.
  Duration get autoRefreshWait {
    final doublings = _quietRefreshes < kMaxQuietRefreshDoublings
        ? _quietRefreshes
        : kMaxQuietRefreshDoublings;
    return kAutoRefreshInterval * (1 << doublings);
  }

  /// Lightweight batch refresh of live counters for up to 30 posts, merged
  /// into the app-wide [EngagementCubit] so other users' likes, reposts,
  /// replies, shares and views update without a full feed refetch.
  ///
  /// [onScreen] is the indices into `state.entries` of the rows the feed
  /// shows now: only those posts are asked for (a few, not 30, and the rows
  /// the reader actually sees when deep in the feed). Null means the view
  /// does not track its rows, so the newest posts are asked for.
  Future<void> refreshCounters({List<int>? onScreen}) async {
    final engagement = _engagement;
    if (isClosed ||
        engagement == null ||
        state.unavailable ||
        _refreshingCounters ||
        state.entries.isEmpty) {
      return;
    }
    final now = DateTime.now();
    final last = _lastCountersRefresh;
    if (last != null && now.difference(last) < kCountersRefreshInterval) {
      return;
    }
    final ids = <String>[];
    final seen = <String>{};
    final entries = state.entries;
    final rows = onScreen == null
        ? entries
        : [
            for (final i in onScreen)
              if (i >= 0 && i < entries.length) entries[i],
          ];
    for (final entry in rows) {
      final view = entry.postView;
      if (view == null) continue;
      final id = engagementTargetId(view.post);
      if (id.isNotEmpty && seen.add(id)) {
        ids.add(id);
        if (ids.length >= 30) break;
      }
    }
    if (ids.isEmpty) return;
    _refreshingCounters = true;
    _lastCountersRefresh = now;
    try {
      final counters = await _posts.getPostCounters(ids);
      if (isClosed || counters.isEmpty) return;
      engagement.applyLiveCounters(counters, requestedAt: now);
      _checkMissing(ids, counters);
    } on Object {
      // Best-effort: live counters never surface errors or disrupt the feed.
    } finally {
      _refreshingCounters = false;
    }
  }

  /// Asks for the counts of the originals of the REPOST rows just shown. The
  /// server leaves a repost row's own counts at 0, so without this the row
  /// showed none until the first [refreshCounters] tick, up to 30 s later.
  Future<void> _countReposts() async {
    final engagement = _engagement;
    if (isClosed || engagement == null) return;
    final ids = <String>[];
    for (final entry in state.entries) {
      if (ids.length >= 30) break; // the most one call takes
      final post = entry.postView?.post;
      if (post == null || post.kind != pb.PostKind.POST_KIND_REPOST) continue;
      final id = engagementTargetId(post);
      if (id.isEmpty ||
          engagement.state.liveCounters.containsKey(id) ||
          !_countedReposts.add(id)) {
        continue;
      }
      ids.add(id);
    }
    if (ids.isEmpty) return;
    final now = DateTime.now();
    try {
      final counters = await _posts.getPostCounters(ids);
      if (isClosed || counters.isEmpty) return;
      engagement.applyLiveCounters(counters, requestedAt: now);
    } on Object {
      // Best-effort: the tick asks again for the rows on screen.
    }
  }

  /// A counters answer leaves out posts the viewer can no longer see: deleted
  /// by their author, hidden by a moderator, or behind a new block. A since
  /// refresh never re-sends saved rows, so such a row would stay on screen.
  /// Reading the post once confirms it: a NOT_FOUND removes it from every
  /// cached feed ([PostsRepository.getPost]) and from this one through
  /// `removedPosts`. Best-effort, a few per tick, each id once.
  void _checkMissing(List<String> asked, List<pb.PostCounters> counters) {
    final answered = {for (final c in counters) c.postId};
    var checks = 0;
    for (final id in asked) {
      if (checks >= kMaxMissingChecks) break;
      if (answered.contains(id) || !_missingChecked.add(id)) continue;
      checks++;
      // A NOT_FOUND is handled inside getPost; any other failure is ignored.
      _posts.getPost(id).ignore();
    }
  }

  /// Returns whether the refresh brought a post this cubit had not seen, or
  /// null when it was skipped or failed.
  ///
  /// While a refresh runs, an automatic one is skipped. One the viewer asked
  /// for (a pull, a Home retap, a follow) waits for it and then asks again:
  /// the running one may hold its new posts behind the pill, or predate the
  /// follow.
  Future<bool?> _refresh({required bool userInitiated}) async {
    if (isClosed) return null;
    if (state.refreshing) {
      final running = _inFlight;
      if (!userInitiated || running == null) return null;
      await running;
      if (isClosed) return null;
      return _refresh(userInitiated: true);
    }
    final run = _refreshNow(userInitiated: userInitiated);
    _inFlight = run;
    unawaited(
      run.whenComplete(() {
        if (!identical(_inFlight, run)) return;
        _inFlight = null;
        _flushFollowRefresh();
      }),
    );
    return run;
  }

  /// The refresh running now, if any (see [reloadFromServer]).
  Future<bool?>? _inFlight;

  Future<bool?> _refreshNow({required bool userInitiated}) async {
    final limited = _timeline.rateLimitedFor();
    if (limited != null) {
      _holdBack(limited);
      return null;
    }
    // Any refresh dispatched after the change can satisfy the burst.
    if (_followPending) {
      _followPending = false;
      _followRefresh?.cancel();
      userInitiated = true;
    }
    final hadPosts = state.hasPosts;
    // Deep in a long list an automatic refresh keeps every stored row: the
    // retention cut would delete the rows the user is reading.
    final keepRows =
        !userInitiated && state.entries.length >= kTimelineRetention;
    emit(state.copyWith(refreshing: true));
    final requestedAt = DateTime.now();
    try {
      final snapshot = keepRows
          ? await _timeline.refresh(_feed, trim: false)
          : await _timeline.refresh(_feed);
      if (isClosed) return null;
      final fresh = _postIds(snapshot).any((id) => !_known.contains(id));
      if (userInitiated) {
        _held.clear();
        _quietRefreshes = 0;
      }
      _engagement?.reconcileReplyCounts(
        _replyCounts(snapshot),
        requestedAt: requestedAt,
      );
      _apply(snapshot, holdNew: !userInitiated && hadPosts);
      emit(
        state.copyWith(
          status: TimelineStatus.ready,
          refreshing: false,
          clearError: true,
          clearNotice: true,
          unavailable: false,
        ),
      );
      return fresh;
    } on AppException catch (e) {
      _fail(e);
    } catch (_) {
      _fail(const UnknownApiException('Something went wrong.'));
    }
    return null;
  }

  /// Shows the rows a refresh held back (the pill was tapped).
  void showNewPosts() {
    if (_held.isEmpty) return;
    _held.clear();
    _emitVisible();
  }

  /// Infinite scroll. No-op without an older page, while loading, or after a
  /// failure until [retryLoadMore].
  Future<void> loadMore() async {
    if (isClosed ||
        !state.hasMore ||
        state.loadingMore ||
        state.refreshing ||
        state.loadMoreFailed) {
      return;
    }
    final limited = _timeline.rateLimitedFor();
    if (limited != null) {
      if (state.notice is! RateLimitedException) _holdBack(limited);
      return;
    }
    emit(state.copyWith(loadingMore: true));
    try {
      final snapshot = await _timeline.loadOlder(_feed);
      if (isClosed) return;
      _apply(snapshot);
      emit(state.copyWith(loadingMore: false));
    } on AppException catch (e) {
      _failMore(e);
    } catch (_) {
      _failMore(const UnknownApiException('Something went wrong.'));
    }
  }

  /// The user tapped Retry under a failed older-page load.
  Future<void> retryLoadMore() async {
    if (isClosed || !state.loadMoreFailed) return;
    emit(state.copyWith(loadMoreFailed: false));
    await loadMore();
  }

  /// Loads the gap row [itemKey]: exactly one call with its gap token.
  Future<void> fillGap(String itemKey) async {
    if (isClosed || state.loadingGapKey != null) return;
    final limited = _timeline.rateLimitedFor();
    if (limited != null) {
      _holdBack(limited);
      return;
    }
    emit(state.copyWith(loadingGapKey: itemKey));
    try {
      final snapshot = await _timeline.fillGap(_feed, itemKey);
      if (isClosed) return;
      _apply(snapshot);
      emit(state.copyWith(clearLoadingGap: true));
    } on AppException catch (e) {
      if (isClosed || _listGone(e)) return;
      emit(state.copyWith(clearLoadingGap: true, notice: e));
    } catch (_) {
      if (isClosed) return;
      emit(
        state.copyWith(
          clearLoadingGap: true,
          notice: const UnknownApiException('Something went wrong.'),
        ),
      );
    }
  }

  /// Re-reads the cache (no RPC): after the caller's own post was stored.
  Future<void> reloadFromCache() async {
    final cached = await _timeline.cached(_feed);
    if (isClosed) return;
    _apply(cached);
  }

  /// The profile shows this post in its Pinned row, so the Posts tab
  /// must not repeat it below. Only the visible rows change: the post stays in
  /// the cached snapshot and returns when [postId] is cleared (the pin was
  /// removed, or its row failed to load). `null` clears.
  void setExcludedPostId(String? postId) {
    final id = (postId == null || postId.isEmpty) ? null : postId;
    if (id == _excludedPostId) return;
    _excludedPostId = id;
    _emitVisible();
  }

  /// D6: the caller blocked or muted [userId]; their posts leave the list.
  void hideAuthor(String userId) {
    if (_hiddenAuthors.add(userId)) _emitVisible();
  }

  /// D6: the caller unblocked or unmuted [userId]; their cached posts return.
  void restoreAuthor(String userId) {
    if (_hiddenAuthors.remove(userId)) _emitVisible();
  }

  /// A moderator hid [postId] from this community feed. It leaves the
  /// visible rows at once (local only, no RPC); the cached snapshot keeps it so
  /// [showPostAgain] can bring it back after a failure or an Undo.
  void hidePostLocally(String postId) {
    if (_removed.add(postId)) _emitVisible();
  }

  /// Undoes [hidePostLocally].
  void showPostAgain(String postId) {
    if (_removed.remove(postId)) _emitVisible();
  }

  /// Deletes the caller's post. It leaves the list at once and comes back if
  /// the call fails (the error is rethrown for the card's snackbar). One
  /// idempotency key per post until it succeeds, so a retry is the same
  /// intent.
  Future<void> deletePost(String postId) async {
    final removedView = _snapshot.entries
        .map((e) => e.postView)
        .where((v) => v != null && v.post.postId == postId)
        .firstOrNull;
    final key = _deleteKeys[postId] ??= _uuid.v4();
    _removed.add(postId);
    _emitVisible();
    try {
      await _posts.deletePost(postId: postId, idempotencyKey: key);
    } catch (_) {
      _removed.remove(postId);
      _emitVisible();
      rethrow;
    }
    _deleteKeys.remove(postId);
    final parentId = removedView?.post.replyToPostId ?? '';
    if (parentId.isNotEmpty) {
      try {
        _posts.notifyReplyDeleted(parentId);
      } on Object {
        // Ignore on unstubbed test mocks.
      }
    }
    if (removedView != null) onPostDeleted?.call(removedView);
  }

  /// The viewer's own REPOST row leaves the list (and the cache) once
  /// the engagement overlay has settled with the original not reposted: the
  /// undo was confirmed. Only the local half of [deletePost]; no RPC. A failed
  /// undo rolls the overlay back to `reposted`, so the row stays. Same test as
  /// the repost button's (`matches`: the row still says what it said when the
  /// caller acted), so a refreshed row of a later repost is left alone.
  void _onEngagement(EngagementState engagement) {
    final me = viewerUserId;
    if (isClosed || me == null || engagement.entries.isEmpty) return;
    final reposts = _repostsByTarget ??= _indexReposts();
    var changed = false;
    for (final update in engagement.entries.entries) {
      final entry = update.value;
      if (entry.busy || entry.reposted) continue;
      for (final view in reposts[update.key] ?? const <pb.PostView>[]) {
        final id = view.post.postId;
        if (view.post.author.userId != me ||
            !entry.matches(view) ||
            !_removed.add(id)) {
          continue;
        }
        changed = true;
        unawaited(_posts.forgetPostLocally(id));
      }
    }
    if (changed) _emitVisible();
  }

  Map<String, List<pb.PostView>> _indexReposts() {
    final result = <String, List<pb.PostView>>{};
    for (final row in _snapshot.entries) {
      final view = row.postView;
      if (view == null || view.post.kind != PostKind.POST_KIND_REPOST) continue;
      (result[engagementTargetId(view.post)] ??= []).add(view);
    }
    return result;
  }

  // -- internals -----------------------------------------------------------

  Iterable<String> _postIds(TimelineSnapshot s) => [
    for (final e in s.entries)
      if (!e.isGap) e.postView!.post.postId,
  ];

  /// The reply count each post of [s] carries (REPOST rows left out: their
  /// counters are the REPOST doc's, not the original's).
  Map<String, int> _replyCounts(TimelineSnapshot s) => {
    for (final e in s.entries)
      if (!e.isGap &&
          e.postView!.post.kind != PostKind.POST_KIND_REPOST)
        e.postView!.post.postId: e.postView!.post.replyCount.toInt(),
  };

  /// Stores [snapshot] as the latest and emits the visible rows. With
  /// [holdNew], posts not seen before (and not the viewer's own) are held
  /// behind the pill instead of being inserted.
  void _apply(TimelineSnapshot snapshot, {bool holdNew = false}) {
    final ids = <String>{};
    for (final e in snapshot.entries) {
      final view = e.postView;
      if (view == null) continue;
      final id = view.post.postId;
      ids.add(id);
      if (holdNew &&
          !_known.contains(id) &&
          view.post.author.userId != viewerUserId) {
        _held.add(id);
      }
    }
    // Only rows of the stored feed can be new or not: a row trimmed away
    // comes back, if at all, as an older page, never as a refresh's new post.
    // Resetting keeps the set the size of the feed for a long session.
    _known
      ..clear()
      ..addAll(ids);
    // A removed post (refresh `removed_ids`, or a replaced feed) can no
    // longer be waiting behind the "N new posts" pill.
    if (_held.isNotEmpty) _held.retainAll(ids);
    // Removals and missing-post checks are kept past the feed so a slow
    // server read cannot bring a deleted post back; past a bound, only the
    // ids still in the feed are kept.
    if (_removed.length > kMaxTrackedIds) _removed.retainAll(ids);
    if (_missingChecked.length > kMaxTrackedIds) {
      _missingChecked.retainAll(ids);
    }
    if (_countedReposts.length > kMaxTrackedIds) _countedReposts.clear();
    _snapshot = snapshot;
    _repostsByTarget = null;
    _emitVisible();
  }

  /// Whether [view] stays out of the list whether or not it is held: removed,
  /// excluded, or by (or embedding) a hidden author.
  bool _hiddenRow(pb.PostView view) {
    final id = view.post.postId;
    // A REPOST or QUOTE of a hidden author's post is a copy of their text:
    // it leaves the list too.
    final embeddedAuthor = view.post.hasEmbedded()
        ? view.post.embedded.author.userId
        : '';
    return _removed.contains(id) ||
        id == _excludedPostId ||
        _hiddenAuthors.contains(view.post.author.userId) ||
        (embeddedAuthor.isNotEmpty && _hiddenAuthors.contains(embeddedAuthor));
  }

  List<TimelineEntry> _visible(TimelineSnapshot s) {
    final rows = <TimelineEntry>[];
    for (final e in s.entries) {
      final view = e.postView;
      if (view != null) {
        if (_held.contains(view.post.postId) || _hiddenRow(view)) continue;
      } else if (rows.isEmpty) {
        // A gap with nothing visible above it (its posts are held back).
        continue;
      }
      rows.add(e);
    }
    return rows;
  }

  /// The held posts that showing them would actually add: a post held before
  /// its author was muted or blocked, or before it was removed, is neither
  /// counted by the pill nor shown on it.
  List<pb.PostView> _heldVisible() {
    if (_held.isEmpty) return const [];
    return [
      for (final e in _snapshot.entries)
        if (e.postView case final view?
            when _held.contains(view.post.postId) && !_hiddenRow(view))
          view,
    ];
  }

  /// Distinct authors of [held], newest first, capped for the pill.
  List<NewPostAuthor> _heldAuthors(List<pb.PostView> held) {
    if (held.isEmpty) return const [];
    final seen = <String>{};
    final out = <NewPostAuthor>[];
    for (final view in held) {
      final author = view.post.author;
      if (!seen.add(author.userId)) continue;
      out.add(
        NewPostAuthor(
          userId: author.userId,
          name: author.displayName,
          avatarUrl: author.avatarUrl,
        ),
      );
      if (out.length == kNewPostAvatarCount) break;
    }
    return out;
  }

  void _emitVisible() {
    if (isClosed) return;
    final held = _heldVisible();
    emit(
      state.copyWith(
        entries: _visible(_snapshot),
        hasMore: _snapshot.hasMore,
        newPosts: held.length,
        newPostAuthors: _heldAuthors(held),
        authorProtected: _snapshot.authorProtected,
      ),
    );
    unawaited(_countReposts());
  }

  /// A RATE_LIMITED answer is known: show it without sending anything.
  void _holdBack(RateLimitedException limited) {
    if (isClosed) return;
    if (state.hasPosts) {
      emit(state.copyWith(notice: limited));
    } else {
      emit(state.copyWith(status: TimelineStatus.error, error: limited));
    }
  }

  /// A list feed answered NOT_FOUND: nothing of it may stay on screen (the
  /// repository already dropped its cache).
  bool _listGone(AppException error) {
    if (!_feed.isList || error is! NotFoundException) return false;
    _snapshot = const TimelineSnapshot();
    _repostsByTarget = null;
    _held.clear();
    emit(
      state.copyWith(
        status: TimelineStatus.ready,
        entries: const [],
        hasMore: false,
        refreshing: false,
        loadingMore: false,
        newPosts: 0,
        newPostAuthors: const [],
        unavailable: true,
        clearError: true,
        clearNotice: true,
        clearLoadingGap: true,
      ),
    );
    return true;
  }

  void _fail(AppException error) {
    if (isClosed || _listGone(error)) return;
    if (state.hasPosts) {
      emit(state.copyWith(refreshing: false, notice: error));
    } else {
      emit(
        state.copyWith(
          status: TimelineStatus.error,
          refreshing: false,
          error: error,
        ),
      );
    }
  }

  void _failMore(AppException error) {
    if (isClosed || _listGone(error)) return;
    emit(
      state.copyWith(
        loadingMore: false,
        loadMoreFailed: true,
        notice: error is RateLimitedException ? error : null,
      ),
    );
  }

  @override
  Future<void> close() async {
    _closing = true;
    _followRefresh?.cancel();
    await _removedSub.cancel();
    await _engagementSub?.cancel();
    await _relationshipSub?.cancel();
    return super.close();
  }
}
