import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show Listenable, listEquals;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart'
    show NetworkException, NotFoundException, RateLimitedException;
import '../../../../core/vault/secure_vault.dart' show kVaultGroupChatPrefix;
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../data/message_outbox.dart' show OutboxLease;
import '../../domain/e2ee/pipeline/encrypted_messaging.dart' show UnsentDiscard;
import '../../domain/chat_settings.dart';
import '../../domain/message_disclosure.dart';
import '../../domain/message_pins.dart';
import '../../domain/thread_poller.dart';
import '../domain/group_chats.dart';
import '../domain/group_crypto.dart' show GroupOutboxEvent;
import 'group_copy.dart';

/// The groups of the Messages inbox: every loaded `ListGroups` page (most
/// recent activity first) and, for encrypted groups, this device's newest
/// decrypted message (local store only).
class GroupListState {
  const GroupListState({
    this.loading = true,
    this.groups = const [],
    this.previews = const {},
    this.nextPageToken = '',
    this.loadingMore = false,
    this.archivedCount = 0,
    this.error,
  });

  final bool loading;

  /// Pinned groups from further down come with the first page.
  final List<pb.Group> groups;

  /// Archived groups, as the server last said.
  final int archivedCount;

  /// Group id => the local newest message (encrypted groups only).
  final Map<String, GroupLocalPreview> previews;

  /// "" when every page is loaded.
  final String nextPageToken;
  final bool loadingMore;
  final String? error;

  bool get hasMore => nextPageToken.isNotEmpty;

  GroupListState copyWith({
    bool? loading,
    List<pb.Group>? groups,
    Map<String, GroupLocalPreview>? previews,
    String? nextPageToken,
    bool? loadingMore,
    int? archivedCount,
    String? error,
    bool clearError = false,
  }) => GroupListState(
    archivedCount: archivedCount ?? this.archivedCount,
    loading: loading ?? this.loading,
    groups: groups ?? this.groups,
    previews: previews ?? this.previews,
    nextPageToken: nextPageToken ?? this.nextPageToken,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : (error ?? this.error),
  );
}

class GroupListCubit extends Cubit<GroupListState> {
  GroupListCubit(this._chats, {this.archivedOnly = false})
    : super(const GroupListState()) {
    _settings = _chats.settingsChanged.listen(
      (change) => _applySettings(change.$1, change.$2),
    );
  }

  final GroupChats _chats;

  /// The groups of the archive alone.
  final bool archivedOnly;
  late final StreamSubscription<(String, pb.ChatSettings)> _settings;

  void _applySettings(String groupId, pb.ChatSettings settings) {
    final index = state.groups.indexWhere((g) => g.id == groupId);
    if (isClosed || index < 0) return;
    final old = state.groups[index];
    final moved = old.settings.archived == settings.archived
        ? 0
        : (settings.archived ? 1 : -1);
    emit(
      state.copyWith(
        archivedCount: math.max(0, state.archivedCount + moved),
        groups: [...state.groups]
          ..[index] = (old.deepCopy()
            ..settings = settings
            ..callerMuted = settings.muted),
      ),
    );
  }

  @override
  Future<void> close() {
    unawaited(_settings.cancel());
    return super.close();
  }

  int _generation = 0;

  /// Pages in [state]: 1 after [load], one more per [loadMore].
  int _pages = 0;

  /// The first page again (on open, a push, a refresh); later pages load on
  /// scroll ([loadMore]).
  Future<void> load() async {
    final generation = ++_generation;
    emit(state.copyWith(loading: true));
    try {
      final resp = await _chats.listGroups(archivedOnly: archivedOnly);
      if (isClosed || generation != _generation) return;
      final groups = [...resp.groups, ...resp.pinned];
      final previews = await _previews(groups);
      if (isClosed || generation != _generation) return;
      _pages = 1;
      emit(
        GroupListState(
          loading: false,
          groups: groups,
          archivedCount: resp.archivedCount.toInt(),
          previews: previews,
          nextPageToken: resp.nextPageToken,
        ),
      );
    } on Object catch (e) {
      if (isClosed || generation != _generation) return;
      // Nothing loaded in this run: what the device knows, with the error.
      final stored = e is NetworkException && state.groups.isEmpty
          ? await _chats.storedGroups()
          : const <pb.Group>[];
      final previews = await _previews(stored);
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          loading: false,
          error: groupErrorMessage(e),
          groups: stored.isEmpty ? null : stored,
          previews: stored.isEmpty ? null : previews,
        ),
      );
    }
  }

  /// The next page, when there is one and none is loading.
  Future<void> loadMore() async {
    // After a failed page, only a reload (pull, push, re-show) or
    // [retryLoadMore] retries: the viewport fill must not loop on an error.
    if (!state.hasMore ||
        state.loadingMore ||
        state.loading ||
        state.error != null) {
      return;
    }
    final generation = _generation;
    emit(state.copyWith(loadingMore: true));
    try {
      final resp = await _chats.listGroups(
        pageToken: state.nextPageToken,
        archivedOnly: archivedOnly,
      );
      if (isClosed || generation != _generation) return;
      final seen = {for (final g in state.groups) g.id};
      final added = [
        for (final g in resp.groups)
          if (!seen.contains(g.id)) g,
      ];
      final previews = await _previews(added);
      if (isClosed || generation != _generation) return;
      _pages++;
      emit(
        state.copyWith(
          loadingMore: false,
          groups: [...state.groups, ...added],
          previews: {...state.previews, ...previews},
          nextPageToken: resp.nextPageToken,
        ),
      );
    } on Object catch (e) {
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(loadingMore: false, error: groupErrorMessage(e)));
    }
  }

  /// "Couldn't load more. Retry" under the inbox.
  Future<void> retryLoadMore() {
    emit(state.copyWith(clearError: true));
    return loadMore();
  }

  /// The first page again, merged into what is loaded (audit M12). Coming
  /// back to the inbox used [load], which replaced every loaded page with
  /// page 1: the list shrank and the scroll jumped. With one page loaded this
  /// is [load]. A failure keeps the list as it is.
  Future<void> refresh() async {
    if (_pages <= 1 || state.loading) return load();
    final generation = ++_generation;
    try {
      final resp = await _chats.listGroups(archivedOnly: archivedOnly);
      if (isClosed || generation != _generation) return;
      final groups = [...resp.groups, ...resp.pinned];
      final previews = await _previews(groups);
      if (isClosed || generation != _generation) return;
      final fresh = {for (final g in groups) g.id};
      emit(
        state.copyWith(
          loadingMore: false,
          archivedCount: resp.archivedCount.toInt(),
          groups: [
            ...groups,
            // Every pinned group is in the answer: these are not any more.
            for (final g in state.groups)
              if (!fresh.contains(g.id))
                g.settings.pinned ? (g.deepCopy()..settings.pinned = false) : g,
          ],
          previews: {...state.previews, ...previews},
        ),
      );
    } on Object catch (_) {
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(loadingMore: false));
    }
  }

  Future<Map<String, GroupLocalPreview>> _previews(
    List<pb.Group> groups,
  ) async {
    final encrypted = [
      for (final g in groups)
        if (g.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS) g.id,
    ];
    final found = await Future.wait(encrypted.map(_chats.localPreview));
    return {for (final (i, id) in encrypted.indexed) id: ?found[i]};
  }
}

/// One open group thread.
class GroupThreadState {
  const GroupThreadState({
    this.loading = true,
    this.thread,
    this.error,
    this.sending = false,
    this.notice,
    this.loadingOlder = false,
    this.hidden = const {},
    this.pinned = const [],
  });

  /// The pinned messages of an encrypted group, the last pinned first.
  final List<PinnedMessage> pinned;

  /// Deleted for this person only: [thread] still has them, the screen does
  /// not show them.
  final Set<String> hidden;

  final bool loading;
  final GroupThread? thread;

  /// An older page is on its way ([GroupThreadCubit.loadOlder]).
  final bool loadingOlder;

  /// The thread could not be loaded.
  final String? error;
  final bool sending;

  /// A failed action's message, shown once.
  final String? notice;

  GroupThreadState copyWith({
    bool? loading,
    GroupThread? thread,
    String? error,
    bool? sending,
    String? notice,
    bool clearNotice = false,
    bool? loadingOlder,
    Set<String>? hidden,
    List<PinnedMessage>? pinned,
  }) => GroupThreadState(
    pinned: pinned ?? this.pinned,
    hidden: hidden ?? this.hidden,
    loading: loading ?? this.loading,
    thread: thread ?? this.thread,
    error: error,
    sending: sending ?? this.sending,
    notice: clearNotice ? null : (notice ?? this.notice),
    loadingOlder: loadingOlder ?? this.loadingOlder,
  );
}

/// How often the polls of a group this device is behind in (it waits for a
/// welcome, or for a message's key) do a whole sync: several calls each.
const Duration kGroupBehindSyncEvery = Duration(seconds: 20);

/// Pushes for an open group within this window cause one refresh.
const Duration kGroupRefreshCoalesce = Duration(milliseconds: 300);

/// The largest group whose members all tell at once that they read a message.
const int _readAtOnce = 32;

/// Over how long the members of a group of [members] tell that they read a new
/// message: at once up to 32, then an eighth of a second for each.
Duration groupReadSpread(int members) => members <= _readAtOnce
    ? Duration.zero
    : Duration(milliseconds: members * 125);

/// Builds the poller of an open group. [pushed]: whether the server pushes
/// this group's messages to the caller (it is loaded and not muted).
typedef GroupPollerBuilder = ThreadPoller Function(
  Future<PollResult> Function() pull, {
  required bool Function() pushed,
});

class GroupThreadCubit extends Cubit<GroupThreadState> {
  GroupThreadCubit(
    this._chats,
    this.groupId, {
    DateTime Function() now = DateTime.now,
    OutboxLease? drafts,
    GroupPollerBuilder? poller,
  }) : _now = now,
       _drafts = drafts,
       super(const GroupThreadState()) {
    _outbox = _chats.outboxEvents
        .where((e) => e.groupId == groupId)
        .listen(_onOutbox);
    _poller = poller?.call(
      pull,
      pushed: () => state.thread?.group.callerMuted == false,
    );
  }

  /// Looks for news while the thread is on screen, as a one-to-one thread's
  /// does (R4); null: only pushes and the user's own acts refresh.
  late final ThreadPoller? _poller;

  /// The last time a thread that was behind did a whole sync: a poll does not
  /// repeat it before [kGroupBehindSyncEvery].
  DateTime? _lastSync;

  /// Where the unsent text of the field is kept (null: nowhere).
  final OutboxLease? _drafts;
  late final String _draftScope = '$kVaultGroupChatPrefix$groupId';

  String get draft => _drafts?.draftOf(_draftScope) ?? '';
  void saveDraft(String text) =>
      _drafts?.save(_draftScope, draft: text, rows: const []);

  /// Tells that [draft] was read from the vault after this screen opened.
  Listenable? get draftRestored => _drafts?.restored;

  late final StreamSubscription<GroupOutboxEvent> _outbox;

  /// Messages that left the outbox while a [refresh] or [load] ran: its
  /// answer may be from before them.
  final Map<String, GroupThreadItem> _sentMeanwhile = {};
  Future<void> _outboxWork = Future<void>.value();

  void _onOutbox(GroupOutboxEvent event) =>
      _outboxWork = _outboxWork.then((_) => _showOutbox(event));

  Future<void> _showOutbox(GroupOutboxEvent event) async {
    try {
      final sent = event.sent;
      final item = sent == null ? null : await _chats.itemOf(sent);
      final queue = await _chats.queue(groupId);
      if (isClosed) return;
      if (item != null) _sentMeanwhile[item.id] = item;
      final dropped = event.dropped;
      emit(
        state.copyWith(
          thread: state.thread?.withQueue(queue, sent: [?item]),
          notice: dropped == null ? null : groupErrorMessage(dropped),
        ),
      );
      // An edit, a reaction or a timer change: applied to what is shown.
      if (sent != null && sent.controlMessage) await refresh();
    } on Object {
      // The next refresh shows it.
    }
  }

  /// [fresh] with what left the outbox while it was read.
  GroupThread _withSent(GroupThread fresh) =>
      fresh.withQueue(fresh.queue, sent: _sentMeanwhile.values);

  final GroupChats _chats;
  final String groupId;
  final DateTime Function() _now;

  Timer? _pushTimer;

  /// Fires at the soonest disappearing message of the thread and drops what
  /// ran out (the vault's sweeper deletes the text; this keeps the open feed
  /// in step without a read).
  Timer? _expiryTimer;

  /// Fires when what failed for a reason that may pass is due again
  /// ([GroupThread.retryAfter]), so an open thread recovers without a push.
  Timer? _retryTimer;

  @override
  void onChange(Change<GroupThreadState> change) {
    super.onChange(change);
    final next = change.nextState.thread;
    if (!identical(change.currentState.thread, next)) {
      _armExpiry(next);
      if (next != null) unawaited(_readPins(next.group));
      _retryTimer?.cancel();
      final wait = next?.retryAfter;
      _retryTimer = wait == null || isClosed
          ? null
          : Timer(wait, () => unawaited(refresh()));
    }
  }

  /// Read again with every new thread: a pin, or the message it is about, may
  /// have come, changed or gone.
  Future<void> _readPins(pb.Group group) async {
    final pinned = await _chats.pinned(group);
    if (isClosed || listEquals(pinned, state.pinned)) return;
    emit(state.copyWith(pinned: pinned));
  }

  /// Pins [messageId] for everyone, or unpins it.
  Future<bool> pin(String messageId, {required bool pinned}) =>
      _runQueued((g) => _chats.pin(g, messageId, pinned: pinned));

  void _armExpiry(GroupThread? thread) {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    if (thread == null || isClosed) return;
    DateTime? soonest;
    for (final i in [...thread.items, ...thread.originals.values.nonNulls]) {
      final at = i.expiresAt;
      if (at != null && (soonest == null || at.isBefore(soonest))) soonest = at;
    }
    if (soonest == null) return;
    final wait = soonest.difference(_now());
    _expiryTimer = Timer(wait.isNegative ? Duration.zero : wait, _dropExpired);
  }

  void _dropExpired() {
    final thread = state.thread;
    if (thread == null || isClosed) return;
    final now = _now();
    bool over(GroupThreadItem? i) =>
        i?.expiresAt != null && !i!.expiresAt!.isAfter(now);
    if (!thread.items.any(over) && !thread.originals.values.any(over)) {
      _armExpiry(thread);
      return;
    }
    emit(
      state.copyWith(
        thread: thread.withItems(
          [
            for (final i in thread.items)
              if (!over(i)) i,
          ],
          originals: {
            for (final e in thread.originals.entries)
              e.key: over(e.value) ? null : e.value,
          },
        ),
      ),
    );
  }

  bool _refreshing = false;
  bool _refreshAgain = false;
  int _loadGeneration = 0;

  /// A push or sync nudge for this group: one [refresh] after
  /// [kGroupRefreshCoalesce], however many arrive meanwhile.
  void onPush() {
    _pushTimer?.cancel();
    _pushTimer = Timer(kGroupRefreshCoalesce, () {
      final poller = _poller;
      // Not on screen, the poller asks when it is again.
      poller == null ? unawaited(refresh()) : poller.onPush();
    });
  }

  /// Whether the thread is on screen (the app in front, no page over it).
  /// Shown again, it asks at once.
  void setVisible(bool visible) => _poller?.setVisible(visible);

  /// Typing, scrolling, sending: the thread is in use.
  void noteInput() => _poller?.noteInput();

  /// One poll ([ThreadPoller]). A rate limit is thrown on, so that the poller
  /// waits for it; a group this user is no longer in stops it.
  Future<PollResult> pull() async {
    const nothing = PollResult(newMessages: false);
    final thread = state.thread;
    if (isClosed || _refreshing) return nothing;
    final last = _lastSync;
    if (thread != null &&
        !thread.settled &&
        last != null &&
        _now().difference(last).abs() < kGroupBehindSyncEvery) {
      return nothing;
    }
    try {
      return PollResult(newMessages: await _refreshOnce());
    } on RateLimitedException {
      rethrow;
    } on NotFoundException {
      _poller?.stop();
      return nothing;
    } on Object {
      return nothing; // offline or refused: the next poll tries again
    }
  }

  /// Applies what changed since the thread was read ([GroupChats.refresh]):
  /// no reopen, no full page. Falls back to [load] when the delta can't be
  /// used. One at a time; a call meanwhile runs once more after it. Marks
  /// the group read when someone else's message arrived.
  Future<void> refresh() async {
    try {
      await _refreshOnce();
    } on Object {
      // Offline or refused: the next push, poll, send or open tries again.
    }
  }

  /// Whether someone else's message arrived.
  Future<bool> _refreshOnce() async {
    final thread = state.thread;
    if (thread == null) {
      await load();
      return false;
    }
    if (_refreshing) {
      _refreshAgain = true;
      return false;
    }
    _refreshing = true;
    if (!thread.settled) _lastSync = _now();
    _sentMeanwhile.clear();
    try {
      final next = await _chats.refresh(thread);
      if (isClosed || identical(next, thread)) return false;
      if (next == null) return await _read();
      _loadGeneration++;
      final arrived = _arrived(thread, next);
      emit(
        state.copyWith(thread: keepOlderPages(state.thread, _withSent(next))),
      );
      if (arrived) await _markRead(next.group);
      return arrived;
    } finally {
      _refreshing = false;
      if (_refreshAgain && !isClosed) {
        _refreshAgain = false;
        unawaited(refresh());
      }
    }
  }

  @override
  Future<void> close() {
    _pushTimer?.cancel();
    _expiryTimer?.cancel();
    _retryTimer?.cancel();
    if (_readTimer case final waiting?) {
      waiting.cancel();
      unawaited(_tellRead());
    }
    unawaited(_outbox.cancel());
    _poller?.dispose();
    return super.close();
  }

  /// Opens the thread: what this device holds of it is shown at once (R6),
  /// then what changed since is read. The poller runs from here on.
  Future<void> load() async {
    if (state.thread == null) {
      final gen = ++_loadGeneration;
      if (!state.loading) emit(state.copyWith(loading: true));
      final hidden = await _hidden();
      final stored = await _stored();
      if (isClosed || gen != _loadGeneration) return;
      if (hidden.isNotEmpty) emit(state.copyWith(hidden: hidden));
      if (stored != null) {
        emit(state.copyWith(loading: false, thread: stored));
      }
    }
    _poller?.start();
    await _open();
  }

  Future<Set<String>> _hidden() async {
    try {
      return await _chats.hiddenMessages(groupId);
    } on Object {
      return const {};
    }
  }

  /// "Delete for me" of [messageId]: gone here at once, on this device only.
  Future<bool> deleteForMe(String messageId) async {
    final group = state.thread?.group;
    if (group == null) return false;
    try {
      await _chats.deleteForMe(group, messageId);
      if (isClosed) return true;
      emit(state.copyWith(hidden: {...state.hidden, messageId}));
      return true;
    } on Object catch (e) {
      if (!isClosed) emit(state.copyWith(notice: groupErrorMessage(e)));
      return false;
    }
  }

  Future<GroupThread?> _stored() async {
    try {
      return await _chats.openStored(groupId);
    } on Object {
      return null; // the vault closed: the server is asked
    }
  }

  Future<void> _open() async {
    try {
      await _read();
    } on Object catch (e) {
      // With something on screen the next poll or push tries again.
      if (isClosed || state.thread != null) return;
      emit(state.copyWith(loading: false, error: groupErrorMessage(e)));
    }
  }

  /// Reads the thread anew. Whether someone else's message arrived.
  Future<bool> _read() async {
    final gen = ++_loadGeneration;
    _sentMeanwhile.clear();
    _lastSync = _now();
    final GroupThread fresh;
    try {
      fresh = await _chats.open(groupId, after: state.thread);
    } on Object {
      if (isClosed || gen != _loadGeneration) return false;
      rethrow;
    }
    if (isClosed || gen != _loadGeneration) return false;
    final before = state.thread;
    final thread = keepOlderPages(before, _withSent(fresh));
    emit(state.copyWith(loading: false, thread: thread));
    if (thread.group.unreadCount > 0) await _markRead(thread.group);
    return before != null && _arrived(before, thread);
  }

  Timer? _readTimer;

  /// Tells the server that the thread was read. In a large group not at once:
  /// everyone who has it open reads a message at the same moment, and each
  /// writes to the same record of the group.
  Future<void> _markRead(pb.Group group) async {
    final spread = groupReadSpread(group.members.length);
    if (spread == Duration.zero) return _tellRead();
    _readTimer ??= Timer(spread * _random.nextDouble(), () {
      _readTimer = null;
      unawaited(_tellRead());
    });
  }

  Future<void> _tellRead() =>
      _chats.markRead(groupId).catchError((Object _) {});

  static final math.Random _random = math.Random();

  static bool _arrived(GroupThread before, GroupThread after) {
    final had = {for (final i in before.items) i.id};
    return after.items.any(
      (i) => !had.contains(i.id) && !i.mine && i.kind != GroupItemKind.system,
    );
  }

  /// The next older page, when there is one and none is loading. A failure
  /// is quiet: scrolling up again retries.
  Future<void> loadOlder() async {
    final thread = state.thread;
    if (thread == null ||
        thread.nextPageToken.isEmpty ||
        state.loadingOlder ||
        state.loading) {
      return;
    }
    emit(state.copyWith(loadingOlder: true));
    try {
      final page = await _chats.older(
        thread.group,
        thread.nextPageToken,
        source: thread.source,
      );
      if (isClosed) return;
      final current = state.thread ?? thread;
      final have = {for (final i in current.items) i.id};
      emit(
        state.copyWith(
          loadingOlder: false,
          thread: current.withItems(
            [
              for (final i in page.items)
                if (!have.contains(i.id)) i,
              ...current.items,
            ],
            nextPageToken: page.nextPageToken,
            originals: {...current.originals, ...page.originals},
          ),
        ),
      );
    } on Object {
      if (isClosed) return;
      emit(state.copyWith(loadingOlder: false));
    }
  }

  /// As [_run], for an [action] that answers whether it only stored something
  /// to go out: the outbox then tells the rest, and nothing is read again.
  Future<bool> _runQueued(Future<bool> Function(pb.Group group) action) async {
    var queued = false;
    return _run(
      (g) async => queued = await action(g),
      refreshAfter: () => !queued,
    );
  }

  Future<bool> _run(
    Future<void> Function(pb.Group group) action, {
    bool Function()? refreshAfter,
  }) async {
    final group = state.thread?.group;
    if (group == null || state.sending) return false;
    // A photo sent from a page that was left meanwhile still goes on the
    // group: only what the page shows is over.
    if (!isClosed) {
      noteInput();
      emit(state.copyWith(sending: true, clearNotice: true));
    }
    try {
      await action(group);
      if (isClosed) return true;
      emit(state.copyWith(sending: false));
      if (refreshAfter?.call() ?? true) await refresh();
      return true;
    } on Object catch (e) {
      if (isClosed) return false;
      emit(state.copyWith(sending: false, notice: groupErrorMessage(e)));
      return false;
    }
  }

  Future<bool> send(String text, {String replyTo = ''}) =>
      _runQueued((g) => _chats.send(g, text, replyTo: replyTo));

  Future<bool> edit(String messageId, String text) =>
      _runQueued((g) => _chats.edit(g, messageId, text));

  /// "Not sent. Tap to retry" on a message of the outbox.
  Future<void> retryQueued(String localId) =>
      _outboxCall(() => _chats.retryQueued(groupId, localId));

  /// What became of it, or null when that failed (a notice says why).
  Future<UnsentDiscard?> discardQueued(String localId) =>
      _outboxCall(() => _chats.discardQueued(groupId, localId));

  Future<void> deleteUnreadable(String handle) =>
      _outboxCall(() => _chats.deleteUnreadable(groupId, handle));

  Future<T?> _outboxCall<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on Object catch (e) {
      if (!isClosed) emit(state.copyWith(notice: groupErrorMessage(e)));
      return null;
    }
  }

  /// Sets or takes back the caller's reaction (no busy state: a reaction
  /// never blocks the composer). False when it failed (a notice says why).
  Future<bool> react(
    String messageId,
    String emoji, {
    bool remove = false,
  }) async {
    final group = state.thread?.group;
    if (group == null) return false;
    try {
      final queued = await _chats.react(
        group,
        messageId,
        emoji,
        remove: remove,
      );
      if (isClosed || queued) return true;
      await refresh();
      return true;
    } on Object catch (e) {
      if (isClosed) return false;
      emit(state.copyWith(notice: groupErrorMessage(e)));
      return false;
    }
  }

  Future<bool> unsend(String messageId) =>
      _run((g) => _chats.unsend(g, messageId));

  /// The bytes a report of [messageId] discloses (encrypted groups), or
  /// null; see [GroupChats.reportPayload]. Never kept in the state.
  Future<MessageDisclosure?> reportPayload(String messageId) async {
    final group = state.thread?.group;
    if (group == null) return null;
    return _chats.reportPayload(group, messageId);
  }

  Future<bool> rename(String name) => _run((g) async => _chats.rename(g, name));

  Future<bool> addMembers(List<String> userIds) =>
      _run((g) async => _chats.addMembers(g, userIds));

  Future<bool> removeMember(String userId) =>
      _run((g) async => _chats.removeMember(g, userId));

  Future<bool> setAdmin(String userId, {required bool admin}) =>
      _run((g) async => _chats.setAdmin(g, userId, admin: admin));

  /// Changes a setting and shows the group the server answered at once (a
  /// mute writes no line, so a refresh would not fetch the group).
  Future<bool> updateSettings({
    String? description,
    bool? infoAdminsOnly,
    bool? muted,
    String? beaconId,
    String? avatarMediaId,
  }) => _run((g) async {
    final updated = await _chats.updateSettings(
      g,
      description: description,
      infoAdminsOnly: infoAdminsOnly,
      muted: muted,
      beaconId: beaconId,
      avatarMediaId: avatarMediaId,
    );
    final thread = state.thread;
    if (!isClosed && thread != null && thread.group.id == updated.id) {
      emit(state.copyWith(thread: thread.withGroup(updated)));
    }
  });

  /// Mutes or unmutes the group for this person (`inbox_organize`).
  Future<bool> updateChatSettings(ChatSettingsChange change) => _run((g) async {
    final settings = await _chats.updateChatSettings(g, change);
    final thread = state.thread;
    if (isClosed || thread == null || thread.group.id != g.id) return;
    emit(
      state.copyWith(
        thread: thread.withGroup(
          thread.group.deepCopy()
            ..settings = settings
            ..callerMuted = settings.muted,
        ),
      ),
    );
  });

  /// The group's disappearing-messages timer on this device.
  Future<int> disappearingTimer() async {
    final group = state.thread?.group;
    if (group == null) return 0;
    try {
      return await _chats.disappearingTimer(group);
    } on Object {
      return 0;
    }
  }

  Future<bool> setDisappearingTimer(int ttlSeconds) =>
      _runQueued((g) => _chats.setDisappearingTimer(g, ttlSeconds));

  /// An admin's reset of a stopped group's encryption.
  Future<bool> resetEncryption() => _run(_chats.resetEncryption);

  Future<bool> leave(String ownUserId) => _run((g) async {
    await _chats.leave(g, ownUserId: ownUserId);
    _drafts?.drop(_draftScope);
  });

  void clearNotice() {
    if (isClosed) return;
    emit(state.copyWith(clearNotice: true));
  }
}

/// [fresh] (the newest page again) with the older pages [previous] had
/// loaded kept below it, so a refresh after a send or a push does not drop
/// what the person scrolled back to. Nothing is kept of a page that was only
/// [GroupThread.stored], or that [fresh] does not reach: messages between the
/// two would be missing without a trace. Pure, for tests.
GroupThread keepOlderPages(GroupThread? previous, GroupThread fresh) {
  if (previous == null ||
      previous.stored ||
      previous.items.isEmpty ||
      fresh.items.isEmpty) {
    return fresh;
  }
  final freshIds = {for (final i in fresh.items) i.id};
  if (!previous.items.any((i) => freshIds.contains(i.id))) return fresh;
  final oldest = fresh.items.first.message.createdAt.toDateTime();
  final kept = [
    for (final i in previous.items)
      if (!freshIds.contains(i.id) &&
          i.message.createdAt.toDateTime().isBefore(oldest))
        i,
  ];
  if (kept.isEmpty) return fresh;
  return fresh.withItems(
    [...kept, ...fresh.items],
    nextPageToken: previous.nextPageToken,
    originals: {...previous.originals, ...fresh.originals},
  );
}
