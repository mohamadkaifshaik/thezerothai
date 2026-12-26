import 'dart:async';
import 'dart:convert';
import 'dart:ui' show AppLifecycleState;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:uuid/uuid.dart';

import '../../../core/crypto/crypto_engine.dart';
import '../../../core/crypto/crypto_types.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/vault/secure_vault.dart';
import '../../../core/vault/vault_session.dart';
import '../../../core/vault/vault_status.dart' show VaultCorruptException;
import '../../../gen/dzeroth/keys/v1/keys.pb.dart' as pb;
import '../data/keys_repository.dart';
import 'device_write_proof.dart';
import 'key_batch_day.dart';
import 'key_limits.dart';
import 'key_prune_record.dart';
import 'pending_device_removals.dart';
import 'pending_upload.dart';

export 'key_limits.dart';

part 'device_keys_elsewhere.dart';
part 'device_keys_upkeep.dart';
part 'key_package_batches.dart';
part 'key_package_prune.dart';

/// The last-resort package is replaced once it is this old.
const Duration kLastResortMaxAge = Duration(days: 30);

/// RegisterKeyDevice is called again (even with a full pool) once the last
/// successful register or upload is this old: the server drops a device
/// from lookups 30 days after it was last seen (keys.proto).
const Duration kDeviceStayActiveAfter = Duration(days: 7);

/// A run starts at most once per this interval (apart from sign-in, a new
/// vault and a failed sign-out).
const Duration kDeviceKeysRunInterval = Duration(hours: 1);

/// How often the periodic check looks at [kDeviceKeysRunInterval].
const Duration kDeviceKeysTickPeriod = Duration(minutes: 15);

/// How long the sign-out removal waits for RemoveKeyDevice (inside the auth
/// bloc's 3 s budget); the RPC itself may keep running.
const Duration kDeviceKeysRemoveTimeout = Duration(seconds: 2);

/// How long signing a key write may take (Keys audit K-2) before it is sent
/// without its proof; kept well inside [kDeviceKeysRemoveTimeout].
const Duration kDeviceWriteSignTimeout = Duration(milliseconds: 500);

/// The same for an upload, which nobody waits for: a slow phone, or a web
/// worker that is still starting, gets to sign.
const Duration kDeviceUploadSignTimeout = Duration(seconds: 5);

/// How long a failed sign-out waits for a removal still in flight before it
/// registers the device again.
const Duration kDeviceKeysRemovalWait = Duration(seconds: 30);

/// The back-off after RATE_LIMITED when the server sent no retry hint.
const Duration kDeviceKeysRateLimitFallback = Duration(minutes: 1);

/// The client deadline on ListMyKeyDevices, RegisterKeyDevice and
/// UploadKeyPackages. A call past it is an unknown outcome (handled like a
/// network error); without it a hung call would block every later run,
/// including the next user's (runs are chained, single flight).
const Duration kDeviceKeysRpcTimeout = Duration(seconds: 30);

/// Whether the app is in the foreground, from the binding: `resumed`. On
/// the web a null state also counts (the engine starts `resumed` and
/// reports `inactive` on blur and `hidden` when the tab is hidden; before
/// the first report the framework may not have a state yet). On Android a
/// null state (no lifecycle report yet) is not the foreground.
bool deviceKeysForegroundFromBinding() {
  final state = SchedulerBinding.instance.lifecycleState;
  if (state == null) return kIsWeb;
  return state == AppLifecycleState.resumed;
}

/// Vault setting keys (stored in clear: no uid, no device id in them). The
/// values are sealed by the vault.
const String kVaultSettingDeviceSignatureKey = 'keys.device.signatureKey';

/// Microseconds since the epoch (UTF-8 decimal) of the last successful
/// RegisterKeyDevice or UploadKeyPackages; "0" = never.
const String kVaultSettingDeviceLastSeen = 'keys.device.lastSeenMicros';

/// Microseconds since the epoch (UTF-8 decimal) of the last-resort package
/// the server accepted; "0" = none.
const String kVaultSettingLastResortAt = 'keys.device.lastResortMicros';

/// A generated batch whose upload is not confirmed: sealed JSON
/// {"v":1,"oneTime":[base64...],"lastResort":base64|null,"lastResortAt":micros|null,"countBefore":n,"outcome":"failed"|"unknown"}.
/// `lastResortAt` is when the last-resort package was generated (null with
/// no last-resort package).
/// A record with no packages = none saved. The private parts of its
/// packages are already in the device state ([PendingUpload]).
const String kVaultSettingPendingUpload = 'keys.device.pendingUpload';

/// Plan 5a Task 12 (R17): one byte, 0x01 = this device was removed from the
/// account on another device (the key directory answered DEVICE_REMOVED to
/// its RegisterKeyDevice or UploadKeyPackages), 0x00 or absent = not. Set
/// only by that answer (brief amendment 1: an absence from a list is never
/// proof). Cleared by [kRemovedElsewhereListedAgain] listed answers or by
/// "set up again" ([DeviceKeysService.recreateDevice]).
const String kVaultSettingRemovedElsewhere = 'keys.device.removedElsewhere';

/// Security read M5: consecutive successful ListMyKeyDevices answers that
/// list this device with its key, while removed elsewhere, that clear
/// [kVaultSettingRemovedElsewhere]. An answer that lacks it resets the
/// count; a failed call neither counts nor resets. Memory only.
const int kRemovedElsewhereListedAgain = 2;

/// Builds the periodic check (injected so tests drive it by hand).
typedef DeviceKeysTimerFactory = Timer Function(
  Duration period,
  void Function() onTick,
);

enum DeviceKeysPhase {
  idle,
  ready,
  deviceLimitReached,
  failed,
  dormant,
  removedElsewhere,
}

/// Where this device stands in the key directory. [idle]: nothing to do or
/// not allowed now (no vault, signed out, cancelled, or the flag is not on
/// and the vault holds no device); [dormant]: a device exists in the vault
/// and the flag is not on: nothing is sent, nothing is generated; [ready]: the
/// device is registered with a full pool; [deviceLimitReached]: the user
/// has 5 devices and must remove one (UI in a later plan); failed: the last
/// attempt failed, [retryable] when a later attempt (hourly or on resume)
/// may succeed; [removedElsewhere]: the key directory answered
/// DEVICE_REMOVED to this device's Register or Upload (the user removed it
/// from another device, Plan 5a Task 12): runs are read only from then on,
/// and nothing is deleted until the user chooses "set up again".
///
/// The text form (pinned by `test/guards/vault_guard_test.dart`) leaves
/// [localRecordUnusable] out; equality includes it.
@immutable
class DeviceKeysStatus {
  const DeviceKeysStatus._(this.phase)
    : retryable = false,
      localRecordUnusable = false;
  const DeviceKeysStatus.failed({
    required this.retryable,
    this.localRecordUnusable = false,
  }) : phase = DeviceKeysPhase.failed;

  static const idle = DeviceKeysStatus._(DeviceKeysPhase.idle);
  static const ready = DeviceKeysStatus._(DeviceKeysPhase.ready);
  static const dormant = DeviceKeysStatus._(DeviceKeysPhase.dormant);
  static const deviceLimitReached = DeviceKeysStatus._(
    DeviceKeysPhase.deviceLimitReached,
  );
  static const removedElsewhere = DeviceKeysStatus._(
    DeviceKeysPhase.removedElsewhere,
  );

  final DeviceKeysPhase phase;
  final bool retryable;

  /// Security read M5: true ONLY when the vault's own device record cannot
  /// be used (a device row of another shape, no state or no key) or does
  /// not open ([VaultCorruptException]): a local fact. False for every
  /// server answer (a VALIDATION refusal is `failed(retryable: false)` with
  /// this false), so 5b offers the vault reset only for a local fact.
  final bool localRecordUnusable;

  @override
  bool operator ==(Object other) =>
      other is DeviceKeysStatus &&
      other.phase == phase &&
      other.retryable == retryable &&
      other.localRecordUnusable == localRecordUnusable;

  @override
  int get hashCode => Object.hash(phase, retryable, localRecordUnusable);

  @override
  String toString() => phase == DeviceKeysPhase.failed
      ? 'DeviceKeysStatus.failed(retryable: $retryable)'
      : 'DeviceKeysStatus.${phase.name}';
}

/// A device-keys step failed unexpectedly. Names the step only: never a
/// device id, a key, a package, state or the original message.
class DeviceKeysError implements Exception {
  const DeviceKeysError(this.step);

  final String step;

  @override
  String toString() => 'DeviceKeysError($step)';
}

/// The run stopped because its vault, its user or its purpose went away.
class _Cancelled implements Exception {
  const _Cancelled();
}

/// The vault holds a device row this service cannot use (an id of another
/// shape, no state, no public key).
class _DeviceUnusable implements Exception {
  const _DeviceUnusable();
}

/// This device as the vault holds it.
class _Local {
  const _Local({
    required this.id,
    required this.signatureKey,
    required this.created,
    required this.lastSeenMicros,
    required this.lastResortMicros,
  });

  final String id;
  final Uint8List signatureKey;

  /// Created by this run (never registered yet).
  final bool created;
  final int lastSeenMicros;
  final int lastResortMicros;
}

/// Gives this install an encryption device, publishes it in the key
/// directory and keeps its pool of one-time key packages topped up.
///
/// **Device id.** 16 bytes from [CryptoEngine.randomBytes], written as 32
/// lower-case hex characters: valid for the server's `[A-Za-z0-9_-]{16,64}`
/// for every value. The SAME string goes to the server (`device_id`) and,
/// as its UTF-8 bytes, to [CryptoEngine.createDevice] and the vault: the
/// MLS credential carries exactly those bytes, so a peer can compare a
/// credential with the directory entry byte for byte. Never derived from
/// the uid or any other identifier. A vault without a device (first run, a
/// confirmed key loss, an emptied vault, a reset) gets a NEW id.
///
/// **Order.** id + state + public key in ONE vault transaction, then
/// RegisterKeyDevice; generated packages' device state persisted, then
/// UploadKeyPackages. A package whose private part was never saved never
/// reaches the server.
///
/// **Session.** Driven by [onVaultReady] (the [VaultSession] hook, outside
/// its queue). The vault it is handed may already be closed or replaced:
/// every write goes through [VaultSession.runWrite] and first checks that
/// the session's vault is still that vault and the signed-in uid unchanged;
/// the same is checked after every RPC. Otherwise the run stops quietly. No
/// queued session method is ever awaited from here.
///
/// **Serialisation.** Engine calls and vault writes run inside
/// [VaultSession.runWrite] (the session's single mutex key per uid); RPCs
/// run outside it. Concurrent [ensureReady] calls share one run.
///
/// **Cadence.** At sign-in (a new vault), then at most once an hour on
/// resume ([onAppResumed]) or the periodic check (foreground only);
/// RATE_LIMITED backs off by the server's hint, for that user only. Every
/// list/register/upload has a client deadline ([kDeviceKeysRpcTimeout]).
/// Never loops.
///
/// Nothing here logs ids, keys, packages or state; unexpected failures go
/// to `onUnexpectedError` as [DeviceKeysError] (a step name).
class DeviceKeysService {
  DeviceKeysService({
    required VaultSession session,
    required KeysRepository repository,
    required CryptoEngine Function() engine,
    required String? Function() currentUid,
    DateTime Function() now = DateTime.now,
    DeviceKeysTimerFactory? periodicTimer,
    String Function()? newIdempotencyKey,
    Duration removeTimeout = kDeviceKeysRemoveTimeout,
    Duration rpcTimeout = kDeviceKeysRpcTimeout,
    bool Function() isForeground = deviceKeysForegroundFromBinding,
    void Function(Object error, StackTrace stack)? onUnexpectedError,
    PendingDeviceRemovals? pendingRemovals,
    int deviceStateSoftLimit = kDeviceStateSoftLimit,
    int deviceStateHardLimit = kDeviceStateHardLimit,
    bool Function() pruneOn = _never,
    int pruneFrom = kKeyPruneFrom,
  }) : _session = session,
       _stateSoftLimit = deviceStateSoftLimit,
       _stateHardLimit = deviceStateHardLimit,
       _pruneOn = pruneOn,
       _pruneFrom = pruneFrom,
       _pendingRemovals = pendingRemovals,
       _repo = repository,
       _engine = engine,
       _currentUid = currentUid,
       _now = now,
       _periodic = periodicTimer ?? _defaultPeriodic,
       _newKey = newIdempotencyKey ?? _uuid,
       _removeTimeout = removeTimeout,
       _rpcTimeout = rpcTimeout,
       _isForeground = isForeground,
       _onUnexpectedError = onUnexpectedError {
    // Fix round 1, N1: the listenable follows the open vault, so it never
    // says "removed elsewhere" with no vault open.
    session.status.addListener(_followVault);
  }

  void _followVault() {
    if (_removedFact.value && !removedElsewhere) _removedFact.value = false;
    // Final round 3 (CR Nit 5): the set-up-again latch goes with its vault.
    if (!identical(_settingUpVault, _session.vault)) _settingUpVault = null;
  }

  static Timer _defaultPeriodic(Duration period, void Function() onTick) =>
      Timer.periodic(period, (_) => onTick());

  static String _uuid() => const Uuid().v4();

  final VaultSession _session;
  final KeysRepository _repo;
  final CryptoEngine Function() _engine;
  final String? Function() _currentUid;
  final DateTime Function() _now;
  final DeviceKeysTimerFactory _periodic;
  final String Function() _newKey;
  final Duration _removeTimeout;
  final Duration _rpcTimeout;
  final bool Function() _isForeground;
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;

  /// Auth audit P3-5: sign-out removals not yet confirmed, sent again at the
  /// next sign-in of the same account here. Null: not kept (tests, rigs).
  final PendingDeviceRemovals? _pendingRemovals;

  /// The uid of the last vault [onVaultReady] saw: the back-off state below
  /// ([_notBefore], [_forceRegister]) belongs to that user only.
  String? _readyUid;
  final ValueNotifier<DeviceKeysStatus> _status = ValueNotifier(
    DeviceKeysStatus.idle,
  );

  /// The run in flight (single flight) and the vault it is for.
  Future<void>? _run;
  SecureVault? _runVault;

  /// The vault and time of the last successful run.
  SecureVault? _successVault;
  DateTime? _lastSuccess;

  /// When the last run that passed every gate started.
  DateTime? _lastAttempt;

  /// No run before this (RATE_LIMITED).
  DateTime? _notBefore;

  /// The vault for which nothing is retried (device limit, key mismatch)
  /// until a new vault opens.
  SecureVault? _latchedVault;

  /// The latch was set for the device limit (LIMIT_REACHED `key_devices`),
  /// the only one [retryNow] clears.
  bool _latchedForLimit = false;

  /// Task 12: the vault whose device was removed elsewhere (its
  /// [kVaultSettingRemovedElsewhere] reads 0x01), and the listed answers
  /// counted toward clearing it (M5).
  SecureVault? _removedVault;

  /// The vault whose marker was read and says "not removed" (fix wave 3).
  SecureVault? _clearVault;

  /// The vault "set up again" is running for (fix wave 6).
  SecureVault? _settingUpVault;
  int _listedAgain = 0;
  final ValueNotifier<bool> _removedFact = ValueNotifier(false);
  final _reportedPending = Expando<bool>();

  /// Vaults whose refused device proof (Keys audit K-2) was reported.
  final _reportedProof = Expando<bool>();

  /// Keys audit K-3: the device state sizes past which generation shrinks
  /// ([kDeviceStateSoftLimit]) or stops ([kDeviceStateHardLimit]), and the
  /// vaults whose full state was already reported (`stateFull`, once each).
  final int _stateSoftLimit;
  final int _stateHardLimit;

  /// Whether `key_prune` is on for the user, and the device state size from
  /// which it does something ([kKeyPruneFrom]).
  final bool Function() _pruneOn;
  final int _pruneFrom;
  static bool _never() => false;
  final _reportedStateFull = Expando<bool>();

  /// A sign-out removal started (and for which vault); every run stops
  /// before publishing anything, and a run whose registration or upload
  /// raced it removes the device again.
  bool _removing = false;
  SecureVault? _removingVault;
  int _removalEpoch = 0;

  /// The last RemoveKeyDevice RPC (not its timed wait).
  Future<void>? _removalRpc;

  /// Register on the next run whatever the stored time says (after a failed
  /// sign-out, or an upload refused as NOT_FOUND).
  bool _forceRegister = false;

  Timer? _timer;
  bool _disposed = false;

  ValueListenable<DeviceKeysStatus> get status => _status;

  /// Task 12 (R17): true once the key directory answered DEVICE_REMOVED to
  /// this device's Register or Upload, for the open vault (persisted in
  /// [kVaultSettingRemovedElsewhere], so it survives a restart). While it
  /// holds every run is read only (one ListMyKeyDevices, no register, no
  /// upload). Nothing is deleted until the user chooses "set up again"
  /// ([recreateDevice], through `DeviceReset.setUpAgain`). Synchronous
  /// after [onVaultReady]; false with no vault. The pipeline's seams take
  /// [stopsPipeline], not this.
  bool get removedElsewhere =>
      _removedVault != null && identical(_removedVault, _session.vault);

  /// Fix wave 3 (SA M3): the fact for the open vault, failing closed.
  RemovedElsewhere get removedElsewhereState {
    final v = _session.vault;
    if (v != null && identical(_removedVault, v)) {
      return RemovedElsewhere.removed;
    }
    if (v != null && identical(_clearVault, v)) {
      return RemovedElsewhere.notRemoved;
    }
    return RemovedElsewhere.unknown;
  }

  /// The pipeline's fact: pass this getter, as the same fact, to every
  /// `removedElsewhere` seam (crypto, receiver, starter, sender, commit
  /// runner, upkeep, removal queue). True unless the open vault's marker
  /// was read and says "not removed".
  bool get stopsPipeline =>
      removedElsewhereState != RemovedElsewhere.notRemoved;

  /// [removedElsewhere] as a listenable (the port's `removedElsewhere`):
  /// the value for the open vault this service saw; false once that vault
  /// is closed or replaced (fix round 1, N1), until [onVaultReady] loads
  /// the next vault's marker.
  ValueListenable<bool> get removedElsewhereFact => _removedFact;

  /// Security read M5, the port's `checkRemovedAgain`: while removed
  /// elsewhere, one ListMyKeyDevices read now, counted toward the
  /// [kRemovedElsewhereListedAgain] consecutive listed answers that clear
  /// it; no register, no upload, nothing deleted. No-op otherwise. While
  /// the server keeps its removed mark the id is never listed, so in
  /// practice "set up again" is the way out. Never throws.
  Future<void> checkAgainNow() async {
    if (_disposed || !removedElsewhere) return;
    await _start(force: true);
  }

  /// The port's `retryDeviceSetup` (5b's A7): clears the latch for the
  /// open vault only when it was set for the device limit (LIMIT_REACHED
  /// `key_devices`) and starts a forced run now. A latch for a key
  /// mismatch or an unusable device stays, and nothing is sent; so does
  /// a device removed elsewhere. Without a latch it is a forced run. Never
  /// throws.
  Future<void> retryNow() async {
    final vault = _session.vault;
    if (_disposed || vault == null || removedElsewhere) return;
    if (identical(_latchedVault, vault)) {
      if (!_latchedForLimit) return;
      _latchedVault = null;
      _latchedForLimit = false;
    }
    await _start(force: true);
  }

  /// R17 "set up again" (called by `DeviceReset.setUpAgain` after its own
  /// transaction): a NEW device id, state and key in the vault, in ONE
  /// transaction with the last-seen and last-resort times "0", the
  /// registered-once and removed-elsewhere markers 0x00 and no pending
  /// upload; then a normal run registers the new id with a fresh pool
  /// (completes when that run ends; its outcome is in [status]). Needs the
  /// flag on (creating a device, R1) and [removedElsewhere] or the latch of
  /// [beginSetUpAgain]: a [StateError] otherwise, with nothing written.
  Future<void> recreateDevice() => _recreateDevice();

  /// Fix wave 6 (CR Minor C): `DeviceReset.setUpAgain` takes this latch
  /// before its own transaction; ONLY DeviceReset takes it. False (nothing
  /// held) unless removed elsewhere or already held for the open vault (a
  /// retry). While held, a listed-again clear is not applied and the run
  /// does not write the marker again, so the cleared vault always gets its
  /// new id. Released by [recreateDevice] or when the vault closes (final
  /// round 3).
  bool beginSetUpAgain() => _beginSetUpAgain();

  /// The latch of [beginSetUpAgain] is held for the open vault.
  @visibleForTesting
  bool get setUpAgainHeld =>
      _settingUpVault != null && identical(_settingUpVault, _session.vault);

  /// A [VaultSession.addVaultReadyHook] hook: a vault was opened and
  /// published. Reads the vault's removed-elsewhere marker first (so
  /// [removedElsewhere] is set when this returns), then runs at once (not
  /// throttled). Starts the periodic check on first use.
  Future<void> onVaultReady(SecureVault vault) async {
    if (_disposed || !identical(_session.vault, vault)) return;
    if (_readyUid != vault.uid) {
      // Another user's vault: the previous user's RATE_LIMITED back-off and
      // forced registration do not carry over.
      _readyUid = vault.uid;
      _notBefore = null;
      _forceRegister = false;
    }
    if (_removing && !identical(vault, _removingVault)) {
      // A vault opened after the removal: that sign-out is over.
      _removing = false;
      _removingVault = null;
    }
    _timer ??= _periodic(kDeviceKeysTickPeriod, _onTick);
    await _loadRemoved(vault);
    final ready = ensureReady();
    // After the run (Keys audit K-2): the retried removal is signed by this
    // vault's device, which a fresh vault only has once the run created it.
    unawaited(
      ready.then<void>(
        (_) => _retryPendingRemoval(vault),
        onError: (Object _) => _retryPendingRemoval(vault),
      ),
    );
    return ready;
  }

  /// The app came back to the foreground: a run if the last one started at
  /// least an hour ago.
  Future<void> onAppResumed() => _maybeRun();

  /// The periodic check runs only in the foreground (a backgrounded app
  /// waits for [onAppResumed]).
  void _onTick() {
    if (!_isForeground()) return;
    unawaited(_maybeRun());
  }

  Future<void> _maybeRun() {
    final last = _lastAttempt;
    if (last != null && _now().difference(last) < kDeviceKeysRunInterval) {
      return _run ?? Future.value();
    }
    return ensureReady();
  }

  /// Creates or loads this device, registers it and tops up its pool.
  /// Idempotent: after a successful run for the same vault less than an
  /// hour ago it sends nothing. Concurrent calls share one run. Never
  /// throws; the outcome is in [status].
  Future<void> ensureReady() => _start(force: false);

  Future<void> _start({required bool force}) {
    final vault = _session.vault;
    final current = _run;
    if (_disposed || vault == null) {
      if (current == null) _status.value = DeviceKeysStatus.idle;
      return Future.value();
    }
    if (current != null && identical(_runVault, vault) && !force) {
      return current;
    }
    final success = _lastSuccess;
    if (!force &&
        identical(_successVault, vault) &&
        success != null &&
        _now().difference(success) < kDeviceKeysRunInterval) {
      return current ?? Future.value();
    }
    late final Future<void> next;
    next = (current ?? Future<void>.value())
        .then((_) => _runOnce(vault))
        .whenComplete(() {
          if (identical(_run, next)) {
            _run = null;
            _runVault = null;
          }
        });
    _run = next;
    _runVault = vault;
    return next;
  }

  /// [VaultSession.beforeExplicitWipe] (explicit sign-out or account
  /// deletion): removes this device from the directory, best effort, within
  /// [kDeviceKeysRemoveTimeout]; failures are ignored. Idempotent; may be
  /// called again and may outlive its budget (the RPC keeps running).
  ///
  /// The device id lives only in the vault, and this never opens it: when
  /// no vault of [uid] is open in this tab (closed, held by another tab,
  /// never opened), nothing is sent. The directory entry then drops out of
  /// lookups and claims on its own 30 days after it was last seen
  /// (keys.proto), and stays in the user's device list until removed. With
  /// `e2ee_dm` off it is still sent when this device holds a vault (the
  /// repository's device-facts rule); with no vault nothing is.
  ///
  /// When the open vault belongs to ANOTHER user than [uid], nothing
  /// happens at all, not even the "removing" latch: that user's runs must
  /// not stop because of a hook for someone else.
  Future<void> removeThisDevice([String? uid]) async {
    final vault = _session.vault;
    if (vault != null && uid != null && vault.uid != uid) return;
    _removing = true;
    _removalEpoch++;
    _removingVault = vault;
    if (vault == null) return;
    final String? id;
    try {
      id = _decodeId(await vault.deviceId());
    } catch (_) {
      return; // closed or wiped meanwhile
    }
    if (id == null) return;
    await _recordPendingRemoval(vault.uid, id);
    await _removeQuietly(id, uid: vault.uid);
  }

  /// The explicit sign-out of [uid] failed and [uid] is still signed in:
  /// the hook may already have removed this device, so it is registered
  /// again under the SAME id (the vault still holds it; the server accepts
  /// the same id and key) with a fresh pool, at once.
  Future<void> onSignOutFailed(String uid) async {
    if (_disposed || _currentUid() != uid) return;
    // The same id is registered again: it must never be removed later.
    await _clearPendingRemoval(uid);
    _removing = false;
    _removingVault = null;
    final vault = _session.vault;
    if (vault == null || vault.uid != uid) return;
    _forceRegister = true;
    final pending = _removalRpc;
    if (pending != null) {
      try {
        await pending.timeout(kDeviceKeysRemovalWait);
      } catch (_) {}
    }
    if (_removing) return; // another removal started meanwhile
    await _start(force: true);
  }

  /// Stops the periodic check; runs in flight stop at their next check.
  void dispose() {
    _disposed = true;
    _session.status.removeListener(_followVault);
    _timer?.cancel();
    _timer = null;
  }

  // ---------------------------------------------------------------------

  /// This device's own removal: always SIGN_OUT (removal design 2.4: the
  /// server keeps no mark, so [onSignOutFailed] can register the same id).
  ///
  /// Signed by this device (Keys audit K-2) when its vault is still open;
  /// the call is built at once, so [_removalRpc] is set before any await.
  Future<void> _removeQuietly(String id, {String? uid}) async {
    final vault = _removingVault ?? _session.vault;
    final key = _newKey();
    final rpc = () async {
      final proof = await _signWrite(vault, DeviceWriteOp.signOut, id);
      return _repo.removeDevice(
        deviceId: id,
        idempotencyKey: key,
        reason: pb.RemoveReason.REMOVE_REASON_SIGN_OUT,
        proof: proof,
      );
    }();
    // Confirmed (even after the timeout below): nothing left to send again.
    final settled = rpc.then<void>((_) async {
      if (uid != null) await _clearPendingRemoval(uid, deviceId: id);
    }, onError: (Object _) {});
    _removalRpc = settled;
    try {
      await rpc.timeout(_removeTimeout);
    } catch (_) {
      // Offline, refused or slow: the wipe goes on; see removeThisDevice.
    }
  }

  Future<void> _recordPendingRemoval(String uid, String id) async {
    final store = _pendingRemovals;
    if (store == null) return;
    try {
      await store.record(uid, id, _now());
    } catch (_, stack) {
      _report('pendingRemoval', stack);
    }
  }

  Future<void> _clearPendingRemoval(String uid, {String? deviceId}) async {
    final store = _pendingRemovals;
    if (store == null) return;
    try {
      await store.clear(uid, deviceId: deviceId);
    } catch (_, stack) {
      _report('pendingRemoval', stack);
    }
  }

  /// Auth audit P3-5: [vault]'s account signed out here earlier without the
  /// server confirming the removal of that device; sends it again now, as a
  /// SIGN_OUT removal of that id (never this device's own, never another
  /// account's). Dropped once the server answers, or when it is past
  /// [PendingDeviceRemovals.kMaxAge]; kept for the next sign-in when the
  /// call fails for a reason a retry can fix. Never throws.
  Future<void> _retryPendingRemoval(SecureVault vault) async {
    final store = _pendingRemovals;
    if (store == null) return;
    final uid = vault.uid;
    try {
      final pending = await store.read(uid);
      if (pending == null) return;
      final age = _now().difference(pending.at);
      if (age.isNegative || age > PendingDeviceRemovals.kMaxAge) {
        await store.clear(uid);
        return;
      }
      final own = _decodeId(await vault.deviceId());
      if (own == pending.deviceId) {
        // This vault still holds that device: it is in use, not gone.
        await store.clear(uid);
        return;
      }
      if (_disposed ||
          _currentUid() != uid ||
          !identical(_session.vault, vault)) {
        return;
      }
      try {
        // Keys audit K-2: signed by the device this vault holds now (one of
        // the user's devices); the server checks it only while
        // `keys_signed_writes` is on for the user.
        final proof = await _signWrite(
          vault,
          DeviceWriteOp.signOut,
          pending.deviceId,
        );
        await _repo
            .removeDevice(
              deviceId: pending.deviceId,
              idempotencyKey: _newKey(),
              reason: pb.RemoveReason.REMOVE_REASON_SIGN_OUT,
              proof: proof,
            )
            .timeout(_rpcTimeout);
      } on AppException catch (e) {
        // A refused proof is not final: this device may still be held
        // (not yet approved), and it can sign again on the next sign-in.
        final finalAnswer =
            e is NotFoundException ||
            (e is ValidationException && e.field != kDeviceProofField) ||
            e is FeatureDisabledException;
        if (!finalAnswer) return; // offline, paused, rate limited: next time
      }
      await store.clear(uid, deviceId: pending.deviceId);
    } on TimeoutException {
      // Unknown outcome: sent again next time (the removal is idempotent).
    } catch (_, stack) {
      _report('pendingRemoval', stack);
    }
  }

  void _report(String step, StackTrace stack) =>
      _onUnexpectedError?.call(DeviceKeysError(step), stack);

  Future<void> _runOnce(SecureVault vault) async {
    final uid = vault.uid;
    bool live() =>
        !_disposed && identical(_session.vault, vault) && _currentUid() == uid;
    if (!live() || _removing) {
      _status.value = DeviceKeysStatus.idle;
      return;
    }
    if (identical(_latchedVault, vault)) return;
    if (!_repo.enabled) {
      // The flag is not on: nothing is generated, written or sent, whatever
      // the vault holds. A device already in the vault is dormant (upkeep
      // resumes under the same id when the flag turns on); one removed
      // elsewhere stays so.
      if (removedElsewhere) {
        _status.value = DeviceKeysStatus.removedElsewhere;
        return;
      }
      final dormant = await _hasUsableDevice(vault);
      _status.value = dormant && live()
          ? DeviceKeysStatus.dormant
          : DeviceKeysStatus.idle;
      return;
    }
    final notBefore = _notBefore;
    if (notBefore != null && _now().isBefore(notBefore)) return;
    _lastAttempt = _now();
    final epoch = _removalEpoch;
    try {
      // Task 12: a device removed elsewhere is read only (a list, nothing
      // else) until the marker clears or the user sets it up again.
      if (await _syncRemoved(vault, uid)) {
        await _checkListed(vault, uid, live);
        return;
      }
      await _upkeep(vault, uid, live, epoch);
      _successVault = vault;
      _lastSuccess = _now();
      _status.value = DeviceKeysStatus.ready;
    } on _Cancelled {
      _status.value = DeviceKeysStatus.idle;
    } on DeviceRemovedException {
      // Brief amendment 1: the server's own statement, on the FIRST such
      // answer to Register or Upload. No retry, no upload; later runs are
      // read only. Nothing is deleted.
      await _markRemoved(vault, uid, live);
    } on _ListFailed {
      _status.value = const DeviceKeysStatus.failed(retryable: true);
    } on FeatureDisabledException {
      // The gate remembers it until the flag set changes.
      _status.value = DeviceKeysStatus.idle;
    } on LimitReachedException catch (e) {
      if (e.quota == 'key_devices') {
        _latchedVault = vault;
        _latchedForLimit = true;
        _status.value = DeviceKeysStatus.deviceLimitReached;
      } else {
        _status.value = const DeviceKeysStatus.failed(retryable: true);
      }
    } on ValidationException catch (e, stack) {
      if (e.field == kDeviceProofField) {
        // Keys audit K-2: the server refused this device's proof (a clock
        // far off, or a state that no longer signs). Not latched: the next
        // run signs again. Reported once per vault.
        _status.value = const DeviceKeysStatus.failed(retryable: true);
        if (_reportedProof[vault] != true) {
          _reportedProof[vault] = true;
          _report('deviceProof', stack);
        }
        return;
      }
      // `signature_public_key`: the server holds another key for this id,
      // which random ids make impossible short of a bug. Not rotated
      // automatically; reported. Any other field is a bug too. A server
      // answer: localRecordUnusable stays false (M5).
      _latchedVault = vault;
      _latchedForLimit = false;
      _status.value = const DeviceKeysStatus.failed(retryable: false);
      _report(
        e.field == 'signature_public_key' ? 'keyMismatch' : 'validation',
        stack,
      );
    } on RateLimitedException catch (e) {
      _notBefore = _now().add(e.retryAfter ?? kDeviceKeysRateLimitFallback);
      _status.value = const DeviceKeysStatus.failed(retryable: true);
    } on NotFoundException {
      // The device vanished between list and upload: register next time
      // (same id and key). Not a removal: a really removed id answers that
      // Register with DEVICE_REMOVED (brief amendment 1).
      _forceRegister = true;
      _status.value = const DeviceKeysStatus.failed(retryable: true);
    } on UnauthenticatedException {
      // The account changed while a call waited for its tokens (the API
      // client's session-changed refusal): this run is over, not failed.
      _status.value = live()
          ? const DeviceKeysStatus.failed(retryable: true)
          : DeviceKeysStatus.idle;
    } on AppException {
      // Offline, UNAVAILABLE, unknown (the gate reports unknown ones), or a
      // call past the client deadline ([kDeviceKeysRpcTimeout]).
      _status.value = const DeviceKeysStatus.failed(retryable: true);
    } on _BatchCap {
      // Retried hourly; generation resumes on the next IST day.
      _status.value = const DeviceKeysStatus.failed(retryable: true);
    } on _StateFull {
      // Keys audit K-3: reported once (`stateFull`); retried hourly, and the
      // state shrinks as peers consume its one-time packages.
      _status.value = const DeviceKeysStatus.failed(retryable: true);
    } on _BadPoolCount catch (_, stack) {
      // Nothing generated or saved; reported on every run (hourly at most)
      // so a server that keeps answering it is not silenced.
      _status.value = const DeviceKeysStatus.failed(retryable: true);
      _report('poolCount', stack);
    } on _DeviceUnusable catch (_, stack) {
      // Fail closed: nothing written, nothing sent, no new id; latched. A
      // local fact (M5): 5b may offer the vault reset.
      _latchedVault = vault;
      _latchedForLimit = false;
      _status.value = const DeviceKeysStatus.failed(
        retryable: false,
        localRecordUnusable: true,
      );
      _report('deviceUnusable', stack);
    } on VaultCorruptException catch (_, stack) {
      // A device row that does not open under the vault key: never
      // overwritten here; latched. A local fact (M5).
      _latchedVault = vault;
      _latchedForLimit = false;
      _status.value = const DeviceKeysStatus.failed(
        retryable: false,
        localRecordUnusable: true,
      );
      _report('vaultCorrupt', stack);
    } on MlsException catch (e, stack) {
      if (e.code == MlsErrorCode.corruptState) {
        // Keys audit (Phase E): the engine cannot read this device's state,
        // so no later run can either. Latched as a local fact (M5) instead
        // of failing and reporting every hour; the vault reset is offered.
        _latchedVault = vault;
        _latchedForLimit = false;
        _status.value = const DeviceKeysStatus.failed(
          retryable: false,
          localRecordUnusable: true,
        );
        _report('deviceStateCorrupt', stack);
      } else {
        _status.value = const DeviceKeysStatus.failed(retryable: true);
        _report('engine', stack);
      }
    } on StateError catch (_, stack) {
      // The vault closed under the run: cancelled. Otherwise a bug.
      if (live()) {
        _status.value = const DeviceKeysStatus.failed(retryable: true);
        _report('vault', stack);
      } else {
        _status.value = DeviceKeysStatus.idle;
      }
    } catch (_, stack) {
      _status.value = const DeviceKeysStatus.failed(retryable: true);
      _report('unexpected', stack);
    }
  }

  /// [call] under the client deadline: past [_rpcTimeout] it is a
  /// [NetworkException] (an unknown outcome, as a lost connection). The
  /// call itself is not cancelled.
  Future<T> _deadline<T>(Future<T> call) => call.timeout(
    _rpcTimeout,
    onTimeout: () =>
        throw const NetworkException('The key directory did not answer.'),
  );

  /// Runs an RPC that can publish this device, under the client deadline;
  /// if a removal started while it ran (whatever its outcome), removes the
  /// device again, best effort. A call past the deadline may still land
  /// later: if a removal has started by the time it settles, the device is
  /// removed again then too.
  Future<T> _publish<T>(String id, int epoch, Future<T> Function() rpc) async {
    final call = rpc();
    var timedOut = false;
    try {
      return await call.timeout(
        _rpcTimeout,
        onTimeout: () {
          timedOut = true;
          throw const NetworkException('The key directory did not answer.');
        },
      );
    } finally {
      if (_removing || _removalEpoch != epoch) await _removeQuietly(id);
      if (timedOut) {
        unawaited(
          call.then<void>((_) {}, onError: (Object _) {}).then((_) async {
            if (_removing || _removalEpoch != epoch) await _removeQuietly(id);
          }),
        );
      }
    }
  }

  /// Whether the vault holds a usable device (the existing-device branch of
  /// [_loadOrCreate]). Read only: creates and writes nothing and makes no
  /// MLS engine call itself (on Android a vault read unseals through the
  /// engine's cipher, so the engine may still run). Any failure reads as
  /// "no".
  Future<bool> _hasUsableDevice(SecureVault v) async {
    try {
      if (_decodeId(await v.deviceId()) == null) return false;
      if (await v.deviceState() == null) return false;
      final key = await v.setting(kVaultSettingDeviceSignatureKey);
      return key != null && key.length == 32;
    } catch (_) {
      return false;
    }
  }

  /// After a successful RegisterKeyDevice: records the last-seen time and,
  /// after the FIRST successful one for the stored id, that this vault's
  /// device was registered once (written once, skipped when present), in the
  /// same transaction, through the session's write path.
  Future<void> _persistRegistered(
    SecureVault vault,
    String uid,
    int nowMicros,
  ) => _session.runWrite((v) async {
    if (!identical(v, vault) || _currentUid() != uid) {
      throw const _Cancelled();
    }
    // Task 12: 0x00 (written by "set up again" for a new id) reads as absent.
    final marker = await v.setting(kVaultSettingRegisteredOnce);
    final once = marker != null && marker.length == 1 && marker[0] == 0x01;
    await v.transaction((tx) async {
      await tx.putSetting(kVaultSettingDeviceLastSeen, _micros(nowMicros));
      if (!once) {
        await tx.putSetting(
          kVaultSettingRegisteredOnce,
          Uint8List.fromList(const [0x01]),
        );
      }
    });
  });

  Future<void> _persist(
    SecureVault vault,
    String uid,
    Future<void> Function(VaultTx tx) body,
  ) => _session.runWrite((v) async {
    if (!identical(v, vault) || _currentUid() != uid) {
      throw const _Cancelled();
    }
    await v.transaction(body);
  });

  static bool _unknownOutcome(AppException e) =>
      e is NetworkException || e is UnknownApiException;

  /// True when [atMicros] is unset (0), in the future (the clock moved
  /// back) or at least [age] before [nowMicros].
  static bool _olderThan(int atMicros, int nowMicros, Duration age) =>
      atMicros <= 0 ||
      atMicros > nowMicros ||
      nowMicros - atMicros >= age.inMicroseconds;

  static final RegExp _idPattern = RegExp(r'^[0-9a-f]{32}$');

  /// Keys audit K-2: [vault]'s device signs one write for [deviceId] of
  /// [vault]'s user. Best effort: no vault, no device, an engine error or a
  /// signature slower than [kDeviceWriteSignTimeout] (an upload's:
  /// [kDeviceUploadSignTimeout]) is null, and the write
  /// goes without a proof (accepted while `keys_signed_writes` is off).
  /// Reads the device state without [VaultSession.runWrite], as the device
  /// approval does: signing changes no state, and the sign-out hook must not
  /// wait on a write in flight.
  Future<DeviceWriteProof?> _signWrite(
    SecureVault? vault,
    DeviceWriteOp op,
    String deviceId, {
    List<List<int>> keyPackages = const [],
    List<int>? lastResort,
  }) async {
    if (vault == null) return null;
    try {
      final signer = _decodeId(await vault.deviceId());
      final state = await vault.deviceState();
      if (signer == null || state == null) return null;
      return await signDeviceWrite(
        engine: _engine(),
        deviceState: state,
        signerDeviceId: signer,
        op: op,
        uid: vault.uid,
        deviceId: deviceId,
        now: _now(),
        keyPackages: keyPackages,
        lastResort: lastResort,
      ).timeout(
        op == DeviceWriteOp.upload
            ? kDeviceUploadSignTimeout
            : kDeviceWriteSignTimeout,
        onTimeout: () => null,
      );
    } catch (_) {
      return null;
    }
  }

  static String? _decodeId(Uint8List? bytes) {
    if (bytes == null) return null;
    try {
      final id = utf8.decode(bytes);
      return _idPattern.hasMatch(id) ? id : null;
    } on FormatException {
      return null;
    }
  }

  static String _hex(Uint8List bytes) {
    final b = StringBuffer();
    for (final x in bytes) {
      b.write(x.toRadixString(16).padLeft(2, '0'));
    }
    return b.toString();
  }

  // Decimal text, not ByteData.setInt64 (which throws on dart2js).
  static Uint8List _micros(int value) =>
      Uint8List.fromList(utf8.encode(value.toString()));

  static Future<int> _readMicros(SecureVault v, String key) async {
    final bytes = await v.setting(key);
    if (bytes == null) return 0;
    try {
      return int.tryParse(utf8.decode(bytes)) ?? 0;
    } on FormatException {
      return 0;
    }
  }
}
