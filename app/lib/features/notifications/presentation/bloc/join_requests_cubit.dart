import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import '../../../../gen/dzeroth/notifications/v1/notifications.pb.dart' as pb;
import '../../../../gen/dzeroth/notifications/v1/notifications.pbenum.dart';
import '../../../beacons/data/beacons_repository.dart';
import '../../../beacons/domain/beacon_text_rules.dart' show isBeaconId;
import '../../data/notifications_store.dart' show NotificationEntry;

/// One person's request to join one plan.
typedef JoinRequestKey = (String beaconId, String userId);

/// The request a row is about, or null when it is not one.
JoinRequestKey? joinRequestOf(pb.Notification n) =>
    n.type == NotificationType.NOTIFICATION_TYPE_BEACON_REQUEST &&
        isBeaconId(n.beaconId) &&
        n.actor.userId.isNotEmpty
    ? (n.beaconId, n.actor.userId)
    : null;

/// Where a request stands, as the row shows it.
enum JoinRequestStatus {
  /// Waiting for the viewer: Decline and Accept.
  open,

  /// An answer is on its way.
  answering,
  accepted,
  declined,

  /// No longer there: withdrawn, or answered before. The row has no control.
  closed,

  /// Not known (the list did not load, or is longer than one page): the row
  /// links to the plan's People page instead.
  unknown,
}

@immutable
class JoinRequest {
  const JoinRequest(this.status, {this.note = ''});

  final JoinRequestStatus status;

  /// What the person wrote with the request.
  final String note;

  JoinRequest to(JoinRequestStatus status) => JoinRequest(status, note: note);

  @override
  bool operator ==(Object other) =>
      other is JoinRequest && other.status == status && other.note == note;

  @override
  int get hashCode => Object.hash(status, note);
}

/// Answers requests to join the viewer's plans from their notification.
///
/// A page of rows asks once per plan for its open requests
/// (`ListParticipants`, at most [_atOnce] at a time): it tells which requests
/// are still open, and brings their notes. A failed ask is tried again with
/// the next page.
class JoinRequestsCubit extends Cubit<Map<JoinRequestKey, JoinRequest>> {
  JoinRequestsCubit({required BeaconsRepository repository})
    : _repository = repository,
      super(const {});

  static const _atOnce = 4;
  static const _pageSize = 50;
  static const _uuid = Uuid();

  final BeaconsRepository _repository;
  final Set<JoinRequestKey> _asked = {};
  final Map<(JoinRequestKey, bool), String> _keys = {};

  Future<void> resolve(
    Iterable<NotificationEntry> entries, {
    bool retryFailed = true,
  }) async {
    final wanted = <String, List<JoinRequestKey>>{};
    for (final entry in entries) {
      final key = entry.isGap ? null : joinRequestOf(entry.value!);
      if (key == null || _asked.contains(key)) continue;
      if (!retryFailed && state.containsKey(key)) continue;
      _asked.add(key);
      (wanted[key.$1] ??= []).add(key);
    }
    final plans = wanted.entries.toList();
    for (var i = 0; i < plans.length && !isClosed; i += _atOnce) {
      await Future.wait([
        for (final plan in plans.skip(i).take(_atOnce))
          _load(plan.key, plan.value),
      ]);
    }
  }

  Future<void> _load(String beaconId, List<JoinRequestKey> keys) async {
    try {
      final page = await _repository.listParticipants(
        beaconId: beaconId,
        filter: beacons.ParticipantFilter.PARTICIPANT_FILTER_REQUESTED,
        limit: _pageSize,
      );
      final notes = {
        for (final p in page.participants) p.user.userId: p.note.trim(),
      };
      _put({
        for (final key in keys)
          key: notes.containsKey(key.$2)
              ? JoinRequest(JoinRequestStatus.open, note: notes[key.$2]!)
              : JoinRequest(
                  page.nextPageToken.isEmpty
                      ? JoinRequestStatus.closed
                      : JoinRequestStatus.unknown,
                ),
      });
    } on AppException catch (error) {
      // Not the viewer's plan any more, or gone: nothing to answer.
      final gone =
          error is NotFoundException ||
          error is CommunityForbiddenException ||
          error is StateConflictException;
      if (!gone) _asked.removeAll(keys);
      _put({
        for (final key in keys)
          key: JoinRequest(
            gone ? JoinRequestStatus.closed : JoinRequestStatus.unknown,
          ),
      });
    }
  }

  /// Sends the answer. Null when the server took it, else why it did not:
  /// the request is open again, or closed when it was no longer there.
  Future<AppException?> answer(
    JoinRequestKey key, {
    required bool accept,
  }) async {
    final request = state[key];
    if (request?.status != JoinRequestStatus.open) return null;
    _put({key: request!.to(JoinRequestStatus.answering)});
    final id = _keys.putIfAbsent((key, accept), _uuid.v4);
    try {
      await _repository.respondToJoinRequest(
        idempotencyKey: id,
        beaconId: key.$1,
        userId: key.$2,
        accept: accept,
      );
      _keys.remove((key, accept));
      _put({
        key: request.to(
          accept ? JoinRequestStatus.accepted : JoinRequestStatus.declined,
        ),
      });
      return null;
    } on AppException catch (error) {
      final gone =
          error is StateConflictException && error.reason == 'not_requested';
      _put({
        key: request.to(
          gone ? JoinRequestStatus.closed : JoinRequestStatus.open,
        ),
      });
      return error;
    }
  }

  void _put(Map<JoinRequestKey, JoinRequest> changes) {
    if (!isClosed) emit({...state, ...changes});
  }
}
