import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../data/communities_repository.dart';

enum CommunityRequestsStatus { loading, ready, loadingMore, error }

@immutable
class CommunityRequestsState {
  const CommunityRequestsState({
    this.status = CommunityRequestsStatus.loading,
    this.requests = const <pb.CommunityMember>[],
    this.nextPageToken = '',
    this.busy = const <String>{},
    this.error,
    this.loadMoreFailed = false,
  });

  final CommunityRequestsStatus status;

  /// The pending requests, oldest first (the server's order).
  final List<pb.CommunityMember> requests;
  final String nextPageToken;

  /// The user ids whose Approve or Decline is in flight.
  final Set<String> busy;

  /// The failure of the first page (shown with Retry).
  final AppException? error;

  /// A later page failed: the rows stay, the footer offers Retry.
  final bool loadMoreFailed;

  bool get hasMore => nextPageToken.isNotEmpty;

  CommunityRequestsState copyWith({
    CommunityRequestsStatus? status,
    List<pb.CommunityMember>? requests,
    String? nextPageToken,
    Set<String>? busy,
    AppException? error,
    bool? loadMoreFailed,
  }) => CommunityRequestsState(
    status: status ?? this.status,
    requests: requests ?? this.requests,
    nextPageToken: nextPageToken ?? this.nextPageToken,
    busy: busy ?? this.busy,
    error: error ?? this.error,
    loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
  );
}

/// The join requests of one private community, for its owner and
/// moderators: 1 `ListCommunityMembers` (filter REQUESTED, oldest first) per
/// page, one load at a time. Approve and Decline are one `SetMemberRole`
/// each (one idempotency key per action and person, reused on retry); the
/// row leaves the list on success. The server answers a request that is no
/// longer pending as success, so a request answered by another moderator
/// also just leaves.
class CommunityRequestsCubit extends Cubit<CommunityRequestsState> {
  CommunityRequestsCubit({
    required this.communityId,
    required CommunitiesRepository communities,
    this.pageSize = 20,
  }) : _communities = communities,
       super(const CommunityRequestsState());

  static const _uuid = Uuid();

  final String communityId;
  final int pageSize;
  final CommunitiesRepository _communities;
  final Map<String, String> _keys = {};
  bool _loading = false;

  Future<CommunityMembersPage> _fetch(String token) => _communities.listMembers(
    communityId: communityId,
    filter: pb.CommunityMemberFilter.COMMUNITY_MEMBER_FILTER_REQUESTED,
    pageSize: pageSize,
    pageToken: token,
  );

  /// The first page (also pull to refresh).
  Future<void> load() async {
    if (_loading) return;
    _loading = true;
    if (state.requests.isEmpty) {
      emit(state.copyWith(status: CommunityRequestsStatus.loading));
    }
    try {
      final page = await _fetch('');
      if (isClosed) return;
      emit(
        CommunityRequestsState(
          status: CommunityRequestsStatus.ready,
          requests: page.members,
          nextPageToken: page.nextPageToken,
          busy: state.busy,
        ),
      );
    } on AppException catch (error) {
      if (isClosed) return;
      // A refresh that fails keeps the rows it has.
      if (state.requests.isEmpty) {
        emit(
          state.copyWith(status: CommunityRequestsStatus.error, error: error),
        );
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
        status: CommunityRequestsStatus.loadingMore,
        loadMoreFailed: false,
      ),
    );
    try {
      final page = await _fetch(state.nextPageToken);
      if (isClosed) return;
      final seen = {for (final m in state.requests) m.user.user.userId};
      emit(
        state.copyWith(
          status: CommunityRequestsStatus.ready,
          requests: [
            ...state.requests,
            for (final m in page.members)
              if (!seen.contains(m.user.user.userId)) m,
          ],
          nextPageToken: page.nextPageToken,
        ),
      );
    } on AppException catch (error) {
      if (isClosed) return;
      if (error.refusedPageToken) {
        emit(state.copyWith(status: CommunityRequestsStatus.ready));
        _loading = false;
        await load();
        return;
      }
      emit(
        state.copyWith(
          status: CommunityRequestsStatus.ready,
          loadMoreFailed: true,
        ),
      );
    } finally {
      _loading = false;
    }
  }

  /// Approves [userId]'s request. Returns the failure or null.
  Future<AppException?> approve(String userId) => _answer(
    userId,
    'approve',
    pb.MemberRoleAction.MEMBER_ROLE_ACTION_APPROVE_REQUEST,
  );

  /// Declines [userId]'s request (they are not told). Returns the failure or
  /// null.
  Future<AppException?> decline(String userId) => _answer(
    userId,
    'decline',
    pb.MemberRoleAction.MEMBER_ROLE_ACTION_DECLINE_REQUEST,
  );

  Future<AppException?> _answer(
    String userId,
    String verb,
    pb.MemberRoleAction action,
  ) async {
    if (state.busy.contains(userId)) return null;
    final slot = '$verb:$userId';
    final key = _keys.putIfAbsent(slot, _uuid.v4);
    emit(state.copyWith(busy: {...state.busy, userId}));
    try {
      await _communities.setMemberRole(
        idempotencyKey: key,
        communityId: communityId,
        userId: userId,
        action: action,
      );
      _keys.remove(slot);
      if (isClosed) return null;
      emit(
        state.copyWith(
          requests: [
            for (final m in state.requests)
              if (m.user.user.userId != userId) m,
          ],
          busy: {...state.busy}..remove(userId),
        ),
      );
      return null;
    } on AppException catch (error) {
      if (!isClosed) {
        emit(state.copyWith(busy: {...state.busy}..remove(userId)));
      }
      return error;
    }
  }
}
