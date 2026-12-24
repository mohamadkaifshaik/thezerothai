import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/session/user_ids.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../beacons/data/beacons_repository.dart';
import '../../../graph/data/graph_repository.dart';
import '../../../onboarding/data/identity_repository.dart';
import 'profile_state.dart';

/// Loads `GetProfile(handle | user_id)` and, when the graph flag is on and the
/// profile isn't the viewer's own, the viewer's relationship to it plus
/// whether it follows the viewer (`GetProfileRelationship`; cached, so a
/// repeat view of the same profile within a few minutes costs 0 network
/// calls). Opened by id, both requests run at once.
///
/// Offline, a profile this account loaded before is shown from the local
/// cache, marked [ProfileState.stale]. [refresh] reloads over the profile on
/// screen and never replaces it with a skeleton or an error page.
class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit({
    required IdentityRepository identityRepository,
    required GraphRepository graphRepository,
    BeaconsRepository? beaconsRepository,
    String? handle,
    String? userId,
    required bool graphEnabled,
    required String? ownUserId,
    void Function(identity.Profile)? onProfileLoaded,
  }) : _identityRepository = identityRepository,
       _graphRepository = graphRepository,
       _beaconsRepository = beaconsRepository,
       _handle = handle,
       _userId = userId,
       _graphEnabled = graphEnabled,
       _ownUserId = ownUserId,
       _onProfileLoaded = onProfileLoaded,
       assert(
         (handle == null) != (userId == null),
         'ProfileCubit takes exactly one of handle or userId',
       ),
       super(const ProfileState()) {
    _relationshipSub = relationshipChangesOf(_graphRepository)
        ?.listen(_onRelationshipChange);
  }

  final IdentityRepository _identityRepository;
  final GraphRepository _graphRepository;

  /// Null with plans off.
  final BeaconsRepository? _beaconsRepository;
  StreamSubscription<RelationshipChange>? _relationshipSub;
  final String? _handle;
  final String? _userId;

  /// The handle this cubit was opened with (null when opened by id), for
  /// the app bar title until the profile loads.
  String? get requestedHandle => _handle;
  final bool _graphEnabled;
  final String? _ownUserId;
  final void Function(identity.Profile)? _onProfileLoaded;

  Future<void> load() async {
    // A link to an account that is gone (the tombstone id) is the same as any
    // unknown account, without asking the server.
    if (isUnavailableUserId(_userId)) {
      emit(const ProfileState(status: ProfileStatus.notFound));
      return;
    }
    emit(state.copyWith(status: ProfileStatus.loading, error: null));
    await _fetch(refresh: false);
  }

  /// Pull-to-refresh: reloads the profile (counts, bio, relationship) while
  /// the one on screen stays; a failure keeps it and shows a banner. Before
  /// anything has loaded it is [load].
  Future<void> refresh() async {
    if (state.status != ProfileStatus.ready) return load();
    if (state.refreshing) return;
    emit(state.copyWith(refreshing: true));
    await _fetch(refresh: true);
  }

  // A handle lookup may not know its target yet. Retain only changes that
  // arrive during the read, then match by the resolved user id.
  _ProfileRead? _duringRead;

  Future<void> _fetch({required bool refresh}) async {
    final read = _duringRead = _ProfileRead();
    // Opened by id, the relationship is asked for alongside the profile (one
    // round trip instead of two). Opened by handle the id is only known once
    // the profile arrives.
    final early = _userId != null && _wantsRelationship(_userId)
        ? _relationshipOf(_userId)
        : null;
    try {
      var profile = _userId != null
          ? await _identityRepository.getProfile(userId: _userId)
          : await _identityRepository.getProfile(handle: _handle);
      if (isClosed) return;
      final isOwnProfile = profile.userId == _ownUserId;

      _Relationship? known;
      if (_graphEnabled && !isOwnProfile) {
        known = early != null && profile.userId == _userId
            ? await early
            : await _relationshipOf(profile.userId);
        if (isClosed) return;
      }

      if (!identical(read, _duringRead)) return;
      final current = state.profile;
      final sameProfile = current != null && current.userId == profile.userId;
      final latest = read.relationships[profile.userId];
      if (latest != null && _wantsRelationship(profile.userId)) {
        known = _Relationship(
          latest,
          !latest.blocking && sameProfile && state.followedBy,
        );
      }
      // Stream deltas have already been applied to the visible counts.
      // Keep those fields only, even if the response includes the delta too.
      if (sameProfile && read.countChanged) {
        profile = profile.copyWith((p) {
          if (isOwnProfile) {
            p.followingCount = current.followingCount;
          } else {
            p.followersCount = current.followersCount;
          }
        });
      }
      _onProfileLoaded?.call(profile);
      emit(
        ProfileState(
          status: ProfileStatus.ready,
          profile: profile,
          relationship: known?.relationship,
          isOwnProfile: isOwnProfile,
          followedBy: known?.followedBy ?? false,
          graphEnabled: _graphEnabled,
          hosted: sameProfile ? state.hosted : null,
          commonGround: sameProfile ? state.commonGround : null,
          notice: known?.error != null
              ? ProfileNotice.relationshipUnavailable
              : null,
          error: known?.error,
        ),
      );
      if (known?.relationship?.blocking != true) {
        unawaited(loadHosted());
        unawaited(_loadCommonGround());
      }
    } on NotFoundException {
      if (!isClosed) emit(const ProfileState(status: ProfileStatus.notFound));
    } on ValidationException {
      // A malformed id/handle in a typed or stale link: same as not found.
      if (!isClosed) emit(const ProfileState(status: ProfileStatus.notFound));
    } on AppException catch (e) {
      if (isClosed) return;
      if (refresh) {
        // The profile on screen stays; the banner says the refresh failed.
        emit(
          state.copyWith(
            refreshing: false,
            notice: state.stale
                ? ProfileNotice.showingSaved
                : ProfileNotice.refreshFailed,
            error: e,
          ),
        );
        return;
      }
      final saved = e is NetworkException ? await _savedProfile() : null;
      if (isClosed) return;
      if (saved == null) {
        emit(ProfileState(status: ProfileStatus.error, error: e));
        return;
      }
      final isOwnProfile = saved.userId == _ownUserId;
      emit(
        ProfileState(
          status: ProfileStatus.ready,
          profile: saved,
          relationship: isOwnProfile
              ? null
              : _graphRepository.cached(saved.userId),
          isOwnProfile: isOwnProfile,
          graphEnabled: _graphEnabled,
          stale: true,
          notice: ProfileNotice.showingSaved,
          error: e,
        ),
      );
    } finally {
      if (identical(read, _duringRead)) _duringRead = null;
      // An unawaited early relationship must never surface as an error.
      unawaited(early?.then((_) {}, onError: (Object _) {}));
    }
  }

  /// The plans they host. The profile is whole without them, so a failure
  /// puts no notice over it.
  Future<void> loadHosted() async {
    final repository = _beaconsRepository;
    final userId = state.profile?.userId;
    if (repository == null || userId == null) return;
    try {
      final hosted = await repository.listHosted(userId);
      if (isClosed || state.profile?.userId != userId) return;
      emit(state.copyWith(hosted: hosted, hostedError: null));
    } on AppException catch (error) {
      if (isClosed || state.profile?.userId != userId) return;
      emit(state.copyWith(hostedError: error));
    }
  }

  /// Who the viewer follows that follows them too: an extra, so a failure
  /// says nothing.
  Future<void> _loadCommonGround() async {
    final userId = state.profile?.userId;
    if (userId == null || !_wantsRelationship(userId)) return;
    try {
      final people = await _graphRepository.commonGround([
        userId,
      ], hosting: false);
      if (isClosed || state.profile?.userId != userId) return;
      emit(state.copyWith(commonGround: people.firstOrNull));
    } on AppException {
      // Left out.
    }
  }

  bool _wantsRelationship(String userId) =>
      _graphEnabled && userId != _ownUserId;

  /// The viewer's relationship to [userId] and whether they follow the
  /// viewer. A failure is a nice-to-have lost: the session's cached
  /// relationship stands in, and with none the header offers no actions and
  /// the banner offers Retry. Never throws.
  Future<_Relationship> _relationshipOf(String userId) async {
    try {
      final known = await _graphRepository.profileRelationshipFor(userId);
      return _Relationship(known.relationship, known.followedBy ?? false);
    } on AppException catch (e) {
      final cached = _graphRepository.cached(userId);
      return cached != null
          ? _Relationship(cached, false)
          : _Relationship(null, false, error: e);
    }
  }

  /// The saved copy of this profile from an earlier visit, or null. A cache
  /// that cannot be read is the same as none.
  Future<identity.Profile?> _savedProfile() async {
    try {
      return _userId != null
          ? await _identityRepository.cachedProfile(userId: _userId)
          : await _identityRepository.cachedProfile(handle: _handle);
    } catch (_) {
      return null;
    }
  }

  /// One of the viewer's own posts was deleted from this profile's Posts
  /// tab: the header's post count follows without a reload.
  void postDeleted() {
    final profile = state.profile;
    if (profile == null || profile.postsCount <= Int64.ZERO) return;
    final remaining = profile.postsCount - Int64.ONE;
    emit(
      state.copyWith(
        profile: profile.copyWith((p) => p.postsCount = remaining),
      ),
    );
  }

  /// The viewer deleted their pinned post from its Pinned row: the header's
  /// post count drops and the pin is gone at once (the server unpins in a job
  /// after the delete, so the next read agrees).
  void pinnedPostDeleted() {
    final profile = state.profile;
    if (profile == null) return;
    emit(
      state.copyWith(
        profile: profile.copyWith((p) {
          if (p.postsCount > Int64.ZERO) {
            p.postsCount = p.postsCount - Int64.ONE;
          }
          p.pinnedPostId = '';
        }),
      ),
    );
  }

  /// The viewer's own profile was edited (Edit profile, which returns the
  /// server's profile): show it without a `GetProfile` (0 reads). Ignored
  /// unless it is the profile this cubit shows.
  void profileUpdated(identity.Profile updated) {
    if (state.profile?.userId != updated.userId) return;
    _onProfileLoaded?.call(updated);
    emit(state.copyWith(profile: updated));
  }

  /// Reflects a relationship change (e.g. after Block/Unblock/Mute) without
  /// a full reload.
  void relationshipChanged(graph.Relationship relationship) {
    final id = relationship.userId.isEmpty
        ? state.profile?.userId
        : relationship.userId;
    if (id != null) _duringRead?.relationships[id] = relationship;
    // A block removes both follow edges; the viewer's own
    // follow and unfollow never change whether they follow back.
    emit(
      state.copyWith(
        relationship: relationship,
        followedBy: relationship.blocking ? false : state.followedBy,
      ),
    );
  }

  void _onRelationshipChange(RelationshipChange change) {
    if (isClosed) return;
    _duringRead?.relationships[change.userId] = change.relationship;
    final profile = state.profile;
    if (profile == null) return;
    if (change.userId == profile.userId) {
      var updatedProfile = profile;
      if (change.followDelta != 0) {
        _duringRead?.countChanged = true;
        final nextFollowers =
            profile.followersCount + Int64(change.followDelta);
        updatedProfile = profile.copyWith(
          (p) => p.followersCount = nextFollowers < Int64.ZERO
              ? Int64.ZERO
              : nextFollowers,
        );
      }
      emit(
        state.copyWith(
          profile: updatedProfile,
          relationship: change.relationship,
          followedBy: change.relationship.blocking ? false : state.followedBy,
        ),
      );
      return;
    }
    if (state.isOwnProfile && change.followDelta != 0) {
      _duringRead?.countChanged = true;
      final nextFollowing = profile.followingCount + Int64(change.followDelta);
      emit(
        state.copyWith(
          profile: profile.copyWith(
            (p) => p.followingCount = nextFollowing < Int64.ZERO
                ? Int64.ZERO
                : nextFollowing,
          ),
        ),
      );
    }
  }

  @override
  Future<void> close() async {
    await _relationshipSub?.cancel();
    return super.close();
  }
}

class _ProfileRead {
  final relationships = <String, graph.Relationship>{};
  bool countChanged = false;
}

/// [ProfileCubit._relationshipOf]'s answer.
class _Relationship {
  const _Relationship(this.relationship, this.followedBy, {this.error});

  final graph.Relationship? relationship;
  final bool followedBy;

  /// The fetch failed and nothing was known before.
  final AppException? error;
}
