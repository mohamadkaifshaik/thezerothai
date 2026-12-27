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

  /// How many pages in a row may come back with no visible row before the
  /// cubit stops following `next_page_token` on its own. The server drops
  /// rows it may not show (blocks, inactive accounts), so a page can be empty
  /// while more exist; following a few keeps the list from looking empty, and
  /// the cap keeps one open from costing unbounded reads.
  static const maxEmptyPagesInARow = 3;

  Future<void> loadFirstPage() async {
    if (isClosed) return;
    final generation = ++_generation;
    _loadingMore = false;
    emit(const UserListState());
    await _load(pageToken: '', append: false, generation: generation);
    await _skipEmptyPages(generation);
  }

  /// Pull-to-refresh: fetches page 1 again while the loaded rows stay on
  /// screen (the refresh indicator shows the wait, not a skeleton). On
  /// success the new page replaces them; on failure they stay and the error
  /// shows at the end of the list, or full-screen when there were none.
  Future<void> refresh() async {
    if (isClosed) return;
    if (state.items.isEmpty && state.status != UserListStatus.ready) {
      return loadFirstPage();
    }
    final generation = ++_generation;
    _loadingMore = false;
    emit(state.copyWith(loadMoreError: null));
    await _load(pageToken: '', append: false, generation: generation);
    await _skipEmptyPages(generation);
  }

  Future<void> loadMore() async {
    if (isClosed ||
        _loadingMore ||
        !state.hasMore ||
        state.status == UserListStatus.error ||
        state.status == UserListStatus.rateLimited ||
        // Never auto-retry a failed page: only [retryLoadMore] does.
        state.loadMoreError != null) {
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
      await _skipEmptyPages(generation);
    } finally {
      if (generation == _generation) {
        _loadingMore = false;
      }
    }
  }

  /// Retries the page that failed to load at the end of the list (the inline
  /// retry). The loaded rows stay; nothing is refetched.
  Future<void> retryLoadMore() async {
    if (isClosed || state.loadMoreError == null) return;
    emit(state.copyWith(loadMoreError: null));
    await loadMore();
  }

  /// Follows the token past pages that came back with no visible row, at most
  /// [maxEmptyPagesInARow] in a row (the call that just ran counts as one).
  Future<void> _skipEmptyPages(int generation) async {
    var emptyInARow = _lastPageWasEmpty ? 1 : 0;
    while (!isClosed &&
        generation == _generation &&
        _lastPageWasEmpty &&
        emptyInARow < maxEmptyPagesInARow &&
        state.hasMore &&
        state.loadMoreError == null &&
        state.status == UserListStatus.ready) {
      emit(state.copyWith(status: UserListStatus.loadingMore));
      await _load(
        pageToken: state.nextPageToken,
        append: true,
        generation: generation,
      );
      emptyInARow++;
    }
  }

  bool _lastPageWasEmpty = false;

  Future<void> _load({
    required String pageToken,
    required bool append,
    required int generation,
  }) async {
    try {
      final page = await _fetchPage(pageSize: pageSize, pageToken: pageToken);
      if (isClosed || generation != _generation) return;
      _lastPageWasEmpty = page.items.isEmpty;
      emit(
        state.copyWith(
          status: UserListStatus.ready,
          items: append ? [...state.items, ...page.items] : page.items,
          nextPageToken: page.nextPageToken,
          error: null,
          loadMoreError: null,
        ),
      );
    } on ValidationException catch (e) {
      if (isClosed || generation != _generation) return;
      // An expired or foreign cursor (24 h TTL): start again from page 1
      // instead of showing an error.
      if (append && e.field == 'page_token') {
        await _load(pageToken: '', append: false, generation: generation);
      } else {
        _fail(e, append: append);
      }
    } on RateLimitedException catch (e) {
      if (isClosed || generation != _generation) return;
      _fail(e, append: append, rateLimited: true);
    } on AppException catch (e) {
      if (isClosed || generation != _generation) return;
      _fail(e, append: append);
    } on Object {
      if (isClosed || generation != _generation) return;
      _fail(const UnknownApiException('Something went wrong.'), append: append);
    }
  }

  /// A failed first page replaces the list with an error; a failed later page
  /// keeps every loaded row and records [UserListState.loadMoreError].
  void _fail(AppException e, {required bool append, bool rateLimited = false}) {
    _lastPageWasEmpty = false;
    if (state.items.isNotEmpty && state.status != UserListStatus.loading) {
      emit(state.copyWith(status: UserListStatus.ready, loadMoreError: e));
      return;
    }
    emit(
      state.copyWith(
        status: rateLimited ? UserListStatus.rateLimited : UserListStatus.error,
        error: e,
      ),
    );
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

  /// Restores a row removed by [removeUser] (undo, or rollback on failure),
  /// unless a load brought it back meanwhile.
  void restoreItem(graph.UserListItem item, int index) {
    if (isClosed) return;
    if (state.items.any((i) => i.user.userId == item.user.userId)) return;
    final items = [...state.items];
    items.insert(index.clamp(0, items.length), item);
    emit(state.copyWith(items: items));
  }
}
