import 'dart:async';

import 'package:connectrpc/connect.dart' as connect;

import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/connect_error_mapper.dart';
import '../../../core/storage/app_database.dart';
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;

/// One page of `UserListItem`s from any of the graph list RPCs
/// (ListFollowers, ListFollowing, ListBlockedUsers, ListMutedUsers), all of
/// which share the same page shape ("List paging").
class GraphPage {
  const GraphPage({required this.items, required this.nextPageToken});

  final List<graph.UserListItem> items;
  final String nextPageToken;

  bool get hasMore => nextPageToken.isNotEmpty;
}

/// Fetches one page of graph list rows, given a page size and an opaque
/// cursor. Matches [GraphRepository.listFollowers] et al. so a single
/// `UserListCubit` (see `features/graph/presentation/bloc`) can drive any of
/// them.
typedef FetchGraphPage = Future<GraphPage> Function({
  required int pageSize,
  required String pageToken,
});

/// How long the client stops asking `ListFollowRequests` after the server
/// answered FEATURE_DISABLED or UNIMPLEMENTED.
const kFollowRequestsBackoff = Duration(minutes: 10);

/// The most `GetRelationships` accepts per call.
const _maxRelationshipsPerCall = 50;

/// How long a "does the target follow the caller?" answer is reused before the
/// profile header asks again. The server keeps its own 60 s edge cache
///A profile revisited within this window costs no request.
const kFollowedByTtl = Duration(minutes: 5);

/// How long the client stops asking `GetProfileRelationship` after the server
/// answered UNIMPLEMENTED or FEATURE_DISABLED (the RPC is a flag-gated
/// skeleton until it ships), so each profile view is one request, not two.
const kProfileRelationshipBackoff = Duration(minutes: 10);

/// What the profile header knows about the viewer and one other user.
class ProfileRelationship {
  const ProfileRelationship({required this.relationship, this.followedBy});

  final graph.Relationship relationship;

  /// Whether the other user follows the viewer (`GetProfileRelationship`
  /// `followed_by`). Null = unknown (the RPC is unavailable): show no
  /// "Follows you" chip and no "Follow back".
  final bool? followedBy;
}

/// A confirmed relationship mutation broadcast to every mounted cubit in the
/// session so follow buttons, follower/following counts, and timelines stay in
/// sync across screens with 0 extra RPCs.
class RelationshipChange {
  const RelationshipChange({
    required this.userId,
    required this.relationship,
    required this.followDelta,
  });

  final String userId;
  final graph.Relationship relationship;

  /// `+1` when transitioning into `FOLLOWING`, `-1` when leaving `FOLLOWING`
  /// (including via `block`), `0` otherwise.
  final int followDelta;
}

/// Safely reads [GraphRepository.relationshipChanges], returning `null` for
/// test `Fake` implementations that do not override it.
Stream<RelationshipChange>? relationshipChangesOf(GraphRepository repo) {
  try {
    return repo.relationshipChanges;
  } on UnimplementedError {
    return null;
  }
}

/// Talks to `GraphService` and keeps a session-lifetime relationship cache,
/// so the client never re-asks "does the caller follow/block/mute this
/// user?" for an id it already knows this session (cost-first
/// directive: the client is our cheapest cache). Follow rows and list rows
/// prime this cache for free from data the server already sent
/// (`UserListItem.relationship`), so most profile/list views
/// cost 0 additional `GetRelationships` calls.
///
/// The caller's own `following` set also survives across app restarts in a
/// small drift table ([AppDatabase.cachedFollowingIds]), so `FollowButton`
/// can render "Following" instantly on a warm start before any network call
/// completes.
class GraphRepository {
  GraphRepository({
    required ApiClient apiClient,
    required AppDatabase database,
    DateTime Function()? now,
  }) : _apiClient = apiClient,
       _database = database,
       _now = now ?? DateTime.now;

  final ApiClient _apiClient;
  final AppDatabase _database;
  final DateTime Function() _now;

  Map<String, graph.Relationship> _byId = {};
  // Each confirmed write invalidates older reads for this user only.
  final _revisions = <String, int>{};
  late int _cacheEpoch = _database.sessionEpoch.cacheValue;

  // The first live claim can change the owner before the root widget has
  // observed a previous user. Invalidate even without a widget reset.
  void _checkEpoch() {
    if (!_database.sessionEpoch.allowsCache(_cacheEpoch)) clearCache();
  }

  Map<String, graph.Relationship> get _relationships {
    _checkEpoch();
    return _byId;
  }

  final StreamController<RelationshipChange> _relationshipChanges =
      StreamController<RelationshipChange>.broadcast();

  /// Broadcast stream of confirmed relationship mutations in this session.
  ///
  /// Nullable so unstubbed test mocks return `null` without boilerplate; real
  /// [GraphRepository] instances always return a live broadcast stream.
  Stream<RelationshipChange>? get relationshipChanges =>
      _relationshipChanges.stream;

  /// `followed_by` answers of `GetProfileRelationship`, with when they came.
  final Map<String, (bool, DateTime)> _followedBy = {};

  /// Set while `GetProfileRelationship` is known to be unavailable.
  DateTime? _profileRelationshipUnavailableUntil;

  /// Loads the caller's cached `following` set from disk into the in-memory
  /// relationship cache. Call once per session (after sign-in), before any
  /// profile/list screen renders, so warm starts show "Following" without
  /// waiting on the network.
  Future<void> primeFromDatabase() async {
    final epoch = _database.sessionEpoch.cacheValue;
    final target = _relationships;
    final ids = await _database.cachedFollowingIds();
    if (!_database.sessionEpoch.allowsCache(epoch)) return;
    for (final id in ids) {
      target.putIfAbsent(
        id,
        () => graph.Relationship(
          userId: id,
          followState: graph.FollowState.FOLLOW_STATE_FOLLOWING,
        ),
      );
    }
  }

  /// The cached relationship to [userId] this session, if any is known yet.
  graph.Relationship? cached(String userId) => _relationships[userId];

  void _cache(graph.Relationship relationship, int epoch) {
    if (relationship.userId.isEmpty) return;
    if (!_database.sessionEpoch.allowsCache(epoch)) return;
    _relationships[relationship.userId] = relationship;
  }

  void _recordMutation(graph.Relationship relationship, int epoch) {
    if (relationship.userId.isEmpty) return;
    if (!_database.sessionEpoch.allowsCache(epoch)) return;
    final wasFollowing =
        _relationships[relationship.userId]?.followState ==
        graph.FollowState.FOLLOW_STATE_FOLLOWING;
    final isFollowing =
        relationship.followState == graph.FollowState.FOLLOW_STATE_FOLLOWING;
    final followDelta = (isFollowing ? 1 : 0) - (wasFollowing ? 1 : 0);
    _relationships[relationship.userId] = relationship;
    _revisions.update(
      relationship.userId,
      (value) => value + 1,
      ifAbsent: () => 1,
    );
    if (!_relationshipChanges.isClosed) {
      _relationshipChanges.add(
        RelationshipChange(
          userId: relationship.userId,
          relationship: relationship,
          followDelta: followDelta,
        ),
      );
    }
  }

  /// Primes the cache from a list row's `relationship` field:
  /// the server fills it from the caller's own graph at 0 extra reads, so
  /// followers/following/blocked/muted list rows never need a separate
  /// `GetRelationships` call.
  ///
  /// [epoch] is `sessionEpoch.value` read before the request started; a
  /// response landing after sign-out is dropped.
  void primeFromListItem(graph.UserListItem item, int epoch) {
    _cache(
      graph.Relationship(
        userId: item.user.userId,
        followState: item.relationship.followState,
        blocking: item.relationship.blocking,
        muting: item.relationship.muting,
      ),
      epoch,
    );
  }

  /// The caller's relationship to each of [userIds]. Ids already cached this
  /// session cost 0 network calls; only misses are sent, batched at most
  /// [_maxRelationshipsPerCall] per `GetRelationships` call.
  Future<Map<String, graph.Relationship>> relationshipsFor(
    List<String> userIds,
  ) async {
    final epoch = _database.sessionEpoch.cacheValue;
    final cache = _relationships;
    final ids = userIds.toSet().toList();
    final misses = ids.where((id) => !_relationships.containsKey(id)).toList();
    for (var i = 0; i < misses.length; i += _maxRelationshipsPerCall) {
      final end = (i + _maxRelationshipsPerCall < misses.length)
          ? i + _maxRelationshipsPerCall
          : misses.length;
      final response = await guardApiCall(
        () => _apiClient.graph.getRelationships(
          graph.GetRelationshipsRequest(userIds: misses.sublist(i, end)),
        ),
      );
      // A profile fallback only fills misses. A mutation may have filled
      // one while this batch was in flight.
      if (!identical(cache, _byId) ||
          !_database.sessionEpoch.allowsCache(epoch)) {
        break;
      }
      for (final relationship in response.relationships) {
        if (relationship.userId.isNotEmpty) {
          cache.putIfAbsent(relationship.userId, () => relationship);
        }
      }
    }
    return {
      for (final id in ids)
        id:
            _relationships[id] ??
            graph.Relationship(
              userId: id,
              followState: graph.FollowState.FOLLOW_STATE_NONE,
            ),
    };
  }

  /// The viewer's relationship to [userId] for the profile header, plus
  /// whether [userId] follows the viewer: one
  /// `GetProfileRelationship` call replaces the header's `GetRelationships`.
  ///
  /// The cached relationship is not enough on its own (it has no
  /// `followed_by`; everyone the viewer follows and every list row is cached),
  /// so the call is made whenever `followed_by` is unknown or older than
  /// [kFollowedByTtl]. UNIMPLEMENTED and FEATURE_DISABLED (the RPC is a
  /// skeleton, or its flag is off, until it ships) mean "unknown": the
  /// existing [relationshipFor] answers, the chip stays hidden, and the RPC is
  /// not tried again for [kProfileRelationshipBackoff]. Any other failure
  /// throws as usual; the caller falls back to [cached].
  ///
  /// The backoff is per RPC on purpose, not a `ServiceFeatureGate`: that gate
  /// switches a whole service off, while every other graph RPC works while this
  /// one is a skeleton.
  Future<ProfileRelationship> profileRelationshipFor(String userId) async {
    final epoch = _database.sessionEpoch.cacheValue;
    final now = _now();
    _checkEpoch();
    final revision = _revisions[userId];
    final cache = _byId;
    final until = _profileRelationshipUnavailableUntil;
    final unavailable = until != null && now.isBefore(until);
    final known = _followedBy[userId];
    final fresh = known != null && now.difference(known.$2) < kFollowedByTtl;
    final cachedRelationship = _relationships[userId];
    if (cachedRelationship != null && (fresh || unavailable)) {
      return ProfileRelationship(
        relationship: cachedRelationship,
        followedBy: fresh ? known.$1 : null,
      );
    }
    if (!unavailable) {
      try {
        final response = await _apiClient.graph.getProfileRelationship(
          graph.GetProfileRelationshipRequest(userId: userId),
        );
        final relationship = _withUserId(response.relationship, userId);
        if (identical(cache, _byId) &&
            _database.sessionEpoch.allowsCache(epoch)) {
          if (_revisions[userId] != revision) {
            return ProfileRelationship(
              relationship: cache[userId]!,
              followedBy: _followedBy[userId]?.$1,
            );
          }
          _cache(relationship, epoch);
          _followedBy[userId] = (response.followedBy, _now());
        }
        return ProfileRelationship(
          relationship: relationship,
          followedBy: response.followedBy,
        );
      } on AppException {
        rethrow;
      } catch (error) {
        // Only "this RPC is not there for this caller" degrades: UNIMPLEMENTED
        // (the skeleton behind its gate) and FEATURE_DISABLED
        // (the `graph` flag). Everything else, PROFILE_REQUIRED and
        // RESOURCE_EXHAUSTED included, is the caller's to handle.
        // Drop the fallback once GetProfileRelationship is live
        // in every environment.
        final unimplemented =
            error is connect.ConnectException &&
            error.code == connect.Code.unimplemented;
        if (!unimplemented) {
          final mapped = mapConnectError(error);
          if (mapped is! FeatureDisabledException) throw mapped;
        }
        _profileRelationshipUnavailableUntil = now.add(
          kProfileRelationshipBackoff,
        );
      }
    }
    return ProfileRelationship(relationship: await relationshipFor(userId));
  }

  /// Convenience for a single id; see [relationshipsFor].
  Future<graph.Relationship> relationshipFor(String userId) async {
    final map = await relationshipsFor([userId]);
    return map[userId]!;
  }

  Future<graph.Relationship> follow({
    required String userId,
    required String idempotencyKey,
  }) async {
    final epoch = _database.sessionEpoch.cacheValue;
    final response = await guardApiCall(
      () => _apiClient.graph.follow(
        graph.FollowRequest(userId: userId, idempotencyKey: idempotencyKey),
      ),
    );
    final relationship = _withUserId(response.relationship, userId);
    _recordMutation(relationship, epoch);
    // A protected account answers REQUESTED: nothing is followed
    // yet, so the local following set (what Home and the lists trust) must not
    // gain the account until an accept turns it into FOLLOWING.
    if (relationship.followState == graph.FollowState.FOLLOW_STATE_REQUESTED) {
      await _database.removeFollowing(userId, epoch: epoch);
    } else {
      await _database.upsertFollowing(userId, epoch: epoch);
    }
    return relationship;
  }

  Future<graph.Relationship> unfollow({
    required String userId,
    required String idempotencyKey,
  }) async {
    final epoch = _database.sessionEpoch.cacheValue;
    final response = await guardApiCall(
      () => _apiClient.graph.unfollow(
        graph.UnfollowRequest(userId: userId, idempotencyKey: idempotencyKey),
      ),
    );
    final relationship = _withUserId(response.relationship, userId);
    _recordMutation(relationship, epoch);
    await _database.removeFollowing(userId, epoch: epoch);
    return relationship;
  }

  Future<graph.Relationship> block({
    required String userId,
    required String idempotencyKey,
  }) async {
    final epoch = _database.sessionEpoch.cacheValue;
    final response = await guardApiCall(
      () => _apiClient.graph.block(
        graph.BlockRequest(userId: userId, idempotencyKey: idempotencyKey),
      ),
    );
    final relationship = _withUserId(response.relationship, userId);
    _recordMutation(relationship, epoch);
    // Block always cuts both follow directions: drop it from
    // the local following cache too so a warm start never shows "Following"
    // for someone the caller just blocked, and they no longer follow back.
    if (_database.sessionEpoch.allowsCache(epoch)) {
      _followedBy[userId] = (false, _now());
    }
    await _database.removeFollowing(userId, epoch: epoch);
    return relationship;
  }

  Future<graph.Relationship> unblock({
    required String userId,
    required String idempotencyKey,
  }) async {
    final epoch = _database.sessionEpoch.cacheValue;
    final response = await guardApiCall(
      () => _apiClient.graph.unblock(
        graph.UnblockRequest(userId: userId, idempotencyKey: idempotencyKey),
      ),
    );
    final relationship = _withUserId(response.relationship, userId);
    _recordMutation(relationship, epoch);
    return relationship;
  }

  Future<graph.Relationship> mute({
    required String userId,
    required String idempotencyKey,
  }) async {
    final epoch = _database.sessionEpoch.cacheValue;
    final response = await guardApiCall(
      () => _apiClient.graph.mute(
        graph.MuteRequest(userId: userId, idempotencyKey: idempotencyKey),
      ),
    );
    final relationship = _withUserId(response.relationship, userId);
    _recordMutation(relationship, epoch);
    return relationship;
  }

  Future<graph.Relationship> unmute({
    required String userId,
    required String idempotencyKey,
  }) async {
    final epoch = _database.sessionEpoch.cacheValue;
    final response = await guardApiCall(
      () => _apiClient.graph.unmute(
        graph.UnmuteRequest(userId: userId, idempotencyKey: idempotencyKey),
      ),
    );
    final relationship = _withUserId(response.relationship, userId);
    _recordMutation(relationship, epoch);
    return relationship;
  }

  /// Followers of [userId], newest first. Throws [NotFoundException] (via
  /// [guardApiCall]) if the target is missing, not active, or blocked the
  /// caller.
  Future<GraphPage> listFollowers({
    required String userId,
    required int pageSize,
    required String pageToken,
  }) {
    return _listUsers(
      () => _apiClient.graph.listFollowers(
        graph.ListFollowersRequest(
          userId: userId,
          pageSize: pageSize,
          pageToken: pageToken,
        ),
      ),
      (response) => (response.users, response.nextPageToken),
    );
  }

  /// Accounts [userId] follows, newest first. Same visibility rules as
  /// [listFollowers].
  Future<GraphPage> listFollowing({
    required String userId,
    required int pageSize,
    required String pageToken,
  }) {
    return _listUsers(
      () => _apiClient.graph.listFollowing(
        graph.ListFollowingRequest(
          userId: userId,
          pageSize: pageSize,
          pageToken: pageToken,
        ),
      ),
      (response) => (response.users, response.nextPageToken),
    );
  }

  /// Accounts [userId] has as followers that the caller follows ("followed
  /// by people you follow"), in the caller's following order. Same
  /// visibility rules as [listFollowers]; never the caller's own uid. A page
  /// may be short or empty while more exist (the server walks the caller's
  /// following in bounded chunks).
  Future<GraphPage> listMutuals({
    required String userId,
    required int pageSize,
    required String pageToken,
  }) {
    return _listUsers(
      () => _apiClient.graph.listMutuals(
        graph.ListMutualsRequest(
          userId: userId,
          pageSize: pageSize,
          pageToken: pageToken,
        ),
      ),
      (response) => (response.users, response.nextPageToken),
    );
  }

  /// The people the caller follows whose handle, name or a word of it starts
  /// with [query], in one page.
  Future<GraphPage> searchFollowing(String query) => _listUsers(
    () => _apiClient.graph.searchFollowing(
      graph.SearchFollowingRequest(query: query, limit: 50),
    ),
    (response) => (response.users, ''),
  );

  /// Who the followers of [userId] also follow, without anyone the caller
  /// already knows; often none.
  Future<List<graph.UserListItem>> listSimilar(String userId) async {
    final page = await _listUsers(
      () => _apiClient.graph.listSimilarUsers(
        graph.ListSimilarUsersRequest(userId: userId),
      ),
      (response) => (response.users, ''),
    );
    return page.items;
  }

  /// What the caller shares with each of [userIds] (at most 50): only those
  /// with something to say come back. With [hosting], also the plan each of
  /// them hosts next.
  Future<List<graph.CommonGround>> commonGround(
    List<String> userIds, {
    bool hosting = false,
  }) async {
    final response = await guardApiCall(
      () => _apiClient.graph.listCommonGround(
        graph.ListCommonGroundRequest(
          userIds: userIds,
          includeHosting: hosting,
        ),
      ),
    );
    return response.people;
  }

  /// The caller's own blocked accounts, newest first. A user who also
  /// blocked the caller comes back as an `unavailable` row (only `user_id`
  /// set): it can still be unblocked, but shows no profile.
  Future<GraphPage> listBlockedUsers({
    required int pageSize,
    required String pageToken,
  }) {
    return _listUsers(
      () => _apiClient.graph.listBlockedUsers(
        graph.ListBlockedUsersRequest(pageSize: pageSize, pageToken: pageToken),
      ),
      (response) => (response.users, response.nextPageToken),
    );
  }

  /// The caller's own muted accounts, newest first. A user who blocked the
  /// caller comes back as an `unavailable` row, as in [listBlockedUsers].
  Future<GraphPage> listMutedUsers({
    required int pageSize,
    required String pageToken,
  }) {
    return _listUsers(
      () => _apiClient.graph.listMutedUsers(
        graph.ListMutedUsersRequest(pageSize: pageSize, pageToken: pageToken),
      ),
      (response) => (response.users, response.nextPageToken),
    );
  }

  /// How many empty pages (every row dropped server-side) one
  /// [listFollowRequests] call follows before it hands the cursor back.
  static const _maxEmptyPages = 5;

  /// Set while `ListFollowRequests` is known to be unavailable.
  DateTime? _followRequestsUnavailableUntil;

  /// Whether the follow-requests list was refused (FEATURE_DISABLED or
  /// UNIMPLEMENTED) less than [kFollowRequestsBackoff] ago.
  bool get followRequestsUnavailable {
    _checkEpoch();
    final until = _followRequestsUnavailableUntil;
    return until != null && _now().isBefore(until);
  }

  /// The caller's incoming follow requests, newest first. A page may
  /// be short (the server drops requesters who are gone or blocked), so an
  /// empty page that still has a token is followed, at most
  /// [_maxEmptyPages] times. The token goes back unchanged. FEATURE_DISABLED
  /// and UNIMPLEMENTED are remembered for [kFollowRequestsBackoff] (0 RPCs
  /// meanwhile) and thrown as [FeatureDisabledException].
  Future<GraphPage> listFollowRequests({
    required int pageSize,
    required String pageToken,
  }) async {
    if (followRequestsUnavailable) {
      throw const FeatureDisabledException('Follow requests are unavailable.');
    }
    var token = pageToken;
    for (var attempt = 0; ; attempt++) {
      try {
        final page = await _listUsers(
          () => _unimplementedAsDisabled(
            () => _apiClient.graph.listFollowRequests(
              graph.ListFollowRequestsRequest(
                pageSize: pageSize,
                pageToken: token,
              ),
            ),
          ),
          (response) => (response.requests, response.nextPageToken),
        );
        if (page.items.isNotEmpty ||
            !page.hasMore ||
            attempt >= _maxEmptyPages) {
          return page;
        }
        token = page.nextPageToken;
      } on FeatureDisabledException {
        _followRequestsUnavailableUntil = _now().add(kFollowRequestsBackoff);
        rethrow;
      }
    }
  }

  /// Accepts or declines the pending request from [requesterUserId].
  /// Never flag-gated for a protected caller (the undo rule). Returns the
  /// caller's relationship to the requester, so the screen can offer "Follow
  /// back". An accept makes the requester follow the caller, so the cached
  /// `followed_by` for them becomes true; a decline makes it false.
  Future<graph.Relationship> respondToFollowRequest({
    required String requesterUserId,
    required bool accept,
    required String idempotencyKey,
  }) async {
    final epoch = _database.sessionEpoch.cacheValue;
    final response = await guardApiCall(
      () => _apiClient.graph.respondToFollowRequest(
        graph.RespondToFollowRequestRequest(
          idempotencyKey: idempotencyKey,
          requesterUserId: requesterUserId,
          accept: accept,
        ),
      ),
    );
    final relationship = _withUserId(response.relationship, requesterUserId);
    _cache(relationship, epoch);
    if (_database.sessionEpoch.allowsCache(epoch)) {
      _followedBy[requesterUserId] = (accept, _now());
    }
    return relationship;
  }

  /// UNIMPLEMENTED (the RPC is not deployed to this environment) reads as
  /// "not available", like FEATURE_DISABLED.
  Future<T> _unimplementedAsDisabled<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on connect.ConnectException catch (error) {
      if (error.code == connect.Code.unimplemented) {
        throw const FeatureDisabledException(
          'Follow requests are unavailable.',
        );
      }
      rethrow;
    }
  }

  Future<GraphPage> _listUsers<T>(
    Future<T> Function() call,
    (Iterable<graph.UserListItem>, String) Function(T) unwrap,
  ) async {
    final epoch = _database.sessionEpoch.cacheValue;
    final response = await guardApiCall(call);
    final (users, nextPageToken) = unwrap(response);
    final items = users.toList(growable: false);
    for (final item in items) {
      primeFromListItem(item, epoch);
    }
    return GraphPage(items: items, nextPageToken: nextPageToken);
  }

  graph.Relationship _withUserId(
    graph.Relationship relationship,
    String userId,
  ) {
    return graph.Relationship(
      userId: userId,
      followState: relationship.followState,
      blocking: relationship.blocking,
      muting: relationship.muting,
    );
  }

  /// Wipes the session cache. Call on sign-out so the next user on a shared
  /// device never sees a stale relationship (privacy: the privacy rule).
  void clearCache() {
    // Detach any outstanding prime, including clears within one epoch.
    _byId = {};
    _revisions.clear();
    _cacheEpoch = _database.sessionEpoch.cacheValue;
    _followedBy.clear();
    _profileRelationshipUnavailableUntil = null;
    _followRequestsUnavailableUntil = null;
  }
}
