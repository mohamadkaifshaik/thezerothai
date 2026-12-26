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
///
/// Taps never get lost: one made while a call is in flight shows at once and
/// is sent when that call answers (last tap wins, so Follow, Unfollow,
/// Follow sends at most two calls and a tap back to the in-flight state
/// sends none), also when the page closes meanwhile. A failure rolls back to
/// what the server last confirmed.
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

  /// A tap made while another mutation is in flight. Only the latest is
  /// kept (last tap wins): it shows at once, runs once the in-flight call
  /// answers, and is dropped when that answer already matches it.
  _Op? _queued;

  /// What the in-flight call will show if the server agrees.
  graph.Relationship? _inFlightTarget;

  Future<void> _mutate({
    required String Function() keyOf,
    required void Function() onSuccess,
    required graph.Relationship Function(graph.Relationship current) optimistic,
    required Future<graph.Relationship> Function(String key) call,
  }) {
    final op = _Op(keyOf, onSuccess, optimistic, call);
    if (state.isUpdating) return _enqueue(op);
    // Completes when this tap's own call answers; a queued tap after it
    // runs on in the same loop.
    unawaited(_run(op));
    return op.done.future;
  }

  Future<void> _enqueue(_Op op) {
    final shown = state.relationship;
    final next = op.optimistic(shown);
    // A repeat of what is already on screen: nothing new to send.
    if (_same(next, shown)) return _queued?.done.future ?? Future.value();
    _queued?.done.complete();
    _queued = null;
    if (_inFlightTarget != null && _same(next, _inFlightTarget!)) {
      // Tapped back to what is already being sent: drop the queued flip.
      emit(state.copyWith(relationship: next, error: null));
      return Future.value();
    }
    _queued = op;
    emit(state.copyWith(relationship: next, error: null));
    return op.done.future;
  }

  Future<void> _run(_Op first) async {
    var op = first;
    var confirmed = state.relationship;
    while (true) {
      final target = op.optimistic(confirmed);
      _inFlightTarget = target;
      // Closed with a tap still waiting: it is sent all the same, unseen. A
      // Block must not be lost because the page was left.
      if (!isClosed) {
        emit(
          state.copyWith(relationship: target, isUpdating: true, error: null),
        );
      }
      try {
        final updated = await op.call(op.keyOf());
        op.onSuccess();
        confirmed = updated;
        final next = _queued;
        _queued = null;
        if (next == null || _same(next.optimistic(updated), updated)) {
          _inFlightTarget = null;
          if (!isClosed) emit(RelationshipState(relationship: updated));
          _complete(op);
          next?.done.complete();
          return;
        }
        _complete(op);
        op = next;
      } on AppException catch (e) {
        // Roll back to the last relationship the server confirmed, and drop
        // any queued tap: it was made on a state that never happened. Never
        // auto-retry; a manual retry reuses the same key via [keyOf].
        _fail(op, confirmed, e);
        return;
      } catch (_) {
        // Not an AppException (e.g. the local drift write failed). Still roll
        // back and clear isUpdating, or the cubit would stay "updating"
        // forever (blocking retries and keeping anything waiting alive).
        _fail(
          op,
          confirmed,
          const UnknownApiException('Something went wrong.'),
        );
        return;
      }
    }
  }

  void _fail(_Op op, graph.Relationship confirmed, AppException e) {
    _inFlightTarget = null;
    if (!isClosed) {
      emit(
        state.copyWith(relationship: confirmed, isUpdating: false, error: e),
      );
    }
    _complete(op);
    _dropQueued();
  }

  void _complete(_Op op) {
    if (!op.done.isCompleted) op.done.complete();
  }

  void _dropQueued() {
    _queued?.done.complete();
    _queued = null;
  }

  @override
  Future<void> close() async {
    await _changesSub?.cancel();
    return super.close();
  }
}

/// Same relationship on screen (protobuf `==` also compares which fields
/// were set, so an explicit `false` and an unset one would differ).
bool _same(graph.Relationship a, graph.Relationship b) =>
    a.followState == b.followState &&
    a.blocking == b.blocking &&
    a.muting == b.muting;

class _Op {
  _Op(this.keyOf, this.onSuccess, this.optimistic, this.call);

  final String Function() keyOf;
  final void Function() onSuccess;
  final graph.Relationship Function(graph.Relationship current) optimistic;
  final Future<graph.Relationship> Function(String key) call;
  final done = Completer<void>();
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
