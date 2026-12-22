part of 'device_keys_service.dart';

/// Sealed JSON ([KeyPruneRecord]).
const String kVaultSettingKeyPrune = 'keys.device.prune';

/// The first 32 hex characters of a package's SHA-256: its name in the key
/// directory.
String _packageId(Uint8List hash) =>
    DeviceKeysService._hex(Uint8List.sublistView(hash, 0, 16));

extension _KeyPackagePrune on DeviceKeysService {
  /// Deletes the private parts of packages the directory has not listed for
  /// [kKeyPruneAfter]: nobody can be given them any more, and no Welcome made
  /// with one can still come. Runs only where the device state has grown
  /// ([_pruneFrom]), and rarely.
  ///
  /// Best effort: whatever fails, nothing is deleted, and the run goes on to
  /// the pool. The new device state and the record are one transaction, so a
  /// run that is killed has either deleted and noted it, or done neither.
  Future<void> _pruneKeyPackages(
    SecureVault vault,
    String uid,
    String deviceId,
    void Function() check,
  ) async {
    if (!_pruneOn()) return;
    try {
      if (!await _inVault(vault, uid, _pruneDue)) return;
      check();
      final list = await _deadline(_repo.listMyKeyPackages(deviceId));
      check();
      if (!list.hasServerTime() ||
          list.keyPackageIds.length > kMaxKeyPackagePool) {
        return;
      }
      await _inVault(vault, uid, (v) => _pruneListed(v, list));
    } on _Cancelled {
      rethrow;
    } on AppException {
      // Offline, or not on for the user: the next run asks again.
    } on Object catch (_, stack) {
      _report('keyPrune', stack);
    }
  }

  Future<T> _inVault<T>(
    SecureVault vault,
    String uid,
    Future<T> Function(SecureVault v) body,
  ) => _session.runWrite((v) async {
    if (!identical(v, vault) || _currentUid() != uid) {
      throw const _Cancelled();
    }
    return body(v);
  });

  Future<bool> _pruneDue(SecureVault v) async {
    final state = await v.deviceState();
    if (state == null || state.length < _pruneFrom) return false;
    // A batch the server may not have yet is not missing.
    final pending = await v.setting(kVaultSettingPendingUpload);
    final nowMicros = _now().microsecondsSinceEpoch;
    if (pending != null &&
        !PendingUpload.decode(pending, nowMicros: nowMicros).isEmpty) {
      return false;
    }
    final last = KeyPruneRecord.decode(await v.setting(kVaultSettingKeyPrune))
        .checkedMicros;
    final every = state.length >= _stateSoftLimit
        ? kKeyPruneEveryWhenFull
        : kKeyPruneEvery;
    return last > nowMicros || nowMicros - last >= every.inMicroseconds;
  }

  Future<void> _pruneListed(
    SecureVault v,
    pb.ListMyKeyPackagesResponse list,
  ) async {
    final state = await v.deviceState();
    if (state == null) return;
    final engine = _engine();
    final held = {
      for (final p in (await engine.pruneKeyPackages(state)).keyPackages)
        _packageId(p.hash): p.hash,
    };
    final plan = planKeyPrune(
      KeyPruneRecord.decode(await v.setting(kVaultSettingKeyPrune)),
      held: held.keys.toSet(),
      listed: {
        ...list.keyPackageIds,
        if (list.lastResortId.isNotEmpty) list.lastResortId,
      },
      serverMicros: list.serverTime.toDateTime().microsecondsSinceEpoch,
      deviceMicros: _now().microsecondsSinceEpoch,
      after: kKeyPruneAfter,
    );
    final pruned = plan.due.isEmpty
        ? null
        : await engine.pruneKeyPackages(
            state,
            delete: [for (final id in plan.due) held[id]!],
          );
    await v.transaction((tx) async {
      if (pruned != null) await tx.putDeviceState(pruned.deviceState);
      await tx.putSetting(kVaultSettingKeyPrune, plan.record.encode());
    });
  }
}
