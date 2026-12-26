import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../data/communities_repository.dart';
import 'community_moderation_cubit.dart';

enum HiddenPostsStatus { loading, ready, loadingMore, error }

@immutable
class HiddenPostsState {
  const HiddenPostsState({
    this.status = HiddenPostsStatus.loading,
    this.posts = const <pb.HiddenCommunityPost>[],
    this.nextPageToken = '',
    this.error,
    this.loadMoreFailed = false,
  });

  final HiddenPostsStatus status;
  final List<pb.HiddenCommunityPost> posts;
  final String nextPageToken;

  /// The failure of the first page (shown with Retry).
  final AppException? error;

  /// A later page failed: the rows stay, the footer offers Retry.
  final bool loadMoreFailed;

  bool get hasMore => nextPageToken.isNotEmpty;

  HiddenPostsState copyWith({
    HiddenPostsStatus? status,
    List<pb.HiddenCommunityPost>? posts,
    String? nextPageToken,
    AppException? error,
    bool? loadMoreFailed,
  }) => HiddenPostsState(
    status: status ?? this.status,
    posts: posts ?? this.posts,
    nextPageToken: nextPageToken ?? this.nextPageToken,
    error: error ?? this.error,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
  );
}

/// The Hidden posts queue of one community: 1 `ListHiddenCommunityPosts`
/// per page, opened only by a moderator. Cursor in the cubit, one load at a
/// time. A page may come back short (the server skips posts a moderator
/// cannot restore) while more remain, so an empty page with a token loads
/// the next one at once. Restore goes through [CommunityModerationCubit]
/// (one key per post, reused on retry) and takes the row out on success.
class CommunityHiddenPostsCubit extends Cubit<HiddenPostsState> {
  CommunityHiddenPostsCubit({
    required this.communityId,
    required CommunitiesRepository communities,
    required CommunityModerationCubit moderation,
    this.pageSize = 20,
  }) : _communities = communities,
       _moderation = moderation,
       super(const HiddenPostsState());

  final String communityId;
  final int pageSize;
  final CommunitiesRepository _communities;
  final CommunityModerationCubit _moderation;
  bool _loading = false;

  /// The most empty-but-continued pages one load follows before it stops
  /// and lets the scroll ask again (a bound on reads, not a correctness rule).
  static const _maxSkips = 3;

  Future<HiddenPostsPage> _fetch(String token) async {
    var page = await _communities.listHiddenPosts(
      communityId: communityId,
      pageSize: pageSize,
      pageToken: token,
    );
    for (var i = 0; i < _maxSkips && page.posts.isEmpty && page.hasMore; i++) {
      page = await _communities.listHiddenPosts(
        communityId: communityId,
        pageSize: pageSize,
        pageToken: page.nextPageToken,
      );
    }
    return page;
  }

  /// The first page (also pull to refresh).
  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    if (state.posts.isEmpty) {
      emit(state.copyWith(status: HiddenPostsStatus.loading));
    }
    try {
      final page = await _fetch('');
      if (isClosed) return;
      emit(
        HiddenPostsState(
          status: HiddenPostsStatus.ready,
          posts: page.posts,
          nextPageToken: page.nextPageToken,
        ),
      );
    } on AppException catch (error) {
      if (isClosed) return;
      // A refresh that fails keeps the rows it has.
      if (state.posts.isEmpty) {
        emit(state.copyWith(status: HiddenPostsStatus.error, error: error));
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
        status: HiddenPostsStatus.loadingMore,
        loadMoreFailed: false,
      ),
    );
    try {
      final page = await _fetch(state.nextPageToken);
      if (isClosed) return;
      final seen = {for (final p in state.posts) p.postId};
      emit(
        state.copyWith(
          status: HiddenPostsStatus.ready,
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
        emit(state.copyWith(status: HiddenPostsStatus.ready));
        _loading = false;
        await load();
        return;
      }
      emit(
        state.copyWith(status: HiddenPostsStatus.ready, loadMoreFailed: true),
      );
    } finally {
      _loading = false;
    }
  }

  /// Restores [postId]; the row leaves the queue on success. Returns the
  /// failure or null.
  Future<AppException?> restore(String postId) async {
    final error = await _moderation.restorePost(postId);
    if (error == null && !isClosed) {
      emit(
        state.copyWith(
          posts: [
            for (final p in state.posts)
              if (p.postId != postId) p,
          ],
        ),
      );
    }
    return error;
  }
}
