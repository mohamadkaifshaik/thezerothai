import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../data/messaging_repository.dart';
import '../../data/messaging_store.dart';
import '../../domain/chat_settings.dart';
import '../../domain/e2ee/pipeline/encrypted_messaging.dart';

/// Automatic refreshes on app resume happen at most this often (60 s).
/// Opening the screen and a pull-to-refresh always refresh.
const kConversationsRefreshInterval = Duration(seconds: 60);

/// Incoming message pushes bypass the 60 s resume throttle and use this short
/// debounce instead, so the inbox reorders and updates previews immediately.
const kConversationsPushDebounce = Duration(seconds: 2);

enum ConversationsStatus {
  /// Nothing cached yet and the first fetch is running.
  loading,

  /// [ConversationsState.conversations] may be shown (possibly empty).
  ready,

  /// Nothing cached and the fetch failed: [ConversationsState.error] blocks.
  error,
}

/// What the inbox renders. Plain immutable class.
@immutable
class ConversationsState {
  const ConversationsState({
    this.status = ConversationsStatus.loading,
    this.conversations = const [],
    this.hasMore = false,
    this.refreshing = false,
    this.loadingMore = false,
    this.loadMoreFailed = false,
    this.requestCount,
    this.archivedCount = 0,
    this.error,
    this.notice,
    this.previews = const {},
    this.knownEncrypted = const {},
  });

  final ConversationsStatus status;

  /// What the port said about the newest message of an encrypted
  /// conversation, by conversation id. IN MEMORY ONLY (R14): never passed to
  /// the repository, the store, a route or a log, and dropped with the cubit.
  /// This state has no `toString` and is not freezed, so nothing prints it.
  final Map<String, ConversationPreview> previews;

  /// Ids of loaded rows the vault knows as encrypted (`hasLocal`), computed
  /// together with [conversations]; the cached row's own marker rides on
  /// `lastMessage.encrypted`. Ids only.
  final Set<String> knownEncrypted;

  /// Most recent activity first.
  final List<pb.Conversation> conversations;
  final bool hasMore;
  final bool refreshing;
  final bool loadingMore;
  final bool loadMoreFailed;

  /// Pending message requests ("Message requests" card): the server sends it on
  /// an INBOX first page or since refresh; the repository persists the last
  /// one, so it is shown on a warm start and is null only before any was
  /// ever received.
  final int? requestCount;

  /// Archived conversations, as the server last said (INBOX only).
  final int archivedCount;

  /// Blocking error (nothing cached).
  final AppException? error;

  /// Non-blocking error over cached rows (refresh or page failed).
  final AppException? notice;

  bool get hasConversations => conversations.isNotEmpty;

  ConversationsState copyWith({
    ConversationsStatus? status,
    List<pb.Conversation>? conversations,
    bool? hasMore,
    bool? refreshing,
    bool? loadingMore,
    bool? loadMoreFailed,
    Object? requestCount = _keep,
    int? archivedCount,
    Object? error = _keep,
    Object? notice = _keep,
    Map<String, ConversationPreview>? previews,
    Set<String>? knownEncrypted,
  }) {
    return ConversationsState(
      previews: previews ?? this.previews,
      knownEncrypted: knownEncrypted ?? this.knownEncrypted,
      status: status ?? this.status,
      conversations: conversations ?? this.conversations,
      hasMore: hasMore ?? this.hasMore,
      refreshing: refreshing ?? this.refreshing,
      loadingMore: loadingMore ?? this.loadingMore,
      loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
      requestCount: identical(requestCount, _keep)
          ? this.requestCount
          : requestCount as int?,
      archivedCount: archivedCount ?? this.archivedCount,
      error: identical(error, _keep) ? this.error : error as AppException?,
      notice: identical(notice, _keep) ? this.notice : notice as AppException?,
    );
  }
}

const Object _keep = Object();

/// Drives one folder of the inbox over [MessagingRepository].
///
/// - [load] renders the cache at once, then refreshes (opening always does).
/// - [refreshIfStale] is for resume and a message push: throttled to one
///   attempt per [kConversationsRefreshInterval], quiet, and skipped while a
///   RATE_LIMITED hold is set. There is no timer and no periodic poll.
/// - [refresh] is pull-to-refresh and Retry (unthrottled). A foreground message
///   push calls [refreshIfStale] (from the screen).
/// - Errors with nothing cached are blocking; otherwise a notice over the
///   cached rows.
class ConversationsCubit extends Cubit<ConversationsState> {
  ConversationsCubit({
    required MessagingRepository repository,
    this.folder = Folder.FOLDER_INBOX,
    this.onUnexpectedError,
    this.onInboxSynced,
    DateTime Function()? now,
    EncryptedMessaging? encrypted,
    bool Function()? previewsAllowed,
  }) : _repository = repository,
       _now = now ?? DateTime.now,
       _encrypted = encrypted,
       _previewsAllowed = previewsAllowed,
       super(const ConversationsState()) {
    // An accepted or deleted request changed the cache: re-read it,
    // no network.
    _changes = _repository.conversationsChanged.listen(
      (_) => unawaited(_reloadFromCache()),
    );
    // Only with a port: a tree without the encryption wiring listens to
    // nothing and is exactly today's inbox.
    _previewChanges = encrypted?.previewChanged.listen(_onPreviewChanged);
  }

  final MessagingRepository _repository;

  /// The encrypted messaging port, or null (no wiring, iOS). Previews and the
  /// vault's `hasLocal` come only from here.
  final EncryptedMessaging? _encrypted;

  /// Whether the encryption access of this device allows touching the port
  /// now (`full` or `manage`; not `hidden` or `unsupported`). Read at each use,
  /// closed over objects, never a `BuildContext`. Null with a port: NOT allowed
  /// (fails closed: a forgotten argument makes no `previews` or `hasLocal` call).
  final bool Function()? _previewsAllowed;
  StreamSubscription<String>? _previewChanges;

  /// Per id, the newest preview request: a slower, older answer for the same
  /// id never overwrites a newer one.
  final Map<String, int> _previewSeq = {};
  int _previewCounter = 0;

  /// The port, when this cubit may use it now.
  EncryptedMessaging? get _port {
    final port = _encrypted;
    if (port == null) return null;
    return (_previewsAllowed?.call() ?? false) ? port : null;
  }

  final DateTime Function() _now;

  /// The folder this cubit shows: INBOX, or REQUESTS for `/messages/requests`.
  final Folder folder;
  final void Function(Object error, StackTrace stack)? onUnexpectedError;

  /// Called with the cached INBOX rows after every successful INBOX refresh
  /// (the Messages badge re-syncs from them). [hasMore] is
  /// true when older pages exist, so the rows are only a lower bound.
  final void Function(List<pb.Conversation> rows, {required bool hasMore})?
  onInboxSynced;

  DateTime? _lastAttempt;
  Timer? _pendingRefresh;
  StreamSubscription<void>? _changes;

  /// A push or resume arrived while a refresh was in flight: the answer may
  /// predate it, so one more refresh follows.
  bool _trailing = false;
  bool _trailingPush = false;

  bool get _isInbox => folder == Folder.FOLDER_INBOX;

  bool _started = false;
  Future<void>? _opening;

  /// Whether [load] ever ran (a hoisted list that was opened once).
  bool get started => _started;

  /// A route opening the list: [load], unless a load is already in flight
  /// (two placements opening in one frame share it). The hoisted cubit
  /// (`ConversationsSession`) is opened by every visit, as a screen-owned one
  /// was on every mount.
  Future<void> open() => _opening ??= load().whenComplete(() {
    _opening = null;
  });

  /// The band B list pane: loads only when nothing ever did, so crossing
  /// 840dp or switching conversations in the split page sends nothing.
  Future<void> ensureLoaded() => _started ? Future<void>.value() : open();

  /// Opens the screen: cache first, then one refresh.
  Future<void> load() async {
    _started = true;
    final ConversationsSnapshot cached;
    try {
      cached = await _repository.cachedConversations(folder);
    } on Object catch (_, stack) {
      // A broken disk must not block the network path.
      onUnexpectedError?.call(StateError('cachedConversations'), stack);
      if (isClosed) return;
      await refresh();
      return;
    }
    if (isClosed) return;
    _apply(cached);
    emit(
      state.copyWith(
        status: cached.conversations.isEmpty
            ? ConversationsStatus.loading
            : ConversationsStatus.ready,
      ),
    );
    await refresh();
  }

  /// Pull-to-refresh and Retry.
  Future<void> refresh() => _refresh();

  /// Resume or a message push: throttled, quiet.
  ///
  /// A call inside the throttle window is not dropped: one refresh is
  /// scheduled for when the window ends, so a push received right after a
  /// refresh still shows up without a pull. (A one-shot timer, not a poll.)
  Future<void> refreshIfStale() async {
    if (isClosed || state.loadingMore) return;
    if (state.refreshing) {
      _trailing = true;
      return;
    }
    if (_repository.rateLimitedFor() != null) return;
    final last = _lastAttempt;
    if (last != null) {
      final since = _now().difference(last);
      if (since < kConversationsRefreshInterval) {
        _pendingRefresh ??= Timer(kConversationsRefreshInterval - since, () {
          _pendingRefresh = null;
          unawaited(refreshIfStale());
        });
        return;
      }
    }
    await _refresh();
  }

  /// An incoming message push: bypasses the 60 s resume throttle and uses a
  /// short [kConversationsPushDebounce] (2 s) so the inbox updates immediately.
  Future<void> refreshOnPush() async {
    if (isClosed || state.loadingMore) return;
    if (state.refreshing) {
      _trailing = true;
      _trailingPush = true;
      return;
    }
    if (_repository.rateLimitedFor() != null) return;
    final last = _lastAttempt;
    if (last != null) {
      final since = _now().difference(last);
      if (since < kConversationsPushDebounce) {
        // Replace any slower 60 s resume timer with the short push debounce.
        _pendingRefresh?.cancel();
        _pendingRefresh = Timer(kConversationsPushDebounce - since, () {
          _pendingRefresh = null;
          unawaited(refreshOnPush());
        });
        return;
      }
    }
    _pendingRefresh?.cancel();
    _pendingRefresh = null;
    await _refresh();
  }

  Future<void> _refresh() async {
    if (isClosed || state.refreshing) return;
    await _refreshNow();
    if (_trailing && !isClosed) {
      final wasPush = _trailingPush;
      _trailing = false;
      _trailingPush = false;
      unawaited(wasPush ? refreshOnPush() : refreshIfStale());
    }
  }

  Future<void> _refreshNow() async {
    final limited = _repository.rateLimitedFor();
    if (limited != null) {
      _failed(limited);
      return;
    }
    _lastAttempt = _now();
    emit(state.copyWith(refreshing: true));
    try {
      final result = await _repository.refreshConversations(folder);
      if (isClosed) return;
      _apply(result.snapshot);
      if (_isInbox) {
        onInboxSynced?.call(
          result.snapshot.conversations,
          hasMore: result.snapshot.hasMore,
        );
      }
      emit(
        state.copyWith(
          status: ConversationsStatus.ready,
          refreshing: false,
          // An INBOX first page or since refresh carries the count; keep the
          // last one otherwise.
          requestCount: _isInbox && result.requestCount != null
              ? result.requestCount
              : state.requestCount,
          error: null,
          notice: null,
          loadMoreFailed: false,
        ),
      );
    } on AppException catch (error, stack) {
      if (isClosed) return;
      if (error is UnknownApiException) onUnexpectedError?.call(error, stack);
      emit(state.copyWith(refreshing: false));
      _failed(error);
    } on Object catch (_, stack) {
      onUnexpectedError?.call(StateError('conversations.load'), stack);
      if (isClosed) return;
      emit(state.copyWith(refreshing: false));
      _failed(const UnknownApiException('Something went wrong.'));
    }
  }

  /// The cache changed under an open list (an accepted or deleted request):
  /// show what is on disk now, the persisted request count included. Nothing
  /// is fetched, and the status, notice and error stay as they are.
  Future<void> _reloadFromCache() async {
    if (isClosed || state.status != ConversationsStatus.ready) return;
    try {
      final cached = await _repository.cachedConversations(folder);
      if (!isClosed) _apply(cached);
    } on Object catch (_, stack) {
      onUnexpectedError?.call(StateError('reloadFromCache'), stack);
    }
  }

  /// The key of each answer being tried: a retry after a failure repeats it.
  final _answerKeys = <String, String>{};

  /// Accepts or deletes the request [conversationId]; the list follows the
  /// cache. Answers what went wrong, or null.
  Future<AppException?> answerRequest(
    String conversationId, {
    required bool accept,
  }) async {
    final answer = '$accept $conversationId';
    final key = _answerKeys[answer] ??= const Uuid().v4();
    try {
      await (accept
          ? _repository.acceptMessageRequest(
              idempotencyKey: key,
              conversationId: conversationId,
            )
          : _repository.deleteConversation(
              idempotencyKey: key,
              conversationId: conversationId,
            ));
      _answerKeys.remove(answer);
      return null;
    } on AppException catch (error, stack) {
      if (error is UnknownApiException) {
        onUnexpectedError?.call(StateError('answerRequest'), stack);
      }
      return error;
    }
  }

  /// Pins, archives or mutes [conversationId] (`inbox_organize`). The list
  /// follows the cache, which changes at once and back on a refusal; answers
  /// what went wrong, or null.
  Future<AppException?> updateChatSettings(
    String conversationId,
    ChatSettingsChange change,
  ) async {
    try {
      await _repository.updateChatSettings(
        idempotencyKey: const Uuid().v4(),
        conversationId: conversationId,
        change: change,
      );
      return null;
    } on AppException catch (error) {
      return error;
    } on Object catch (_, stack) {
      onUnexpectedError?.call(StateError('chatSettings'), stack);
      return const UnknownApiException('Something went wrong.');
    }
  }

  void _failed(AppException error) {
    if (state.hasConversations) {
      emit(state.copyWith(notice: error));
    } else if (state.status == ConversationsStatus.loading ||
        state.status == ConversationsStatus.error) {
      emit(state.copyWith(status: ConversationsStatus.error, error: error));
    } else {
      emit(state.copyWith(notice: error));
    }
  }

  /// The screen calls this when the encryption access of this device may have
  /// changed (the flag turned off or unknown, the vault was removed). When
  /// previews are no longer allowed, readable text and the vault's word leave
  /// memory at once. The screen also stops drawing them while access is lost.
  void accessChanged() {
    if (isClosed || _port != null) return;
    _dropPreviews();
  }

  void _dropPreviews() {
    if (state.previews.isEmpty && state.knownEncrypted.isEmpty) return;
    emit(state.copyWith(previews: const {}, knownEncrypted: const {}));
  }

  /// [onlyNew]: an older page was appended, so only its new rows ask the port.
  void _apply(ConversationsSnapshot snapshot, {bool onlyNew = false}) {
    final port = _port;
    final before = {for (final c in state.conversations) c.id};
    final present = {for (final c in snapshot.conversations) c.id};
    Set<String>? known;
    Map<String, ConversationPreview>? kept;
    if (port == null) {
      // No usable port: nothing readable stays in memory.
      if (state.previews.isNotEmpty) kept = const {};
      if (state.knownEncrypted.isNotEmpty) known = const {};
    } else {
      // A conversation that left the list keeps nothing in memory.
      kept = {
        for (final e in state.previews.entries)
          if (present.contains(e.key)) e.key: e.value,
      };
    }
    if (port != null) {
      // The vault's word, in the SAME emit as the rows: a row the vault knows
      // never shows the server's snippet, not even for one frame.
      try {
        known = {
          for (final c in snapshot.conversations)
            if (port.hasLocal(c.id)) c.id,
        };
      } catch (_, stack) {
        onUnexpectedError?.call(StateError('hasLocal'), stack);
        known = <String>{};
      }
    }
    {
      final loadedIds = {for (final c in snapshot.conversations) c.id};
      _previewSeq.removeWhere((id, _) => !loadedIds.contains(id));
    }
    emit(
      state.copyWith(
        conversations: snapshot.conversations,
        hasMore: snapshot.hasMore,
        // The persisted last known count (INBOX only).
        requestCount: _isInbox && snapshot.requestCount != null
            ? snapshot.requestCount
            : state.requestCount,
        archivedCount: snapshot.archivedCount,
        knownEncrypted: known,
        previews: kept,
      ),
    );
    if (port == null) return;
    final ids = [
      for (final c in snapshot.conversations)
        if (!(onlyNew && before.contains(c.id)) &&
            ((known?.contains(c.id) ?? false) ||
                (c.hasLastMessage() && c.lastMessage.encrypted)))
          c.id,
    ];
    if (ids.isNotEmpty) unawaited(_askPreviews(port, ids));
  }

  /// One `previews` call for [ids] (a page, or one changed row). The answer is
  /// merged per id: an id the port does not answer loses its preview. A failure
  /// leaves what was shown; it is reported as a fixed step, never retried here.
  Future<void> _askPreviews(EncryptedMessaging port, List<String> ids) async {
    final seq = ++_previewCounter;
    for (final id in ids) {
      _previewSeq[id] = seq;
    }
    final Map<String, ConversationPreview> answer;
    try {
      answer = await port.previews(ids);
    } catch (_, stack) {
      if (!isClosed) onUnexpectedError?.call(StateError('previews'), stack);
      return;
    }
    if (isClosed) return;
    // Access lost while the call was in flight: the answer is dropped.
    if (_port == null) {
      _dropPreviews();
      return;
    }
    final loaded = {for (final c in state.conversations) c.id};
    final next = Map<String, ConversationPreview>.of(state.previews);
    var changed = false;
    for (final id in ids) {
      if (_previewSeq[id] != seq || !loaded.contains(id)) continue;
      final preview = answer[id];
      if (preview == null) {
        changed = next.remove(id) != null || changed;
      } else {
        next[id] = preview;
        changed = true;
      }
    }
    if (changed) emit(state.copyWith(previews: next));
  }

  /// The port says the newest row of [id] changed: ask for that one id while
  /// its row is loaded. A late event after close is ignored.
  void _onPreviewChanged(String id) {
    if (isClosed) return;
    final port = _port;
    if (port == null) return;
    final row = state.conversations.where((c) => c.id == id).firstOrNull;
    if (row == null) return;
    if (!state.knownEncrypted.contains(id)) {
      try {
        // The row may have become one the vault knows since it was loaded.
        if (port.hasLocal(id)) {
          emit(state.copyWith(knownEncrypted: {...state.knownEncrypted, id}));
        }
      } catch (_, stack) {
        onUnexpectedError?.call(StateError('hasLocal'), stack);
      }
    }
    // Only a conversation that is encrypted by its row's own marker or that
    // the vault knows has a preview to ask for.
    if (state.knownEncrypted.contains(id) ||
        (row.hasLastMessage() && row.lastMessage.encrypted)) {
      unawaited(_askPreviews(port, [id]));
    }
  }

  /// Prefetch paging (the screen calls it near the end).
  Future<void> loadMore() => _page(retry: false);

  Future<void> retryLoadMore() => _page(retry: true);

  Future<void> _page({required bool retry}) async {
    if (isClosed ||
        state.loadingMore ||
        state.refreshing ||
        state.loadMoreFailed != retry) {
      return;
    }
    if (state.hasMore) await _loadMore();
  }

  Future<void> _loadMore() async {
    emit(state.copyWith(loadingMore: true, loadMoreFailed: false));
    var failed = true;
    try {
      if (_repository.rateLimitedFor() != null) return;
      final snapshot = await _repository.loadOlderConversations(folder);
      if (isClosed) return;
      _apply(snapshot, onlyNew: true);
      failed = false;
    } catch (error, stack) {
      if (!isClosed &&
          (error is! AppException || error is UnknownApiException)) {
        onUnexpectedError?.call(StateError('conversations.loadMore'), stack);
      }
    } finally {
      if (!isClosed) {
        emit(state.copyWith(loadingMore: false, loadMoreFailed: failed));
      }
    }
  }

  /// The viewer blocked, muted, unblocked or unmuted [peerId] somewhere in
  /// the app. Matches what the server answers on the next load, at once:
  /// Requests drops a blocked or muted peer's request; the Inbox keeps the
  /// conversation (so it can still be reported) but it can no longer be
  /// replied to while blocked. Mute does not filter the Inbox.
  void peerRelationshipChanged(
    String peerId, {
    required bool blocking,
    required bool muting,
  }) {
    if (isClosed) return;
    if (folder == Folder.FOLDER_REQUESTS) {
      if (!blocking && !muting) return;
      final kept = [
        for (final c in state.conversations)
          if (c.peer.userId != peerId) c,
      ];
      if (kept.length != state.conversations.length) {
        emit(state.copyWith(conversations: kept));
      }
      return;
    }
    if (!blocking) return;
    var changed = false;
    final next = [
      for (final c in state.conversations)
        if (c.peer.userId == peerId && c.canReply)
          () {
            changed = true;
            return c.deepCopy()..canReply = false;
          }()
        else
          c,
    ];
    if (changed) emit(state.copyWith(conversations: next));
  }

  @override
  Future<void> close() {
    _pendingRefresh?.cancel();
    unawaited(_changes?.cancel());
    unawaited(_previewChanges?.cancel());
    _previewSeq.clear();
    return super.close();
  }
}
