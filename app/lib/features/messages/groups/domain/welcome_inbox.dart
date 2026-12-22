part of 'group_crypto.dart';

/// Serializes welcome admission. Durable joins precede asynchronous acknowledgements.
class _WelcomeInbox {
  _WelcomeInbox(
    this._store,
    this._engine,
    this._api,
    this._newKey,
    this._ackDelay,
  );
  final GroupStateStore _store;
  final CryptoEngine Function() _engine;
  final GroupApi _api;
  final Future<String> Function() _newKey;
  final KeyedMutex _locks = KeyedMutex();
  static const String _welcomeLock = '\u0000welcomes';
  final Future<void> Function(Duration) _ackDelay;
  int _session = 0;
  final _acking = <String>{};
  final _refused = <String>{};

  void clearSession() {
    _session++;
    _acking.clear();
    _refused.clear();
  }

  // The join has already committed. Never hold the welcome lock or delay
  // message sync while the server acknowledges it. Reuse the batch key.
  Future<void> _ack(String deviceId, List<String> ids, int session) async {
    try {
      final request = pb.AckGroupWelcomesRequest(
        idempotencyKey: await _newKey(),
        deviceId: deviceId,
        ids: ids,
      );
      for (
        var attempt = 0;
        attempt <= kGroupUnknownOutcomeRetries && session == _session;
        attempt++
      ) {
        try {
          await _api.ackWelcomes(request);
          return;
        } on AppException catch (error) {
          if (session != _session) return;
          if (error is! NetworkException &&
              error is! ScreeningUnavailableException &&
              !(error is RateLimitedException && !error.isDaily)) {
            if (error is ValidationException || error is NotFoundException) {
              _refused.addAll(ids);
            }
            return;
          }
          if (attempt == kGroupUnknownOutcomeRetries) return;
          final delay = Duration(seconds: 1 << attempt);
          final minimum = switch (error) {
            RateLimitedException() => error.retryAfter,
            ScreeningUnavailableException() => error.retryAfter,
            _ => null,
          };
          await _ackDelay(minimum != null && minimum > delay ? minimum : delay);
        }
      }
    } catch (_) {
      // Leave the welcome on the server for a later pass.
    } finally {
      if (session == _session) _acking.removeAll(ids);
    }
  }

  /// Joins every group this device was welcomed to and acknowledges the
  /// welcomes. Returns the groups joined.
  ///
  /// A group this device already has a state for: a welcome that is no news is
  /// acknowledged; one that is (the next generation, or for a state stopped at
  /// a commit it cannot apply) waits on the server, unless the group is
  /// [replace], whose state it replaces.
  Future<List<String>> join(
    Future<GroupDevice> Function() deviceForSession, {
    String? replace,
  }) {
    final session = _session;
    return _locks.run(_welcomeLock, () async {
      if (session != _session) return <String>[];
      final device = await deviceForSession();
      final deviceId = utf8.decode(device.id);
      if (session != _session) return <String>[];
      final resp = await _api.listWelcomes(deviceId);
      if (session != _session) return [];
      _refused.retainAll(resp.welcomes.map((w) => w.id));
      final joined = <String>[];
      final done = <String>{};
      for (final w in resp.welcomes) {
        if (session != _session) return <String>[];
        if (done.contains(w.id) ||
            _acking.contains(w.id) ||
            _refused.contains(w.id)) {
          continue;
        }
        var shouldAck = false;
        var didJoin = false;
        try {
          await _store.write(() async {
            // Check inside the write transaction to avoid TOCTOU with concurrent
            // sync/leave operations.
            final old = await _store.group(w.groupId);
            final generation = w.mlsGeneration.toInt();
            if (old != null) {
              final joins = MlsPair(generation, w.mlsEpoch.toInt() + 1);
              final news =
                  joins.compareTo(MlsPair(old.generation, old.epoch)) > 0 &&
                  (generation > old.generation ||
                      await _store.repair(w.groupId) != null);
              if (!news) shouldAck = true;
              if (!news || w.groupId != replace) return;
            }
            final fresh = await deviceForSession();
            final res = await _engine().joinFromWelcome(
              fresh.state,
              Uint8List.fromList(w.welcome),
            );
            if (session != _session) return;
            await _store.putDeviceState(res.deviceState);
            await _store.putGroup(
              GroupLocal(
                groupId: w.groupId,
                generation: generation,
                epoch: res.epoch,
                state: res.groupState,
                afterEpoch: w.mlsEpoch.toInt(),
                sinceToken: old?.sinceToken ?? '',
              ),
            );
            await _store.putRepair(w.groupId, null);
            didJoin = true;
          });
          if (didJoin) {
            joined.add(w.groupId);
            shouldAck = true;
          }
        } on MlsException catch (e) {
          // Only acknowledge permanently unusable welcomes; keep welcomes on
          // transient engine failures (deadline, unavailable, internal) so the
          // next pass can retry.
          if (_isPermanentWelcomeError(e.code)) {
            shouldAck = true;
          }
        }
        if (shouldAck) done.add(w.id);
      }
      final accepted = done.toList();
      for (var i = 0; i < accepted.length; i += 50) {
        final ids = accepted.sublist(
          i,
          i + 50 > accepted.length ? accepted.length : i + 50,
        );
        if (session != _session) return <String>[];
        _acking.addAll(ids);
        unawaited(_ack(deviceId, ids, session));
      }
      return joined;
    });
  }

  static bool _isPermanentWelcomeError(MlsErrorCode code) => switch (code) {
    MlsErrorCode.badInput ||
    MlsErrorCode.corruptState ||
    MlsErrorCode.wrongEpoch ||
    MlsErrorCode.evicted ||
    MlsErrorCode.duplicate => true,
    MlsErrorCode.pendingCommit ||
    MlsErrorCode.noPendingCommit ||
    MlsErrorCode.ownLeaf ||
    MlsErrorCode.internal ||
    MlsErrorCode.deadline ||
    MlsErrorCode.unavailable => false,
  };
}
