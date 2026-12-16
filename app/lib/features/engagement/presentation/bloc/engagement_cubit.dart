import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/engagement/v1/engagement.pb.dart' as pb;
import '../../../../gen/dzeroth/engagement/v1/engagement.pbenum.dart'
    show ShareChannel;
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as posts_pb;
import '../../data/engagement_repository.dart';
import '../../domain/engagement_entry.dart';
import 'engagement_state.dart';

/// One kind of action (like or repost) on one target.
class _Lane {
  /// A request is in flight.
  bool busy = false;

  /// The latest intent the user asked for while this lane is active; null
  /// when idle.
  bool? wanted;

  /// The idempotency key of the current intent and the intent it belongs to.
  String? key;
  bool? keyIntent;
}

/// What the cubit knows about one target.
class _Target {
  _Target(EngagementEntry shown) : base = shown, confirmed = shown;

  /// What the row said when the caller first acted.
  final EngagementEntry base;

  /// The last state the server confirmed (the row's own state until then).
  EngagementEntry confirmed;

  final _Lane like = _Lane();
  final _Lane repost = _Lane();

  /// When the viewer last acted on the target or the server last answered;
  /// see [EngagementEntry.holdAfterAction].
  DateTime? actedAt;

  bool get busy => like.busy || repost.busy;
}

/// What the cubit knows about one session reply delta.
class _ReplyDelta {
  _ReplyDelta(this.at, this.base);

  /// When the delta last changed.
  DateTime at;

  /// The server's reply count without any of the delta, when known.
  int? base;
}

/// The session-wide engagement overlay (likes and reposts): optimistic
/// update with rollback, one idempotency key per user intent, and per-post
/// serialisation ("Rule 4").
///
/// - Keyed by *target id*: the original for a REPOST row, else the post.
///   Every card of the same target (Home, profile, detail, thread) reads the
///   same entry, so a like shows everywhere at once.
/// - [setLiked] / [setReposted] flip the entry at once, send one request,
///   and on failure restore the last server-confirmed state and report the
///   error once ([EngagementState.failure]). Never auto-retried: the user
///   taps again, which reuses the intent's key.
/// - While a request is in flight further taps only record the *latest*
///   intent (the entry already shows it). When the request settles, one
///   follow-up is sent only if that intent differs from what the server now
///   has; a stale intent is never resent.
/// - Like and repost are independent lanes, so liking while a repost is
///   being sent does not wait.
/// - A count that is unknown (REPOST rows) stays unknown until a server
///   answer brings the real count.
/// - After an action the entry wins over every row and every counters
///   answer for [EngagementEntry.holdAfterAction]: rows and counters can
///   come from a server cache older than the action (audit E-09).
/// - [reset] (sign-out) forgets everything; requests still in flight are
///   ignored when they land.
class EngagementCubit extends Cubit<EngagementState> {
  EngagementCubit({
    required EngagementRepository repository,
    this.onUnexpectedError,
    Uuid? uuid,
    DateTime Function()? clock,
  }) : _repository = repository,
       _uuid = uuid ?? const Uuid(),
       _now = clock ?? DateTime.now,
       super(const EngagementState());

  final EngagementRepository _repository;
  final Uuid _uuid;
  final DateTime Function() _now;
  final void Function(Object error, StackTrace stack)? onUnexpectedError;

  /// The most targets the cubit remembers. Past it the least recently used
  /// idle targets are forgotten (their cards show the row's own data again),
  /// so a long session does not keep every post ever liked in memory.
  static const maxTargets = 1000;

  /// How long after a reply delta changed a server count of unknown origin
  /// can still predate the reply (a cached row or counters answer): within
  /// it the delta is kept (audit E-10).
  static const replyDeltaGrace = Duration(seconds: 90);

  /// The longest a reply delta waits for the server to catch up before the
  /// server's count wins anyway (a reply removed by a moderator never
  /// shows up in the count).
  static const replyDeltaMaxAge = Duration(minutes: 10);

  /// Least recently used first (a Dart map keeps insertion order; [_publish]
  /// moves a target to the end).
  final Map<String, _Target> _targets = {};
  final Map<String, _ReplyDelta> _replyMeta = {};
  int _generation = 0;
  int _serial = 0;

  /// Likes ([liked] true) or unlikes [postId]. [shown] is what the row
  /// displays right now (the starting point the first time).
  Future<void> setLiked(
    String postId, {
    required bool liked,
    required EngagementEntry shown,
  }) => _set(postId, liked, shown, isLike: true);

  /// Reposts ([reposted] true) or undoes the repost of [postId].
  Future<void> setReposted(
    String postId, {
    required bool reposted,
    required EngagementEntry shown,
  }) => _set(postId, reposted, shown, isLike: false);

  /// The caller shared [postId] outside the app (a copied link or a
  /// completed share sheet): reports it once per post per session
  /// ([EngagementRepository.recordPostShare]) and, when the server answers,
  /// shows its share count on every card of that target. Silent on any
  /// failure. [shown] is what the row displays now (the starting point when
  /// the target has no entry yet).
  Future<void> recordShare(
    String postId,
    ShareChannel channel, {
    required EngagementEntry shown,
  }) async {
    if (isClosed || postId.isEmpty) return;
    final generation = _generation;
    final result = await _repository.recordPostShare(
      postId: postId,
      channel: channel,
    );
    if (result == null || isClosed || generation != _generation) return;
    var target = _targets[postId];
    if (target == null || _outdated(target, shown)) {
      target = _targets[postId] = _Target(shown);
    }
    target.confirmed = target.confirmed.copyWith(
      shareCount: result.shareCount.toInt(),
    );
    target.actedAt = _now();
    _publish(postId);
  }

  /// Adjusts the displayed reply count of [postId] by [delta] (`+1` when a
  /// reply is published, `-1` when a reply is deleted) across every mounted
  /// card without waiting for a feed refresh.
  void adjustReplyCount(String postId, int delta) {
    if (isClosed || postId.isEmpty || delta == 0) return;
    final next = Map<String, int>.of(state.replyDeltas);
    final updated = (next.remove(postId) ?? 0) + delta;
    if (updated != 0) {
      next[postId] = updated;
      final meta = _replyMeta[postId];
      if (meta == null) {
        // The last server count seen, from before this reply, is the base.
        _replyMeta[postId] = _ReplyDelta(
          _now(),
          state.liveCounters[postId]?.replyCount.toInt(),
        );
      } else {
        meta.at = _now();
      }
      while (next.length > maxTargets) {
        _replyMeta.remove(next.keys.first);
        next.remove(next.keys.first);
      }
    } else {
      _replyMeta.remove(postId);
    }
    emit(state.copyWith(replyDeltas: Map.unmodifiable(next)));
  }

  /// Drops session reply deltas for [postIds] unconditionally. Only for
  /// counts known to include every reply of this session; a refreshed feed
  /// uses [reconcileReplyCounts].
  void clearReplyDeltasFor(Iterable<String> postIds) {
    if (isClosed || state.replyDeltas.isEmpty) return;
    Map<String, int>? next;
    for (final id in postIds) {
      if (state.replyDeltas.containsKey(id)) {
        next ??= Map<String, int>.of(state.replyDeltas);
        next.remove(id);
        _replyMeta.remove(id);
      }
    }
    if (next == null) return;
    emit(state.copyWith(replyDeltas: Map.unmodifiable(next)));
  }

  /// Reconciles session reply deltas with server reply counts
  /// ([serverCounts], post id to `replyCount`) that were requested at
  /// [requestedAt]. A delta is dropped once the server's count shows it;
  /// an answer that may predate the reply keeps it, so a reply the viewer
  /// just posted never vanishes from the count (audit E-10). A null
  /// [requestedAt] means the counts are known to be current: every delta
  /// for them is dropped.
  void reconcileReplyCounts(
    Map<String, int> serverCounts, {
    DateTime? requestedAt,
  }) {
    if (isClosed || state.replyDeltas.isEmpty) return;
    Map<String, int>? next;
    for (final e in serverCounts.entries) {
      final delta = state.replyDeltas[e.key];
      if (delta == null) continue;
      final kept = _reconciledDelta(e.key, delta, e.value, requestedAt);
      if (kept == delta) continue;
      next ??= Map<String, int>.of(state.replyDeltas);
      if (kept == 0) {
        next.remove(e.key);
        _replyMeta.remove(e.key);
      } else {
        next[e.key] = kept;
      }
    }
    if (next == null) return;
    emit(state.copyWith(replyDeltas: Map.unmodifiable(next)));
  }

  /// The part of [delta] on [postId] that a server count of [server],
  /// requested at [requestedAt], does not show yet; 0 drops the delta.
  int _reconciledDelta(
    String postId,
    int delta,
    int server,
    DateTime? requestedAt,
  ) {
    final meta = _replyMeta[postId];
    if (requestedAt == null || meta == null) return 0;
    if (!requestedAt.isBefore(meta.at.add(replyDeltaMaxAge))) return 0;
    final base = meta.base;
    if (base != null) {
      final caught = server - base;
      if (delta > 0 ? caught >= delta : caught <= delta) return 0;
      // Partly caught up: keep the rest, measured from this count.
      final progressed = delta > 0 ? caught > 0 : caught < 0;
      meta.base = server;
      return progressed ? delta - caught : delta;
    }
    if (requestedAt.isBefore(meta.at)) {
      // Asked before the reply: the count is the base.
      meta.base = server;
      return delta;
    }
    if (!requestedAt.isBefore(meta.at.add(replyDeltaGrace))) return 0;
    return delta;
  }

  /// Merges a batch of server counters from `GetPostCounters` into
  /// [EngagementState.liveCounters], reconciles reply deltas
  /// ([reconcileReplyCounts]) and moves the counts of every idle entry to
  /// them, so a card the viewer acted on keeps showing other people's likes
  /// (audit E-11). Never overwrites an in-flight mutation, nor an entry the
  /// viewer acted on within [EngagementEntry.holdAfterAction] of
  /// [requestedAt] (when the counters were requested; null: just now).
  void applyLiveCounters(
    Iterable<posts_pb.PostCounters> counters, {
    DateTime? requestedAt,
  }) {
    if (isClosed) return;
    Map<String, posts_pb.PostCounters>? nextLive;
    Map<String, int>? nextReplyDeltas;
    Map<String, EngagementEntry>? nextEntries;
    for (final c in counters) {
      if (c.postId.isEmpty) continue;
      final existing = state.liveCounters[c.postId];
      if (existing == null ||
          existing.likeCount != c.likeCount ||
          existing.repostCount != c.repostCount ||
          existing.replyCount != c.replyCount ||
          existing.shareCount != c.shareCount ||
          existing.viewCount != c.viewCount) {
        nextLive ??= Map<String, posts_pb.PostCounters>.of(state.liveCounters);
        nextLive.remove(c.postId);
        nextLive[c.postId] = c;
        while (nextLive.length > maxTargets) {
          nextLive.remove(nextLive.keys.first);
        }
      }
      final delta = state.replyDeltas[c.postId];
      if (delta != null) {
        final kept = _reconciledDelta(
          c.postId,
          delta,
          c.replyCount.toInt(),
          requestedAt,
        );
        if (kept != delta) {
          nextReplyDeltas ??= Map<String, int>.of(state.replyDeltas);
          if (kept == 0) {
            nextReplyDeltas.remove(c.postId);
            _replyMeta.remove(c.postId);
          } else {
            nextReplyDeltas[c.postId] = kept;
          }
        }
      }
      final target = _targets[c.postId];
      if (target != null && _takesCounters(target, requestedAt)) {
        final counted = target.confirmed.copyWith(
          likeCount: c.likeCount.toInt(),
          repostCount: c.repostCount.toInt(),
          shareCount: c.shareCount.toInt(),
        );
        if (!counted.sameState(target.confirmed)) {
          target.confirmed = counted;
          nextEntries ??= {...state.entries};
          nextEntries[c.postId] = _display(target);
        }
      }
    }
    if (nextLive == null && nextReplyDeltas == null && nextEntries == null) {
      return;
    }
    emit(
      state.copyWith(
        entries: nextEntries,
        liveCounters: nextLive == null ? null : Map.unmodifiable(nextLive),
        replyDeltas: nextReplyDeltas == null
            ? null
            : Map.unmodifiable(nextReplyDeltas),
      ),
    );
  }

  /// Whether counters requested at [requestedAt] are newer than what
  /// [target] shows: no request in flight and no action of the viewer's
  /// within [EngagementEntry.holdAfterAction] before they were requested.
  bool _takesCounters(_Target target, DateTime? requestedAt) {
    if (target.busy) return false;
    final acted = target.actedAt;
    if (acted == null) return true;
    final asked = requestedAt ?? _now();
    return !asked.isBefore(acted.add(EngagementEntry.holdAfterAction));
  }

  /// Whether the row [shown] is newer than what [target] started from: the
  /// server's newer data then wins. Not while a request runs, and not
  /// within [EngagementEntry.holdAfterAction] of the viewer's last action
  /// (the row may come from a cache older than the action, audit E-09).
  bool _outdated(_Target target, EngagementEntry shown) {
    if (target.busy) return false;
    final acted = target.actedAt;
    if (acted != null &&
        _now().difference(acted) < EngagementEntry.holdAfterAction) {
      return false;
    }
    return !target.base.agreesWith(shown);
  }

  /// The failure was shown; clears it.
  void failureShown() {
    if (!isClosed && state.failure != null) {
      emit(state.copyWith(clearFailure: true));
    }
  }

  /// Sign-out: forget every entry, key and queued intent.
  void reset() {
    _generation++;
    _targets.clear();
    _replyMeta.clear();
    if (!isClosed) emit(const EngagementState());
  }

  Future<void> _set(
    String postId,
    bool intent,
    EngagementEntry shown, {
    required bool isLike,
  }) async {
    if (isClosed || postId.isEmpty) return;
    var target = _targets[postId];
    // The row was refreshed since the last action (the server's newer data
    // wins): start again from what it says now.
    if (target == null || _outdated(target, shown)) {
      target = _targets[postId] = _Target(shown);
    }
    final lane = isLike ? target.like : target.repost;
    if (lane.busy) {
      // Latest intent wins; the display follows it, one request at a time.
      lane.wanted = intent;
      target.actedAt = _now();
      _publish(postId);
      return;
    }
    final confirmedFlag = isLike
        ? target.confirmed.liked
        : target.confirmed.reposted;
    if (confirmedFlag == intent) return;

    lane.busy = true;
    lane.wanted = intent;
    target.actedAt = _now();
    _publish(postId);
    final generation = _generation;
    while (true) {
      final wanted = lane.wanted!;
      final key = _keyFor(lane, wanted);
      try {
        final result = await _send(postId, wanted, key, isLike: isLike);
        if (generation != _generation) return;
        lane.key = null;
        lane.keyIntent = null;
        target.confirmed = _confirm(target.confirmed, result, isLike);
        target.actedAt = _now();
        final flag = isLike
            ? target.confirmed.liked
            : target.confirmed.reposted;
        if (lane.wanted != null && lane.wanted != flag) continue;
        lane.busy = false;
        lane.wanted = null;
        _publish(postId);
        return;
      } on AppException catch (error) {
        if (generation != _generation) return;
        _fail(postId, lane, isLike, wanted, error);
        return;
      } catch (error, stack) {
        onUnexpectedError?.call(error, stack);
        if (generation != _generation) return;
        _fail(
          postId,
          lane,
          isLike,
          wanted,
          const UnknownApiException('Something went wrong.'),
        );
        return;
      }
    }
  }

  /// The key of the current intent: reused until it succeeds; the opposite
  /// intent (unlike after a failed like) is a different request and gets its
  /// own key.
  String _keyFor(_Lane lane, bool intent) {
    if (lane.key == null || lane.keyIntent != intent) {
      lane.key = _uuid.v4();
      lane.keyIntent = intent;
    }
    return lane.key!;
  }

  Future<pb.PostEngagement> _send(
    String postId,
    bool intent,
    String key, {
    required bool isLike,
  }) {
    if (isLike) {
      return intent
          ? _repository.like(postId: postId, idempotencyKey: key)
          : _repository.unlike(postId: postId, idempotencyKey: key);
    }
    return intent
        ? _repository.repost(postId: postId, idempotencyKey: key)
        : _repository.undoRepost(postId: postId, idempotencyKey: key);
  }

  EngagementEntry _confirm(
    EngagementEntry entry,
    pb.PostEngagement result,
    bool isLike,
  ) => isLike
      ? entry.copyWith(
          liked: result.likedByViewer,
          likeCount: result.likeCount.toInt(),
        )
      : entry.copyWith(
          reposted: result.repostedByViewer,
          repostCount: result.repostCount.toInt(),
        );

  void _fail(
    String postId,
    _Lane lane,
    bool isLike,
    bool intent,
    AppException error,
  ) {
    // Rollback: with no wanted intent the display is the confirmed state.
    lane.busy = false;
    lane.wanted = null;
    _publish(
      postId,
      failure: EngagementFailure(
        postId: postId,
        action: isLike
            ? (intent ? EngagementAction.like : EngagementAction.unlike)
            : (intent ? EngagementAction.repost : EngagementAction.undoRepost),
        error: error,
        serial: ++_serial,
      ),
    );
  }

  /// The entry the cards show: the confirmed state with each active lane's
  /// wanted intent applied (flag, and the count moved by one).
  EngagementEntry _display(_Target t) {
    var e = t.confirmed;
    final like = t.like.wanted;
    if (like != null && like != e.liked) {
      e = e.copyWith(
        liked: like,
        likeCount: _moved(e.likeCount, like ? 1 : -1),
      );
    }
    final repost = t.repost.wanted;
    if (repost != null && repost != e.reposted) {
      e = e.copyWith(
        reposted: repost,
        repostCount: _moved(e.repostCount, repost ? 1 : -1),
      );
    }
    return EngagementEntry(
      liked: e.liked,
      reposted: e.reposted,
      likeCount: e.likeCount,
      repostCount: e.repostCount,
      shareCount: e.shareCount,
      likeBusy: t.like.busy,
      repostBusy: t.repost.busy,
      base: t.base,
      actedAt: t.actedAt,
    );
  }

  static int? _moved(int? count, int delta) =>
      count == null ? null : (count + delta < 0 ? 0 : count + delta);

  void _publish(String postId, {EngagementFailure? failure}) {
    final target = _targets[postId];
    if (isClosed || target == null) return;
    _targets.remove(postId);
    _targets[postId] = target;
    final entries = {...state.entries};
    entries.remove(postId);
    entries[postId] = _display(target);
    _forgetOldest(entries);
    emit(state.copyWith(entries: entries, failure: failure));
  }

  /// Forgets the least recently used idle targets past [maxTargets]. A target
  /// with a request in flight is kept.
  void _forgetOldest(Map<String, EngagementEntry> entries) {
    var excess = _targets.length - maxTargets;
    if (excess <= 0) return;
    final drop = <String>[];
    for (final e in _targets.entries) {
      if (excess == 0) break;
      if (e.value.busy) continue;
      drop.add(e.key);
      excess--;
    }
    for (final id in drop) {
      _targets.remove(id);
      entries.remove(id);
    }
  }
}
