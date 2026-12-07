import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../data/graph_repository.dart';
import 'user_list_state.dart';

/// Pages any of `ListFollowers`/`ListFollowing`/`ListBlockedUsers`/
/// `ListMutedUsers` via a [FetchGraphPage] closure supplied by the caller —
/// one cubit implementation for every graph list screen (followers/
/// following, and Settings → Blocked/Muted accounts), so pagination,
/// loading and error handling are written once.
class UserListCubit extends Cubit<UserListState> {
  UserListCubit({required FetchGraphPage fetchPage, this.pageSize = 20})
    : _fetchPage = fetchPage,
      super(const UserListState());

  final FetchGraphPage _fetchPage;
  final int pageSize;
  bool _loadingMore = false;
  int _generation = 0;

  Future<void> loadFirstPage() async {
    if (isClosed) return;
    final generation = ++_generation;
    _loadingMore = false;
    emit(const UserListState());
    await _load(pageToken: '', append: false, generation: generation);
  }

  Future<void> loadMore() async {
    if (isClosed ||
        _loadingMore ||
        !state.hasMore ||
        state.status == UserListStatus.error) {
      return;
    }
    final generation = _generation;
    _loadingMore = true;
    emit(state.copyWith(status: UserListStatus.loadingMore));
    try {
      await _load(
        pageToken: state.nextPageToken,
        append: true,
        generation: generation,
      );
    } finally {
      if (generation == _generation) {
        _loadingMore = false;
      }
    }
  }

  Future<void> _load({
    required String pageToken,
    required bool append,
    required int generation,
  }) async {
    try {
      final page = await _fetchPage(pageSize: pageSize, pageToken: pageToken);
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: UserListStatus.ready,
          items: append ? [...state.items, ...page.items] : page.items,
          nextPageToken: page.nextPageToken,
          error: null,
        ),
      );
    } on ValidationException catch (e) {
      if (isClosed || generation != _generation) return;
      // An expired or foreign cursor (24 h TTL): start again from page 1
      // instead of showing an error.
      if (append && e.field == 'page_token') {
        await _load(pageToken: '', append: false, generation: generation);
      } else {
        emit(state.copyWith(status: UserListStatus.error, error: e));
      }
    } on RateLimitedException catch (e) {
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(status: UserListStatus.rateLimited, error: e));
    } on AppException catch (e) {
      if (isClosed || generation != _generation) return;
      emit(state.copyWith(status: UserListStatus.error, error: e));
    } on Object {
      if (isClosed || generation != _generation) return;
      emit(
        state.copyWith(
          status: UserListStatus.error,
          error: const UnknownApiException('Something went wrong.'),
        ),
      );
    }
  }

  /// Optimistically removes [userId]'s row (e.g. after Unblock/Unmute).
  /// Returns the removed item and its index so the caller can restore it on
  /// undo/failure via [restoreItem].
  (graph.UserListItem, int)? removeUser(String userId) {
    if (isClosed) return null;
    final index = state.items.indexWhere((item) => item.user.userId == userId);
    if (index == -1) return null;
    final item = state.items[index];
    final items = [...state.items]..removeAt(index);
    emit(state.copyWith(items: items));
    return (item, index);
  }

  /// Puts [item] at the top (a person just added to a List), unless the
  /// list already has them.
  void insertFirst(graph.UserListItem item) {
    if (isClosed) return;
    if (state.items.any((i) => i.user.userId == item.user.userId)) return;
    emit(state.copyWith(items: [item, ...state.items]));
  }

  /// Restores a row removed by [removeUser] (undo, or rollback on failure).
  void restoreItem(graph.UserListItem item, int index) {
    if (isClosed) return;
    final items = [...state.items];
    items.insert(index.clamp(0, items.length), item);
    emit(state.copyWith(items: items));
  }
}
