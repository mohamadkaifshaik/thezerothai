import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../domain/group_chats.dart';
import 'group_copy.dart';

/// The groups list of the Messages screen.
class GroupListState {
  const GroupListState({
    this.loading = true,
    this.groups = const [],
    this.error,
  });

  final bool loading;
  final List<pb.Group> groups;
  final String? error;
}

class GroupListCubit extends Cubit<GroupListState> {
  GroupListCubit(this._chats) : super(const GroupListState());

  final GroupChats _chats;

  Future<void> load() async {
    emit(GroupListState(groups: state.groups));
    try {
      final resp = await _chats.listGroups();
      if (isClosed) return;
      emit(GroupListState(loading: false, groups: resp.groups));
    } on Object catch (e) {
      if (isClosed) return;
      emit(
        GroupListState(
          loading: false,
          groups: state.groups,
          error: groupErrorMessage(e),
        ),
      );
    }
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
  });

  final bool loading;
  final GroupThread? thread;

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
  }) => GroupThreadState(
    loading: loading ?? this.loading,
    thread: thread ?? this.thread,
    error: error,
    sending: sending ?? this.sending,
    notice: clearNotice ? null : (notice ?? this.notice),
  );
}

class GroupThreadCubit extends Cubit<GroupThreadState> {
  GroupThreadCubit(this._chats, this.groupId) : super(const GroupThreadState());

  final GroupChats _chats;
  final String groupId;

  Future<void> load() async {
    try {
      final thread = await _chats.open(groupId);
      if (isClosed) return;
      emit(state.copyWith(loading: false, thread: thread));
      if (thread.group.unreadCount > 0) {
        await _chats.markRead(groupId).catchError((Object _) {});
      }
    } on Object catch (e) {
      if (isClosed) return;
      emit(state.copyWith(loading: false, error: groupErrorMessage(e)));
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
      await load();
      return true;
    } on Object catch (e) {
      if (isClosed) return false;
      emit(state.copyWith(sending: false, notice: groupErrorMessage(e)));
      return false;
    }
  }

  Future<bool> send(String text, {String replyTo = ''}) =>
      _run((g) => _chats.send(g, text, replyTo: replyTo));

  Future<bool> edit(String messageId, String text) =>
      _run((g) => _chats.edit(g, messageId, text));

  Future<bool> unsend(String messageId) =>
      _run((g) => _chats.unsend(g, messageId));

  Future<bool> rename(String name) => _run((g) async => _chats.rename(g, name));

  Future<bool> addMembers(List<String> userIds) =>
      _run((g) async => _chats.addMembers(g, userIds));

  Future<bool> removeMember(String userId) =>
      _run((g) async => _chats.removeMember(g, userId));

  Future<bool> setAdmin(String userId, {required bool admin}) =>
      _run((g) async => _chats.setAdmin(g, userId, admin: admin));

  Future<bool> leave(String ownUserId) =>
      _run((g) => _chats.leave(g, ownUserId: ownUserId));

  void clearNotice() => emit(state.copyWith(clearNotice: true));
}
