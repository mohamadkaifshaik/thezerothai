import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../data/communities_repository.dart';

enum PendingPostsStatus { loading, ready, loadingMore, error }

@immutable
class PendingPostsState {
  const PendingPostsState({
    this.status = PendingPostsStatus.loading,
    this.posts = const <pb.PendingCommunityPost>[],
    this.nextPageToken = '',
    this.busy = const <String>{},
    this.error,
    this.loadMoreFailed = false,
  });

  final PendingPostsStatus status;

  /// The waiting posts, oldest first (the server's order).
  final List<pb.PendingCommunityPost> posts;
  final String nextPageToken;

  /// The post ids whose Approve or Decline is in flight.
  final Set<String> busy;

  /// The failure of the first page (shown with Retry).
  final AppException? error;

  /// A later page failed: the rows stay, the footer offers Retry.
  final bool loadMoreFailed;

  bool get hasMore => nextPageToken.isNotEmpty;

  PendingPostsState copyWith({
    PendingPostsStatus? status,
    List<pb.PendingCommunityPost>? posts,
    String? nextPageToken,
    Set<String>? busy,
    AppException? error,
    bool? loadMoreFailed,
  }) => PendingPostsState(
    status: status ?? this.status,
    posts: posts ?? this.posts,
    nextPageToken: nextPageToken ?? this.nextPageToken,
    busy: busy ?? this.busy,
    error: error ?? this.error,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
  );
}

/// The posts waiting for approval in one community, for its owner and
/// moderators: 1 `ListPendingCommunityPosts` per page (oldest first), one load
/// at a time. Approve and Decline are one `DecideCommunityPost` each (one
/// idempotency key per action and post, reused on retry); the row leaves the
/// list on success. The server answers a post that no longer waits as
/// success, so a post another moderator decided also just leaves.
class CommunityPendingPostsCubit extends Cubit<PendingPostsState> {
  CommunityPendingPostsCubit({
    required this.communityId,
    required CommunitiesRepository communities,
    this.pageSize = 20,
  }) : _communities = communities,
       super(const PendingPostsState());

  static const _uuid = Uuid();

  final String communityId;
  final int pageSize;
  final CommunitiesRepository _communities;
  final Map<String, String> _keys = {};
  bool _loading = false;

  Future<PendingPostsPage> _fetch(String token) =>
      _communities.listPendingPosts(
        communityId: communityId,
        pageSize: pageSize,
        pageToken: token,
      );

  /// The first page (also pull to refresh).
  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    if (state.posts.isEmpty) {
      emit(state.copyWith(status: PendingPostsStatus.loading));
    }
    try {
      final page = await _fetch('');
      if (isClosed) return;
      emit(
        PendingPostsState(
          status: PendingPostsStatus.ready,
          posts: page.posts,
          nextPageToken: page.nextPageToken,
          busy: state.busy,
        ),
      );
    } on AppException catch (error) {
      if (isClosed) return;
      // A refresh that fails keeps the rows it has.
      if (state.posts.isEmpty) {
        emit(state.copyWith(status: PendingPostsStatus.error, error: error));
      }
    } finally {
      _loading = false;
    }
  }

  Future<void> loadMore() async {
    if (_loading || !state.hasMore) return;
    _loading = true;
    emit(
      state.copyWith(
        status: PendingPostsStatus.loadingMore,
        loadMoreFailed: false,
      ),
    );
    try {
      final page = await _fetch(state.nextPageToken);
      if (isClosed) return;
      final seen = {for (final p in state.posts) p.postId};
      emit(
        state.copyWith(
          status: PendingPostsStatus.ready,
          posts: [
            ...state.posts,
            for (final p in page.posts)
              if (!seen.contains(p.postId)) p,
          ],
          nextPageToken: page.nextPageToken,
        ),
      );
    } on AppException catch (error) {
      if (isClosed) return;
      if (error.refusedPageToken) {
        emit(state.copyWith(status: PendingPostsStatus.ready));
        _loading = false;
        await load();
        return;
      }
      emit(
        state.copyWith(status: PendingPostsStatus.ready, loadMoreFailed: true),
      );
    } finally {
      _loading = false;
    }
  }

  /// Approves [postId]: the community lists it. Returns the failure or null.
  Future<AppException?> approve(String postId) => _decide(postId, true);

  /// Declines [postId]: it stays off the community. Returns the failure or
  /// null.
  Future<AppException?> decline(String postId) => _decide(postId, false);

  Future<AppException?> _decide(String postId, bool approve) async {
    if (state.busy.contains(postId)) return null;
    final slot = '${approve ? 'approve' : 'decline'}:$postId';
    final key = _keys.putIfAbsent(slot, _uuid.v4);
    emit(state.copyWith(busy: {...state.busy, postId}));
    try {
      await _communities.decidePost(
        idempotencyKey: key,
        communityId: communityId,
        postId: postId,
        approve: approve,
      );
      _keys.remove(slot);
      if (isClosed) return null;
      emit(
        state.copyWith(
          posts: [
            for (final p in state.posts)
              if (p.postId != postId) p,
          ],
          busy: {...state.busy}..remove(postId),
        ),
      );
      return null;
    } on AppException catch (error) {
      if (!isClosed) {
        emit(state.copyWith(busy: {...state.busy}..remove(postId)));
      }
      return error;
    }
  }
}
