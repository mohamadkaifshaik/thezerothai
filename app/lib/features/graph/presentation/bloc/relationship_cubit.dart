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
    kind: _OpKind.follow,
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
    kind: _OpKind.follow,
    keyOf: () => _followKey.keyFor(false, _uuid),
    onSuccess: _followKey.clear,
    optimistic: (r) =>
        r.updated(followState: graph.FollowState.FOLLOW_STATE_NONE),
    call: (key) =>
        _graphRepository.unfollow(userId: userId, idempotencyKey: key),
  );

  Future<void> block() => _mutate(
    kind: _OpKind.block,
    keyOf: () => _blockKey.keyFor(true, _uuid),
    onSuccess: _blockKey.clear,
    optimistic: (r) => r.updated(
      blocking: true,
      followState: graph.FollowState.FOLLOW_STATE_NONE,
    ),
    call: (key) => _graphRepository.block(userId: userId, idempotencyKey: key),
  );

  Future<void> unblock() => _mutate(
    kind: _OpKind.block,
    keyOf: () => _blockKey.keyFor(false, _uuid),
    onSuccess: _blockKey.clear,
    optimistic: (r) => r.updated(blocking: false),
    call: (key) =>
        _graphRepository.unblock(userId: userId, idempotencyKey: key),
  );

  Future<void> mute() => _mutate(
    kind: _OpKind.mute,
    keyOf: () => _muteKey.keyFor(true, _uuid),
    onSuccess: _muteKey.clear,
    optimistic: (r) => r.updated(muting: true),
    call: (key) => _graphRepository.mute(userId: userId, idempotencyKey: key),
  );

  Future<void> unmute() => _mutate(
    kind: _OpKind.mute,
    keyOf: () => _muteKey.keyFor(false, _uuid),
    onSuccess: _muteKey.clear,
    optimistic: (r) => r.updated(muting: false),
    call: (key) => _graphRepository.unmute(userId: userId, idempotencyKey: key),
  );

  /// The taps made while another mutation is in flight, in order, the latest
  /// of each kind (last tap wins; a mute does not replace an unfollow). They
  /// show at once, run once the in-flight call answers, and are dropped when
  /// that answer already matches them.
  final List<_Op> _queued = [];

  /// What the in-flight call will show if the server agrees.
  graph.Relationship? _inFlightTarget;

  /// What [on] will be once every queued tap has run.
  graph.Relationship _afterQueue(graph.Relationship on) =>
      _queued.fold(on, (shown, op) => op.optimistic(shown));

  Future<void> _mutate({
    required _OpKind kind,
    required String Function() keyOf,
    required void Function() onSuccess,
    required graph.Relationship Function(graph.Relationship current) optimistic,
    required Future<graph.Relationship> Function(String key) call,
  }) {
    final op = _Op(kind, keyOf, onSuccess, optimistic, call);
    if (state.isUpdating) return _enqueue(op);
    // Completes when this tap's own call answers; a queued tap after it
    // runs on in the same loop.
    unawaited(_run(op));
    return op.done.future;
  }

  Future<void> _enqueue(_Op op) {
    final shown = state.relationship;
    // A repeat of what is already on screen: nothing new to send.
    if (_same(op.optimistic(shown), shown)) {
      return _queued.lastOrNull?.done.future ?? Future.value();
    }
    _queued.removeWhere((queued) {
      if (queued.kind != op.kind) return false;
      _complete(queued);
      return true;
    });
    final before = _afterQueue(_inFlightTarget ?? shown);
    final next = op.optimistic(before);
    emit(state.copyWith(relationship: next, error: null));
    // Tapped back to what is already being sent: the queued flip is gone.
    if (_same(next, before)) return Future.value();
    _queued.add(op);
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
          state.copyWith(
            relationship: _afterQueue(target),
            isUpdating: true,
            error: null,
          ),
        );
      }
      try {
        final updated = await op.call(op.keyOf());
        op.onSuccess();
        confirmed = updated;
        // A tap the server's answer already matches is not sent.
        while (_queued.isNotEmpty &&
            _same(_queued.first.optimistic(updated), updated)) {
          _complete(_queued.removeAt(0));
        }
        if (_queued.isEmpty) {
          _inFlightTarget = null;
          if (!isClosed) emit(RelationshipState(relationship: updated));
          _complete(op);
          return;
        }
        _complete(op);
        op = _queued.removeAt(0);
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
    _queued
      ..forEach(_complete)
      ..clear();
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

/// What a tap is about; the latest of a kind replaces an earlier one.
enum _OpKind { follow, block, mute }

class _Op {
  _Op(this.kind, this.keyOf, this.onSuccess, this.optimistic, this.call);

  final _OpKind kind;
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
