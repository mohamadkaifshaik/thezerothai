import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../data/hidden_actors.dart';
import '../../data/notifications_repository.dart';
import '../../data/notifications_store.dart';
import 'unread_badge_cubit.dart';

/// Automatic refreshes happen at most this often (section 7).
const kNotificationsRefreshInterval = Duration(seconds: 60);

/// Trailing debounce applied when a foreground social push nudges an already
/// open Notifications screen: bypasses the 60 s resume throttle while
/// coalescing push bursts into a single refresh.
const kNotificationsPushDebounce = Duration(seconds: 2);

enum NotificationsStatus {
  /// Nothing cached yet and the first fetch is running.
  loading,

  /// [NotificationsState.entries] may be shown (possibly empty).
  ready,

  /// Nothing cached and the fetch failed: [NotificationsState.error] blocks.
  error,
}

/// What the notifications screen renders. Plain immutable class.
@immutable
class NotificationsState {
  const NotificationsState({
    this.status = NotificationsStatus.loading,
    this.entries = const [],
    this.hasMore = false,
    this.refreshing = false,
    this.loadingMore = false,
    this.loadMoreFailed = false,
    this.loadingGapKey,
    this.highlightSince,
    this.error,
    this.notice,
  });

  final NotificationsStatus status;

  /// Newest first: notifications and gap markers.
  final List<NotificationEntry> entries;
  final bool hasMore;
  final bool refreshing;
  final bool loadingMore;
  final bool loadMoreFailed;
  final String? loadingGapKey;

  /// Rows with `created_at` after this are drawn as unread. It is the
  /// `seen_at` from before this visit marked everything seen, so the user
  /// still sees what was new. Null = never marked seen (everything is new).
  final DateTime? highlightSince;

  /// Blocking error (nothing cached).
  final AppException? error;

  /// Non-blocking error over cached rows (refresh or page failed).
  final AppException? notice;

  bool get hasNotifications => entries.any((e) => !e.isGap);

  NotificationsState copyWith({
    NotificationsStatus? status,
    List<NotificationEntry>? entries,
    bool? hasMore,
    bool? refreshing,
    bool? loadingMore,
    bool? loadMoreFailed,
    Object? loadingGapKey = _keep,
    Object? highlightSince = _keep,
    Object? error = _keep,
    Object? notice = _keep,
  }) {
    return NotificationsState(
      status: status ?? this.status,
      entries: entries ?? this.entries,
      hasMore: hasMore ?? this.hasMore,
      refreshing: refreshing ?? this.refreshing,
      loadingMore: loadingMore ?? this.loadingMore,
      loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
      loadingGapKey: identical(loadingGapKey, _keep)
          ? this.loadingGapKey
          : loadingGapKey as String?,
      highlightSince: identical(highlightSince, _keep)
          ? this.highlightSince
          : highlightSince as DateTime?,
      error: identical(error, _keep) ? this.error : error as AppException?,
      notice: identical(notice, _keep) ? this.notice : notice as AppException?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotificationsState &&
          status == other.status &&
          (identical(entries, other.entries) ||
              listEquals(entries, other.entries)) &&
          hasMore == other.hasMore &&
          refreshing == other.refreshing &&
          loadingMore == other.loadingMore &&
          loadMoreFailed == other.loadMoreFailed &&
          loadingGapKey == other.loadingGapKey &&
          highlightSince == other.highlightSince &&
          error == other.error &&
          notice == other.notice;

  @override
  int get hashCode => Object.hash(
    status,
    Object.hashAll(entries),
    hasMore,
    refreshing,
    loadingMore,
    loadMoreFailed,
    loadingGapKey,
    highlightSince,
    error,
    notice,
  );
}

const Object _keep = Object();

/// Drives the notifications list over [NotificationsRepository].
///
/// - [load] renders the cache at once, then refreshes unless the list was
///   refreshed less than [kNotificationsRefreshInterval] ago.
/// - After a refresh shows rows newer than the server's `seen_at` (or the
///   badge is non-zero), mark-seen runs **once per refresh** with one
///   idempotency key per call; the badge is cleared locally, and the rows
///   stay highlighted for this visit ([NotificationsState.highlightSince]).
///   A mark-seen failure is silent: the list is the product, the mark is
///   bookkeeping, and its own daily cap must never become an error banner.
/// - Errors with nothing cached are blocking; otherwise a notice. A held
///   RATE_LIMITED answer skips automatic refreshes (no retry storm).
class NotificationsCubit extends Cubit<NotificationsState> {
  NotificationsCubit({
    required NotificationsRepository repository,
    required UnreadBadgeCubit badge,
    this.onUnexpectedError,
    NotificationHiddenActors? hiddenActors,
    Uuid? uuid,
  }) : _repository = repository,
       _badge = badge,
       _hidden = hiddenActors,
       _uuid = uuid ?? const Uuid(),
       super(_visible(hiddenActors, _initialState(repository))) {
    hiddenActors?.changes.addListener(_onHiddenActors);
    final snap = repository.lastSnapshot;
    if (snap != null) {
      _serverSeenAt = snap.seenAt;
      if (snap.seenAt != null) _highlightSet = true;
    }
  }

  static NotificationsState _initialState(NotificationsRepository repository) {
    final snap = repository.lastSnapshot;
    if (snap == null) return const NotificationsState();
    final hasLoadedResult =
        snap.hasNotifications || repository.sinceRefresh != null;
    return NotificationsState(
      status: hasLoadedResult
          ? NotificationsStatus.ready
          : NotificationsStatus.loading,
      entries: snap.entries,
      hasMore: snap.hasMore,
      highlightSince: snap.seenAt,
    );
  }

  final NotificationsRepository _repository;
  final UnreadBadgeCubit _badge;
  final NotificationHiddenActors? _hidden;
  final Uuid _uuid;
  final void Function(Object error, StackTrace stack)? onUnexpectedError;

  DateTime? _serverSeenAt;
  bool _highlightSet = false;
  bool _marking = false;
  Timer? _pendingRefresh;
  Timer? _pushDebounce;

  /// Opens the screen: cache first, then (throttled) one refresh.
  Future<void> load() async {
    NotificationsSnapshot cached;
    try {
      cached = await _repository.cached();
    } on Object catch (error, stack) {
      onUnexpectedError?.call(error, stack);
      cached = const NotificationsSnapshot();
    }
    if (isClosed) return;
    _serverSeenAt = cached.seenAt;
    DateTime? nextHighlight = state.highlightSince;
    if (!_highlightSet && cached.seenAt != null) {
      _highlightSet = true;
      nextHighlight = cached.seenAt;
    }
    final since = _repository.sinceRefresh;
    final freshEnough = since != null && since < kNotificationsRefreshInterval;
    emit(
      state.copyWith(
        status: cached.hasNotifications || freshEnough
            ? NotificationsStatus.ready
            : NotificationsStatus.loading,
        entries: cached.entries,
        hasMore: cached.hasMore,
        highlightSince: nextHighlight,
      ),
    );
    if (freshEnough) {
      unawaited(_markSeenIfNeeded());
      return;
    }
    await _refresh();
  }

  /// Pull-to-refresh and retry.
  Future<void> refresh() => _refresh();

  /// Resume or an FCM nudge: throttled, quiet.
  ///
  /// A nudge inside the throttle window is not dropped: one refresh is
  /// scheduled for when the window ends, so a push received right after a
  /// refresh still shows up without a pull.
  Future<void> refreshIfStale() async {
    if (isClosed || state.refreshing || state.loadingMore) return;
    if (_repository.rateLimitedFor() != null) return;
    final since = _repository.sinceRefreshAttempt;
    if (since != null && since < kNotificationsRefreshInterval) {
      _pendingRefresh ??= Timer(kNotificationsRefreshInterval - since, () {
        _pendingRefresh = null;
        unawaited(refreshIfStale());
      });
      return;
    }
    await _refresh();
  }

  /// A foreground social FCM push arrived while the Notifications screen is
  /// open: bypasses the 60 s resume throttle with a short trailing debounce
  /// ([kNotificationsPushDebounce]) so bursts coalesce into one fresh pull.
  void refreshOnPush() {
    if (isClosed || state.loadingMore) return;
    if (_repository.rateLimitedFor() != null) return;
    _pendingRefresh?.cancel();
    _pendingRefresh = null;
    _pushDebounce?.cancel();
    _pushDebounce = Timer(kNotificationsPushDebounce, () {
      _pushDebounce = null;
      if (isClosed || state.refreshing || state.loadingMore) return;
      if (_repository.rateLimitedFor() != null) return;
      unawaited(_refresh());
    });
  }

  Future<void> _refresh() async {
    if (isClosed || state.refreshing) return;
    final limited = _repository.rateLimitedFor();
    if (limited != null) {
      _failed(limited);
      return;
    }
    emit(state.copyWith(refreshing: true));
    try {
      final snapshot = await _repository.refresh();
      if (isClosed) return;
      emit(
        _applyTo(snapshot).copyWith(
          status: NotificationsStatus.ready,
          refreshing: false,
          error: null,
          notice: null,
        ),
      );
      unawaited(_markSeenIfNeeded());
    } on AppException catch (error, stack) {
      if (isClosed) return;
      if (error is UnknownApiException) onUnexpectedError?.call(error, stack);
      _failed(error, clearRefreshing: true);
    } on Object catch (error, stack) {
      onUnexpectedError?.call(error, stack);
      if (isClosed) return;
      _failed(
        const UnknownApiException('Something went wrong.'),
        clearRefreshing: true,
      );
    }
  }

  void _failed(AppException error, {bool clearRefreshing = false}) {
    final base = clearRefreshing ? state.copyWith(refreshing: false) : state;
    if (base.hasNotifications) {
      emit(base.copyWith(notice: error));
    } else if (base.status == NotificationsStatus.loading ||
        base.status == NotificationsStatus.error) {
      emit(base.copyWith(status: NotificationsStatus.error, error: error));
    } else {
      emit(base.copyWith(notice: error));
    }
  }

  NotificationsState _applyTo(NotificationsSnapshot snapshot) {
    // The highlight is the `seen_at` from before this visit marks anything
    // seen: fixed by the first answer (cache or network) that has one.
    DateTime? nextHighlight = state.highlightSince;
    if (!_highlightSet) {
      _highlightSet = true;
      nextHighlight = snapshot.seenAt;
    }
    final seen = snapshot.seenAt;
    if (seen != null &&
        (_serverSeenAt == null || seen.isAfter(_serverSeenAt!))) {
      _serverSeenAt = seen;
    }
    return state.copyWith(
      entries: snapshot.entries,
      hasMore: snapshot.hasMore,
      highlightSince: nextHighlight,
    );
  }

  /// Infinite scroll (the screen calls it near the end).
  Future<void> loadMore() async {
    if (isClosed || state.loadingMore || state.refreshing || !state.hasMore) {
      return;
    }
    if (state.loadMoreFailed) return;
    await _loadMore();
  }

  /// The footer's inline retry.
  Future<void> retryLoadMore() async {
    if (isClosed || state.loadingMore) return;
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_repository.rateLimitedFor() != null) {
      emit(state.copyWith(loadMoreFailed: true));
      return;
    }
    emit(state.copyWith(loadingMore: true, loadMoreFailed: false));
    try {
      final snapshot = await _repository.loadOlder();
      if (isClosed) return;
      emit(_applyTo(snapshot).copyWith(loadingMore: false));
    } on AppException catch (error, stack) {
      if (isClosed) return;
      if (error is UnknownApiException) onUnexpectedError?.call(error, stack);
      emit(state.copyWith(loadingMore: false, loadMoreFailed: true));
    } on Object catch (error, stack) {
      onUnexpectedError?.call(error, stack);
      if (isClosed) return;
      emit(state.copyWith(loadingMore: false, loadMoreFailed: true));
    }
  }

  /// Fills a refresh-gap row ("Show more").
  Future<void> fillGap(String gapItemKey) async {
    if (isClosed || state.loadingGapKey != null) return;
    emit(state.copyWith(loadingGapKey: gapItemKey, notice: null));
    try {
      final snapshot = await _repository.fillGap(gapItemKey);
      if (isClosed) return;
      emit(_applyTo(snapshot).copyWith(loadingGapKey: null));
    } on AppException catch (error, stack) {
      if (isClosed) return;
      if (error is UnknownApiException) onUnexpectedError?.call(error, stack);
      emit(state.copyWith(loadingGapKey: null, notice: error));
    } on Object catch (error, stack) {
      onUnexpectedError?.call(error, stack);
      if (isClosed) return;
      emit(
        state.copyWith(
          loadingGapKey: null,
          notice: const UnknownApiException('Something went wrong.'),
        ),
      );
    }
  }

  /// Whether the newest cached row is newer than the server's `seen_at`.
  bool get _hasUnreadRows {
    final seen = _serverSeenAt;
    for (final entry in state.entries) {
      final n = entry.value;
      if (n == null || !n.hasCreatedAt()) continue;
      return seen == null || n.createdAt.toDateTime().isAfter(seen);
    }
    return false;
  }

  Timer? _seenRetry;

  Future<void> _markSeenIfNeeded({bool retry = false}) async {
    if (isClosed || _marking || _seenRetry != null) return;
    if (!_hasUnreadRows && _badge.state == 0) return;
    final count = _badge.state;
    _marking = true;
    try {
      final seenAt = await _repository.markSeen(_uuid.v4());
      if (isClosed) return;
      final advanced =
          seenAt != null &&
          (_serverSeenAt == null || seenAt.isAfter(_serverSeenAt!));
      if (advanced) _serverSeenAt = seenAt;
      final covered =
          advanced &&
          !state.entries.any((entry) {
            final row = entry.value;
            return row != null &&
                row.hasCreatedAt() &&
                row.createdAt.toDateTime().isAfter(seenAt);
          });
      if (covered) {
        // A push during the RPC has no timestamp we can prove was covered.
        _badge.seed(_badge.state - count);
      }
      if (!retry && (!covered || _badge.state > 0)) {
        // The server reuses the prior watermark for MarkSeenMinInterval.
        _seenRetry = Timer(const Duration(seconds: 10), () {
          _seenRetry = null;
          unawaited(_markSeenIfNeeded(retry: true));
        });
      }
    } on UnknownApiException catch (error, stack) {
      onUnexpectedError?.call(error, stack);
    } on AppException {
      // Silent: see the class comment.
    } finally {
      _marking = false;
    }
  }

  /// Rows whose shown actor the viewer blocked or muted in this session
  /// leave the list at once (the server leaves them out of later pages).
  static NotificationsState _visible(
    NotificationHiddenActors? hidden,
    NotificationsState s,
  ) {
    if (hidden == null || hidden.isEmpty) return s;
    bool hides(NotificationEntry e) =>
        e.value != null && hidden.hides(e.value!);
    if (!s.entries.any(hides)) return s;
    return s.copyWith(
      entries: [
        for (final e in s.entries)
          if (!hides(e)) e,
      ],
    );
  }

  @override
  void emit(NotificationsState state) => super.emit(_visible(_hidden, state));

  void _onHiddenActors() {
    if (!isClosed) emit(state);
  }

  @override
  Future<void> close() {
    _seenRetry?.cancel();
    _hidden?.changes.removeListener(_onHiddenActors);
    _pendingRefresh?.cancel();
    _pushDebounce?.cancel();
    return super.close();
  }
}
