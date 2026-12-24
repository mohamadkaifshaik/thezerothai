import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../lists/data/home_tabs_repository.dart';
import '../../../lists/domain/home_tab_entry.dart';
import '../../data/communities_repository.dart';
import '../../domain/community_role.dart';
import 'community_detail_state.dart';

/// How many faces the header's facepile shows.
const int kCommunityFacepileMembers = 3;

/// Header, About data and Join / Leave / Pin state of one community page.
///
/// - **Open.** One `GetCommunity` per [load] (header, rules, owner,
///   moderators). Nothing else here makes an RPC until the user acts, except
///   [loadRecentMembers], which the community page asks for once.
/// - **Join / Leave.** Optimistic; the answer's `Community` replaces the
///   header (the client reads `viewer_role` from it and derives nothing). A
///   failure rolls back and is returned for the screen's snackbar; a `banned`
///   refusal also flips the control to the banned text. One idempotency key
///   per action, reused when that action is retried (rule 4).
/// - **Pin.** [HomeTabsRepository] (optimistic, one `SetHomeTabs`, rollback on
///   error); the state follows its `changes`.
class CommunityDetailCubit extends Cubit<CommunityDetailState> {
  CommunityDetailCubit({
    required this.communityId,
    required CommunitiesRepository communities,
    required HomeTabsRepository tabs,
  }) : _communities = communities,
       _tabs = tabs,
       super(const CommunityDetailState()) {
    emit(_pins(state));
    _tabsSub = tabs.changes.listen((_) {
      if (!isClosed) emit(_pins(state));
    });
    _communitySub = communityChangesOf(communities)
        ?.where((c) => c.communityId == communityId)
        .listen((updated) {
          if (isClosed || state.status == CommunityDetailStatus.unavailable) {
            return;
          }
          emit(_membership(updated));
        });
  }

  static const _uuid = Uuid();

  final String communityId;
  final CommunitiesRepository _communities;
  final HomeTabsRepository _tabs;
  late final StreamSubscription<List<HomeTabEntry>> _tabsSub;
  StreamSubscription<pb.Community>? _communitySub;
  String? _joinKey;
  String? _leaveKey;
  int _generation = 0;

  int _access = 0;

  CommunityDetailState _membership(pb.Community updated) {
    _generation++;
    _access++;
    if (updated.isPrivate && !updated.role.isMember) {
      return _pins(
        CommunityDetailState(
          status: CommunityDetailStatus.ready,
          community: updated,
          pinBusy: state.pinBusy,
          joinBusy: state.joinBusy,
        ),
      );
    }
    return state.copyWith(
      status: CommunityDetailStatus.ready,
      community: updated,
    );
  }

  CommunityDetailState _pins(CommunityDetailState s) => s.copyWith(
    pinned: _tabs.isPinned(HomeTabKind.community, communityId),
    pinFull: _tabs.isFull,
    pinWriteUnavailable: _tabs.writeUnavailable,
  );

  /// Reads the header, rules, owner and moderators. Returns the failure of a
  /// refresh that kept the header it had (for the screen's snackbar), else
  /// null; a first load that fails shows the error state instead.
  Future<AppException?> load() async {
    final generation = ++_generation;
    if (state.community == null) {
      emit(
        state.copyWith(status: CommunityDetailStatus.loading, clearError: true),
      );
    }
    try {
      final r = await _communities.getCommunity(communityId);
      if (isClosed || generation != _generation) return null;
      // A fresh detail may include public rules and role holders even when
      // the viewer has lost access to the private member list.
      final restricted = r.community.isPrivate && !r.community.role.isMember;
      final changed =
          state.community != null &&
          (state.community!.viewerRole != r.community.viewerRole ||
              state.community!.visibility != r.community.visibility);
      if (restricted || changed) _access++;
      emit(
        state.copyWith(
          status: CommunityDetailStatus.ready,
          community: r.community,
          recentMembers: restricted || changed ? const [] : state.recentMembers,
          rules: r.rules.toList(),
          owner: r.owner,
          moderators: r.moderators.toList(),
          clearError: true,
        ),
      );
      return null;
    } on NotFoundException {
      if (isClosed || generation != _generation) return null;
      markUnavailable();
      return null;
    } on AppException catch (error) {
      if (isClosed || generation != _generation) return null;
      // A refresh that fails keeps the header it has, and says so.
      if (state.community != null) return error;
      emit(state.copyWith(status: CommunityDetailStatus.error, error: error));
      return null;
    }
  }

  /// The facepile's people: one `ListCommunityMembers` page of three
  /// (JOINED, most recently joined first). Silent: a failure leaves the
  /// moderators in the pile and touches nothing else.
  Future<void> loadRecentMembers() async {
    if (isClosed || state.status == CommunityDetailStatus.unavailable) return;
    if (state.leftOptimistically) return;
    final access = ++_access;
    final community = state.community;
    if (community != null && community.isPrivate && !community.role.isMember) {
      return;
    }
    try {
      final page = await _communities.listMembers(
        communityId: communityId,
        pageSize: kCommunityFacepileMembers,
      );
      if (isClosed || access != _access) return;
      emit(
        state.copyWith(
          recentMembers: [
            for (final m in page.members.take(kCommunityFacepileMembers))
              m.user,
          ],
        ),
      );
    } catch (_) {
      // Decorative: the header reads the same without the faces.
    }
  }

  /// How many posts wait for approval: the first page of the queue, for a
  /// moderator of a community that approves posts. Silent: a failure leaves
  /// Manage without that number.
  Future<void> loadToReview() async {
    final community = state.community;
    if (community == null ||
        !community.role.canModerate ||
        !community.postApprovalOn) {
      return;
    }
    try {
      final page = await _communities.listPendingPosts(
        communityId: communityId,
      );
      if (isClosed) return;
      emit(
        state.copyWith(toReview: page.posts.length, moreToReview: page.hasMore),
      );
    } on AppException {
      // The queue itself reports its errors.
    }
  }

  /// The timeline said NOT_FOUND: show "unavailable" (one text for every cause).
  void markUnavailable() {
    if (isClosed || state.status == CommunityDetailStatus.unavailable) return;
    _generation++;
    _access++;
    emit(
      _pins(
        const CommunityDetailState(status: CommunityDetailStatus.unavailable),
      ),
    );
  }

  /// Joins the community. Returns the failure (rolled back) or null.
  Future<AppException?> join() async {
    final before = state.community;
    if (before == null ||
        state.joinBusy ||
        before.role.isMember ||
        before.role == CommunityRole.requested) {
      return null;
    }
    final key = _joinKey ??= _uuid.v4();
    emit(
      state.copyWith(
        joinBusy: true,
        joinedOptimistically: true,
        bannedByRefusal: false,
      ),
    );
    try {
      final joined = await _communities.joinCommunity(
        idempotencyKey: key,
        communityId: communityId,
      );
      _joinKey = null;
      if (isClosed || state.status == CommunityDetailStatus.unavailable) {
        return null;
      }
      emit(
        _membership(joined)
            .copyWith(joinBusy: false, joinedOptimistically: false),
      );
      return null;
    } on AppException catch (error) {
      if (isClosed) return error;
      emit(
        state.copyWith(
          joinBusy: false,
          joinedOptimistically: false,
          bannedByRefusal:
              error is CommunityForbiddenException &&
              error.reason == CommunityForbiddenReason.banned,
        ),
      );
      return error;
    }
  }

  /// Leaves the community (a member who is not the owner), or withdraws a
  /// pending request to join a private one. Returns the failure (rolled
  /// back) or null.
  Future<AppException?> leave() async {
    final before = state.community;
    final requested = before?.role == CommunityRole.requested;
    if (before == null ||
        state.joinBusy ||
        !(before.role.isMember || requested) ||
        before.role.isOwner) {
      return null;
    }
    final key = _leaveKey ??= _uuid.v4();
    _access++;
    emit(
      state.copyWith(
        joinBusy: true,
        leftOptimistically: true,
        recentMembers: const [],
      ),
    );
    try {
      final left = await _communities.leaveCommunity(
        idempotencyKey: key,
        communityId: communityId,
      );
      _leaveKey = null;
      if (isClosed || state.status == CommunityDetailStatus.unavailable) {
        return null;
      }
      emit(
        _membership(left).copyWith(joinBusy: false, leftOptimistically: false),
      );
      return null;
    } on AppException catch (error) {
      if (isClosed) return error;
      emit(state.copyWith(joinBusy: false, leftOptimistically: false));
      return error;
    }
  }

  /// Pins the community to Home, or unpins it. Returns the failure (already
  /// rolled back by the repository) for the screen's snackbar, or null.
  Future<AppException?> togglePin() async {
    if (state.pinBusy) return null;
    emit(state.copyWith(pinBusy: true));
    try {
      if (_tabs.isPinned(HomeTabKind.community, communityId)) {
        await _tabs.unpin(HomeTabKind.community, communityId);
      } else {
        await _tabs.pin(
          HomeTabKind.community,
          communityId,
          title: state.community?.name ?? '',
        );
      }
      return null;
    } on AppException catch (e) {
      return e;
    } finally {
      if (!isClosed) emit(_pins(state).copyWith(pinBusy: false));
    }
  }

  @override
  Future<void> close() async {
    await _tabsSub.cancel();
    await _communitySub?.cancel();
    return super.close();
  }
}
