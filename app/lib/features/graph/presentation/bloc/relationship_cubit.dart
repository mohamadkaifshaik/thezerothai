import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import '../../data/graph_repository.dart';
import 'relationship_state.dart';

/// Local, non-deprecated alternative to the protobuf-generated `copyWith`
/// (deprecated, see https://github.com/google/protobuf.dart/issues/998),
/// used for the optimistic-update/rollback dance below.
extension RelationshipUpdate on graph.Relationship {
  graph.Relationship updated({
    graph.FollowState? followState,
    bool? blocking,
    bool? muting,
  }) {
    return graph.Relationship(
      userId: userId,
      followState: followState ?? this.followState,
      blocking: blocking ?? this.blocking,
      muting: muting ?? this.muting,
    );
  }
}

/// Drives one user's relationship: optimistic follow/unfollow/block/
/// unblock/mute/unmute, with rollback on failure (project rule: "Optimistic
/// updates with rollback"). One instance per (viewer, target) pair — created
/// fresh for every profile header and every list row.
class RelationshipCubit extends Cubit<RelationshipState> {
  RelationshipCubit({
    required GraphRepository graphRepository,
    required this.userId,
    required graph.Relationship initial,
    this.targetIsPrivate = false,
    Uuid? uuid,
  }) : _graphRepository = graphRepository,
       _uuid = uuid ?? const Uuid(),
       super(RelationshipState(relationship: initial)) {
    _changesSub = relationshipChangesOf(_graphRepository)?.listen((change) {
      if (isClosed || change.userId != userId || state.isUpdating) return;
      if (state.relationship == change.relationship) return;
      _followKey.clear();
      _blockKey.clear();
      _muteKey.clear();
      emit(state.copyWith(relationship: change.relationship, error: null));
    });
  }

  final GraphRepository _graphRepository;
  final String userId;
  StreamSubscription<RelationshipChange>? _changesSub;

  /// The target is a protected account (`Profile.is_private`): Follow shows
  /// REQUESTED at once instead of FOLLOWING. Lists cannot know it (the row has
  /// no such field), so they show FOLLOWING first and the server's answer
  /// corrects it; either way the response is what the cubit keeps.
  final bool targetIsPrivate;
  final Uuid _uuid;

  // One idempotency key per user "intent" (the idempotency rule):
  // generated on the first attempt, reused on every retry of that same
  // intent (including a user tapping the button again after a failed
  // attempt), minted fresh if the intent flips, and cleared once the server
  // confirms it — so a dropped response can never double the mutation.
  final _followKey = _IntentKey();
  final _blockKey = _IntentKey();
  final _muteKey = _IntentKey();

  Future<void> follow() => _mutate(
    keyOf: () => _followKey.keyFor(true, _uuid),
    onSuccess: _followKey.clear,
    optimistic: (r) => r.updated(
      followState: targetIsPrivate
          ? graph.FollowState.FOLLOW_STATE_REQUESTED
          : graph.FollowState.FOLLOW_STATE_FOLLOWING,
    ),
    call: (key) => _graphRepository.follow(userId: userId, idempotencyKey: key),
  );

  Future<void> unfollow() => _mutate(
    keyOf: () => _followKey.keyFor(false, _uuid),
    onSuccess: _followKey.clear,
    optimistic: (r) =>
        r.updated(followState: graph.FollowState.FOLLOW_STATE_NONE),
    call: (key) =>
        _graphRepository.unfollow(userId: userId, idempotencyKey: key),
  );

  Future<void> block() => _mutate(
    keyOf: () => _blockKey.keyFor(true, _uuid),
    onSuccess: _blockKey.clear,
    optimistic: (r) => r.updated(
      blocking: true,
      followState: graph.FollowState.FOLLOW_STATE_NONE,
    ),
    call: (key) => _graphRepository.block(userId: userId, idempotencyKey: key),
  );

  Future<void> unblock() => _mutate(
    keyOf: () => _blockKey.keyFor(false, _uuid),
    onSuccess: _blockKey.clear,
    optimistic: (r) => r.updated(blocking: false),
    call: (key) =>
        _graphRepository.unblock(userId: userId, idempotencyKey: key),
  );

  Future<void> mute() => _mutate(
    keyOf: () => _muteKey.keyFor(true, _uuid),
    onSuccess: _muteKey.clear,
    optimistic: (r) => r.updated(muting: true),
    call: (key) => _graphRepository.mute(userId: userId, idempotencyKey: key),
  );

  Future<void> unmute() => _mutate(
    keyOf: () => _muteKey.keyFor(false, _uuid),
    onSuccess: _muteKey.clear,
    optimistic: (r) => r.updated(muting: false),
    call: (key) => _graphRepository.unmute(userId: userId, idempotencyKey: key),
  );

  Future<void> _mutate({
    required String Function() keyOf,
    required void Function() onSuccess,
    required graph.Relationship Function(graph.Relationship current) optimistic,
    required Future<graph.Relationship> Function(String key) call,
  }) async {
    if (state.isUpdating) return;
    final previous = state.relationship;
    final key = keyOf();
    emit(
      state.copyWith(
        relationship: optimistic(previous),
        isUpdating: true,
        error: null,
      ),
    );
    try {
      final updated = await call(key);
      onSuccess();
      if (isClosed) return;
      emit(RelationshipState(relationship: updated));
    } on AppException catch (e) {
      // Roll back to the pre-optimistic relationship. Never auto-retry
      // DegradedModeException; the caller decides whether to
      // offer a manual retry, which reuses the same key via [keyOf].
      if (isClosed) return;
      emit(state.copyWith(relationship: previous, isUpdating: false, error: e));
    } catch (_) {
      // Not an AppException (e.g. the local drift write failed). Still roll
      // back and clear isUpdating, or the cubit would stay "updating" forever
      // (blocking retries and keeping anything waiting on it alive).
      if (isClosed) return;
      emit(
        state.copyWith(
          relationship: previous,
          isUpdating: false,
          error: const UnknownApiException('Something went wrong.'),
        ),
      );
    }
  }

  @override
  Future<void> close() async {
    await _changesSub?.cancel();
    return super.close();
  }
}

class _IntentKey {
  String? key;
  bool? intent;

  String keyFor(bool wanted, Uuid uuid) {
    if (key == null || intent != wanted) {
      key = uuid.v4();
      intent = wanted;
    }
    return key!;
  }

  void clear() {
    key = null;
    intent = null;
  }
}
