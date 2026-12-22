import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../domain/message_disclosure.dart';
import '../domain/group_chats.dart';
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
    this.error,
  });

  final bool loading;
  final List<pb.Group> groups;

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
    String? error,
    bool clearError = false,
  }) => GroupListState(
    loading: loading ?? this.loading,
    groups: groups ?? this.groups,
    previews: previews ?? this.previews,
    nextPageToken: nextPageToken ?? this.nextPageToken,
    loadingMore: loadingMore ?? this.loadingMore,
    error: clearError ? null : (error ?? this.error),
  );
}

class GroupListCubit extends Cubit<GroupListState> {
  GroupListCubit(this._chats) : super(const GroupListState());

  final GroupChats _chats;
  int _generation = 0;

  /// Pages in [state]: 1 after [load], one more per [loadMore].
  int _pages = 0;

  /// The first page again (on open, a push, a refresh); later pages load on
  /// scroll ([loadMore]).
  Future<void> load() async {
    final generation = ++_generation;
    emit(state.copyWith(loading: true));
    try {
      final resp = await _chats.listGroups();
      if (isClosed || generation != _generation) return;
      final previews = await _previews(resp.groups);
      if (isClosed || generation != _generation) return;
      _pages = 1;
      emit(
        GroupListState(
          loading: false,
          groups: resp.groups,
          previews: previews,
          nextPageToken: resp.nextPageToken,
        ),
      );
    } on Object catch (e) {
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(loading: false, error: groupErrorMessage(e)));
    }
  }

  /// The next page, when there is one and none is loading.
  Future<void> loadMore() async {
    // After a failed page, only a reload (pull, push, re-show) retries: the
    // viewport fill must not loop on an error.
    if (!state.hasMore ||
        state.loadingMore ||
        state.loading ||
        state.error != null) {
      return;
    }
    final generation = _generation;
    emit(state.copyWith(loadingMore: true));
    try {
      final resp = await _chats.listGroups(pageToken: state.nextPageToken);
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

  /// The first page again, merged into what is loaded (audit M12). Coming
  /// back to the inbox used [load], which replaced every loaded page with
  /// page 1: the list shrank and the scroll jumped. With one page loaded this
  /// is [load]. A failure keeps the list as it is.
  Future<void> refresh() async {
    if (_pages <= 1 || state.loading) return load();
    final generation = ++_generation;
    try {
      final resp = await _chats.listGroups();
      if (isClosed || generation != _generation) return;
      final previews = await _previews(resp.groups);
      if (isClosed || generation != _generation) return;
      final fresh = {for (final g in resp.groups) g.id};
      emit(
        state.copyWith(
          loadingMore: false,
          groups: [
            ...resp.groups,
            for (final g in state.groups)
              if (!fresh.contains(g.id)) g,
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
    final out = <String, GroupLocalPreview>{};
    for (final g in groups) {
      if (g.encryption != GroupEncryption.GROUP_ENCRYPTION_MLS) continue;
      final p = await _chats.localPreview(g.id);
      if (p != null) out[g.id] = p;
    }
    return out;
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
  });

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
  }) => GroupThreadState(
    loading: loading ?? this.loading,
    thread: thread ?? this.thread,
    error: error,
    sending: sending ?? this.sending,
    notice: clearNotice ? null : (notice ?? this.notice),
    loadingOlder: loadingOlder ?? this.loadingOlder,
  );
}

/// Pushes for an open group within this window cause one refresh.
const Duration kGroupRefreshCoalesce = Duration(milliseconds: 300);

class GroupThreadCubit extends Cubit<GroupThreadState> {
  GroupThreadCubit(
    this._chats,
    this.groupId, {
    DateTime Function() now = DateTime.now,
  }) : _now = now,
       super(const GroupThreadState());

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
      _retryTimer?.cancel();
      final wait = next?.retryAfter;
      _retryTimer = wait == null || isClosed
          ? null
          : Timer(wait, () => unawaited(refresh()));
    }
  }

  void _armExpiry(GroupThread? thread) {
    _expiryTimer?.cancel();
    _expiryTimer = null;
    if (thread == null || isClosed) return;
    DateTime? soonest;
    for (final i in thread.items) {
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
    final kept = [
      for (final i in thread.items)
        if (i.expiresAt == null || i.expiresAt!.isAfter(now)) i,
    ];
    if (kept.length == thread.items.length) {
      _armExpiry(thread);
      return;
    }
    emit(state.copyWith(thread: thread.withItems(kept)));
  }

  bool _refreshing = false;
  bool _refreshAgain = false;
  int _loadGeneration = 0;

  /// A push or sync nudge for this group: one [refresh] after
  /// [kGroupRefreshCoalesce], however many arrive meanwhile.
  void onPush() {
    _pushTimer?.cancel();
    _pushTimer = Timer(kGroupRefreshCoalesce, () => unawaited(refresh()));
  }

  /// Applies what changed since the thread was read ([GroupChats.refresh]):
  /// no reopen, no full page. Falls back to [load] when the delta can't be
  /// used. One at a time; a call meanwhile runs once more after it. Marks
  /// the group read when someone else's message arrived.
  Future<void> refresh() async {
    final thread = state.thread;
    if (thread == null) return load();
    if (_refreshing) {
      _refreshAgain = true;
      return;
    }
    _refreshing = true;
    try {
      final next = await _chats.refresh(thread);
      if (isClosed) return;
      if (next == null) {
        await load();
        return;
      }
      _loadGeneration++;
      final had = {for (final i in thread.items) i.id};
      final arrived = next.items.any(
        (i) => !had.contains(i.id) && !i.mine && i.kind != GroupItemKind.system,
      );
      emit(state.copyWith(thread: keepOlderPages(state.thread, next)));
      if (arrived) await _chats.markRead(groupId).catchError((Object _) {});
    } on Object {
      // Offline or refused: the next push, send or open tries again.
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
    return super.close();
  }

  Future<void> load() async {
    final gen = ++_loadGeneration;
    try {
      final fresh = await _chats.open(groupId);
      if (isClosed || gen != _loadGeneration) return;
      final thread = keepOlderPages(state.thread, fresh);
      emit(state.copyWith(loading: false, thread: thread));
      if (thread.group.unreadCount > 0) {
        await _chats.markRead(groupId).catchError((Object _) {});
      }
    } on Object catch (e) {
      if (isClosed || gen != _loadGeneration) return;
      emit(state.copyWith(loading: false, error: groupErrorMessage(e)));
    }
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
      final page = await _chats.older(thread.group, thread.nextPageToken);
      if (isClosed) return;
      final current = state.thread ?? thread;
      final have = {for (final i in current.items) i.id};
      emit(
        state.copyWith(
          loadingOlder: false,
          thread: current.withItems([
            for (final i in page.items)
              if (!have.contains(i.id)) i,
            ...current.items,
          ], nextPageToken: page.nextPageToken),
        ),
      );
    } on Object {
      if (isClosed) return;
      emit(state.copyWith(loadingOlder: false));
    }
  }

  Future<bool> _run(Future<void> Function(pb.Group group) action) async {
    final group = state.thread?.group;
    if (group == null || state.sending) return false;
    emit(state.copyWith(sending: true, clearNotice: true));
    try {
      await action(group);
      if (isClosed) return true;
      emit(state.copyWith(sending: false));
      await refresh();
      return true;
    } on Object catch (e) {
      if (isClosed) return false;
      emit(state.copyWith(sending: false, notice: groupErrorMessage(e)));
      return false;
    }
  }

  Future<bool> send(String text, {String replyTo = ''}) =>
      _run((g) => _chats.send(g, text, replyTo: replyTo));

  /// Sends the uploaded photo [media] with [caption] (encrypted groups only).
  Future<bool> sendPhoto(
    pb.MessageMedia media, {
    String caption = '',
    String replyTo = '',
  }) => _run((g) => _chats.send(g, caption, replyTo: replyTo, media: media));

  Future<bool> edit(String messageId, String text) =>
      _run((g) => _chats.edit(g, messageId, text));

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
      await _chats.react(group, messageId, emoji, remove: remove);
      if (isClosed) return true;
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
  }) => _run((g) async {
    final updated = await _chats.updateSettings(
      g,
      description: description,
      infoAdminsOnly: infoAdminsOnly,
      muted: muted,
    );
    final thread = state.thread;
    if (!isClosed && thread != null && thread.group.id == updated.id) {
      emit(state.copyWith(thread: thread.withGroup(updated)));
    }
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
      _run((g) => _chats.setDisappearingTimer(g, ttlSeconds));

  /// An admin's reset of a stopped group's encryption.
  Future<bool> resetEncryption() => _run(_chats.resetEncryption);

  Future<bool> leave(String ownUserId) =>
      _run((g) => _chats.leave(g, ownUserId: ownUserId));

  void clearNotice() {
    if (isClosed) return;
    emit(state.copyWith(clearNotice: true));
  }
}

/// [fresh] (the newest page again) with the older pages [previous] had
/// loaded kept below it, so a refresh after a send or a push does not drop
/// what the person scrolled back to. Pure, for tests.
GroupThread keepOlderPages(GroupThread? previous, GroupThread fresh) {
  if (previous == null || previous.items.isEmpty || fresh.items.isEmpty) {
    return fresh;
  }
  final freshIds = {for (final i in fresh.items) i.id};
  final oldest = fresh.items.first.message.createdAt.toDateTime();
  final kept = [
    for (final i in previous.items)
      if (!freshIds.contains(i.id) &&
          i.message.createdAt.toDateTime().isBefore(oldest))
        i,
  ];
  if (kept.isEmpty) return fresh;
  return fresh.withItems([
    ...kept,
    ...fresh.items,
  ], nextPageToken: previous.nextPageToken);
}
