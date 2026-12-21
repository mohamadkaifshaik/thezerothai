import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/cipher/vault_cipher.dart';
import 'package:dzeroth/core/vault/vault_markers.dart';
import 'package:dzeroth/core/vault/owner/vault_owner.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/core/vault/vault_status.dart';

/// One device for [VaultSession] tests: platform keys, vault files, markers
/// and locks that survive across "launches" (new sessions over the same
/// world), and one [calls] log of every collaborator call that changes or
/// opens something, in order. Marker READS are not logged (the session may
/// read its markers with the flag off); marker writes are.
///
/// The session names users by alias on its wipe paths; the log names them by
/// uid again (every uid the world has seen is mapped back) so tests read
/// plainly. Log tokens: `owner.create`, `acquire:<uid>`, `release`,
/// `cipher:<uid>`, `open:<uid>`, `wipeFile:<uid>`, `key:<uid>` (a platform
/// key deleted, by `deleteVaultKeyForAlias` or `VaultCipher.destroy`),
/// `vault.wipe:<uid>`, `vault.close:<uid>`, `hook:<uid>`, `ready:<uid>`,
/// `markers.known:<uid>`, `markers.keyLost:<uid>`,
/// `markers.keyLostClear:<uid>`, `markers.owed:<uid>` (any owed-wipe write),
/// `markers.pending:<uid>`, `markers.pendingClear:<uid>`,
/// `markers.clear:<uid>`.
class FakeVaultWorld {
  FakeVaultWorld() {
    markers.world = this;
    for (final uid in const ['user-a', 'user-b', 'user-c', 'a', 'b', 'c']) {
      see(uid);
    }
  }

  final List<String> calls = [];

  /// The `create` argument of every cipher open, paired with the `create`
  /// argument of the vault open that followed it (one entry per vault open).
  final List<({bool cipher, bool vault})> createFlags = [];
  bool _lastCipherCreate = true;

  /// Every cipher a launch opened, in order (to see which were closed or
  /// destroyed).
  final List<FakeWorldCipher> ciphers = [];

  final Map<String, String> _uidByAlias = {};

  /// Makes [uid] known to the log's alias -> uid mapping.
  String see(String uid) {
    _uidByAlias[vaultKeyAlias(uid)] = uid;
    return uid;
  }

  /// The uid of [alias] for the log (the alias itself if never seen).
  String uidOf(String alias) => _uidByAlias[alias] ?? alias;

  /// Platform keys: uid -> key version.
  final Map<String, int> keys = {};
  var _nextKey = 1;

  /// Vault files: uid -> file.
  final Map<String, FakeVaultFile> files = {};

  /// Hidden copies a later open created a new vault beside.
  final List<FakeVaultFile> strandedCopies = [];

  /// The storage a new vault is created in (the web's current choice).
  String currentStorage = 'opfsLocks';

  /// The clock every launch reads (microseconds since the epoch).
  int nowMicros = 1000;

  void advance(Duration d) => nowMicros += d.inMicroseconds;

  /// Uids whose cipher open throws [VaultKeyException] (keyLost) while a
  /// stored key exists (Android: the wrapped key no longer unwraps). Once the
  /// key is deleted a new one is made.
  final Set<String> cipherKeyLost = {};

  /// Uids whose cipher open throws [VaultKeyException] (unavailable).
  final Set<String> cipherUnavailable = {};

  /// Uids whose vault open throws this status (before anything else).
  final Map<String, VaultStatus> openFails = {};

  /// Uids whose `wipeVaultFile` fails (unavailable).
  final Set<String> wipeFileFails = {};

  /// Uids whose key delete fails (unavailable).
  final Set<String> keyDeleteFails = {};

  /// Uids whose `SecureVault.wipe()` fails before deleting rows.
  final Set<String> vaultWipeFails = {};

  /// Setting keys whose read throws [VaultCorruptException] (a sealed row
  /// that does not open).
  final Set<String> settingReadFails = {};

  /// Setting keys whose write makes its transaction throw at commit
  /// (nothing of that transaction is applied).
  final Set<String> settingWriteFails = {};

  /// Uids held by another tab (acquire answers false).
  final Set<String> heldElsewhere = {};

  /// Uids whose lock acquire throws (a broken lock API).
  final Set<String> acquireThrows = {};

  final FakeVaultMarkers markers = FakeVaultMarkers();

  /// The owners the sessions created, newest last.
  final List<FakeVaultOwner> owners = [];

  int _launches = 0;

  /// A new app launch on this device: a new session with a new launch id.
  VaultSession launch({
    bool supported = true,
    Future<void> Function(SecureVault vault)? onVaultReady,
    Future<void> Function(String uid)? beforeExplicitWipe,
    Duration hookTimeout = kVaultExplicitWipeHookTimeout,
    List<Object>? reported,
  }) {
    _launches++;
    final session = VaultSession(
      openCipher: _openCipher,
      openVault: _openVault,
      wipeVaultFile: _wipeFile,
      deleteVaultKey: _deleteKey,
      createOwner: () {
        calls.add('owner.create');
        final owner = FakeVaultOwner(this);
        owners.add(owner);
        return owner;
      },
      markers: markers,
      supported: supported,
      launchId: 'launch-$_launches',
      now: () => DateTime.fromMicrosecondsSinceEpoch(nowMicros, isUtc: true),
      beforeExplicitWipe: beforeExplicitWipe,
      explicitWipeHookTimeout: hookTimeout,
      onUnexpectedError: (error, _) => reported?.add(error),
    );
    if (onVaultReady != null) session.addVaultReadyHook(onVaultReady);
    return session;
  }

  /// The key of [uid] is gone (an invalidated keystore key, a cleared
  /// IndexedDB record): the next cipher open makes a NEW key and the vault
  /// sentinel no longer opens.
  void loseKey(String uid) => keys.remove(uid);

  // Marker views by uid, for assertions and set-up.
  KnownVault? known(String uid) => markers.knownByAlias[vaultKeyAlias(uid)];
  OwedWipe? owed(String uid) => markers.owedByAlias[vaultKeyAlias(uid)];
  KeyLostSeen? keyLost(String uid) =>
      markers.keyLostByAlias[vaultKeyAlias(uid)];
  bool pending(String uid) =>
      markers.pendingAliases.contains(vaultKeyAlias(uid));
  Set<String> get owedUids => {
    for (final a in markers.owedByAlias.keys) uidOf(a),
  };
  void setOwed(String uid, {bool fileStarted = false, bool anyCopy = false}) =>
      markers.owedByAlias[vaultKeyAlias(uid)] = OwedWipe(
        vaultKeyAlias(see(uid)),
        fileStarted: fileStarted,
        anyCopy: anyCopy,
      );
  void setKnown(String uid, String storage) =>
      markers.knownByAlias[vaultKeyAlias(uid)] = KnownVault(
        alias: vaultKeyAlias(see(uid)),
        storage: storage,
        createdAtMicros: 1,
      );

  Future<VaultCipher> _openCipher(String uid, {required bool create}) async {
    see(uid);
    calls.add('cipher:$uid');
    _lastCipherCreate = create;
    if (cipherKeyLost.contains(uid) && keys.containsKey(uid)) {
      throw const VaultKeyException(VaultKeyFailure.keyLost);
    }
    if (cipherUnavailable.contains(uid)) {
      throw const VaultKeyException(VaultKeyFailure.unavailable);
    }
    final existing = keys[uid];
    // create == false: no stored key generates nothing and is keyLost.
    if (existing == null && !create) {
      throw const VaultKeyException(VaultKeyFailure.keyLost);
    }
    final version = existing ?? (keys[uid] = _nextKey++);
    final cipher = FakeWorldCipher(
      this,
      uid,
      version,
      freshlyCreated: existing == null,
    );
    ciphers.add(cipher);
    return cipher;
  }

  Future<SecureVault> _openVault({
    required String uid,
    required VaultCipher cipher,
    String? expectedStorage,
    required bool create,
  }) async {
    see(uid);
    calls.add('open:$uid');
    createFlags.add((cipher: _lastCipherCreate, vault: create));
    final fail = openFails[uid];
    if (fail != null) throw VaultOpenException(fail);
    final key = (cipher as FakeWorldCipher).version;
    var file = files[uid];
    final listed = file != null && !file.hidden;
    // create == false: no copy listed anywhere, or an empty database, is
    // unavailable and nothing is created (the real opener refuses first).
    if (!create && (file == null || file.hidden || !file.stamped)) {
      throw const VaultOpenException(VaultStatus.unavailable);
    }
    // Android (`native`) ignores the storage marker: one file, one place.
    if (expectedStorage != null && expectedStorage != 'native') {
      // The real opener refuses BEFORE creating anything.
      if (!listed || _api(file.storage) != _api(expectedStorage)) {
        throw const VaultOpenException(VaultStatus.storageChanged);
      }
    }
    var created = false;
    if (!listed) {
      if (file != null) {
        // A hidden copy and no marker: drift creates a second copy beside
        // it (the hidden one is kept in [strandedCopies]).
        strandedCopies.add(file);
      }
      file = files[uid] = FakeVaultFile(currentStorage, key);
      created = true;
    } else if (!file.stamped) {
      // An empty database (no sentinel, no rows): a new vault in it.
      file
        ..key = key
        ..stamped = true;
      created = true;
    } else if (file.key != key) {
      throw const VaultOpenException(VaultStatus.keyLost);
    }
    return FakeWorldVault(this, uid, file, cipher, created: created);
  }

  static String _api(String storage) =>
      storage.startsWith('opfs') ? 'opfs' : storage;

  Future<void> _wipeFile({
    required String alias,
    String? expectedStorage,
  }) async {
    requireVaultKeyAlias(alias);
    final uid = uidOf(alias);
    calls.add('wipeFile:$uid');
    if (wipeFileFails.contains(uid)) {
      throw const VaultOpenException(VaultStatus.unavailable);
    }
    final file = files[uid];
    if (expectedStorage != null &&
        (file == null ||
            file.hidden ||
            _api(file.storage) != _api(expectedStorage))) {
      throw const VaultOpenException(VaultStatus.unavailable);
    }
    // Only a listed copy is erased (a hidden one survives, as on the web).
    if (file != null && !file.hidden) files.remove(uid);
  }

  Future<void> _deleteKey({required String alias}) async {
    requireVaultKeyAlias(alias);
    final uid = uidOf(alias);
    calls.add('key:$uid');
    if (keyDeleteFails.contains(uid)) {
      throw const VaultKeyException(VaultKeyFailure.unavailable);
    }
    keys.remove(uid);
  }
}

class FakeVaultFile {
  FakeVaultFile(this.storage, this.key);

  final String storage;
  int key;

  /// Settings by key (values as char codes).
  final Map<String, String> rows = {};

  /// How many committed writes each setting key has had.
  final Map<String, int> settingWrites = {};

  /// This device's id and engine state (the device row), or null.
  Uint8List? deviceId;
  Uint8List? deviceState;

  /// Committed transactions (a test can count writes).
  int commits = 0;

  /// False for an empty database (no sentinel): what `SecureVault.wipe()`
  /// leaves behind, since it deletes rows but not the file.
  bool stamped = true;

  /// No sentinel and no rows.
  bool get empty => !stamped && rows.isEmpty && deviceId == null;

  /// Rows only (settings and the device row): what a database emptied
  /// outside the app has lost.
  void clearRows() {
    rows.clear();
    deviceId = null;
    deviceState = null;
  }

  /// The probe cannot list this copy (e.g. OPFS gone).
  bool hidden = false;
}

class FakeWorldCipher implements VaultCipher {
  FakeWorldCipher(
    this._world,
    this.uid,
    this.version, {
    required this.freshlyCreated,
  });

  final FakeVaultWorld _world;
  final String uid;
  final int version;
  bool destroyed = false;

  /// How many times [close] ended this cipher (not recorded in
  /// [FakeVaultWorld.calls], so call-order assertions stay as they are).
  int closeCalls = 0;
  bool closed = false;

  @override
  final bool freshlyCreated;

  @override
  Future<void> destroy() async {
    destroyed = true;
    await _world._deleteKey(alias: vaultKeyAlias(uid));
  }

  /// Ends the cipher; the key stays. A no-op after [destroy] or [close].
  @override
  Future<void> close() async {
    if (destroyed || closed) return;
    closeCalls++;
    closed = true;
  }

  @override
  Future<Uint8List> open(String table, String rowKey, Uint8List sealed) =>
      throw UnimplementedError();

  @override
  Future<Uint8List> seal(String table, String rowKey, Uint8List plaintext) =>
      throw UnimplementedError();
}

class FakeWorldVault implements SecureVault {
  FakeWorldVault(
    this._world,
    this.uid,
    this._file,
    this._cipher, {
    required bool created,
  }) : createdThisOpen = created;

  final FakeVaultWorld _world;
  final FakeVaultFile _file;
  final VaultCipher _cipher;
  bool closed = false;

  @override
  final String uid;

  @override
  final bool createdThisOpen;

  @override
  String get storageName => _file.storage;

  /// Runs [body]; its writes are applied only when it completes (a body
  /// that throws leaves nothing), as with the real vault.
  @override
  Future<T> transaction<T>(Future<T> Function(VaultTx tx) body) async {
    if (closed) throw StateError('closed');
    final tx = _FakeTx(_file);
    final T result;
    try {
      result = await body(tx);
    } finally {
      tx.ended = true;
    }
    if (closed) throw StateError('closed');
    if (tx.settingKeys.any(_world.settingWriteFails.contains)) {
      throw StateError('fake vault: the write failed');
    }
    tx.commit();
    return result;
  }

  @override
  Future<Uint8List?> setting(String key) async {
    if (closed) throw StateError('closed');
    if (_world.settingReadFails.contains(key)) {
      throw const VaultCorruptException('vault_settings');
    }
    final v = _file.rows[key];
    return v == null ? null : Uint8List.fromList(v.codeUnits);
  }

  @override
  Future<Uint8List?> deviceId() async {
    if (closed) throw StateError('closed');
    final v = _file.deviceId;
    return v == null ? null : Uint8List.fromList(v);
  }

  @override
  Future<Uint8List?> deviceState() async {
    if (closed) throw StateError('closed');
    final v = _file.deviceState;
    return v == null ? null : Uint8List.fromList(v);
  }

  /// The fake keeps no outbox: nothing is ever stored at stage `encrypted`.
  @override
  Future<bool> confirmStored(String idempotencyKey) async {
    if (closed) throw StateError('closed');
    return false;
  }

  @override
  Future<void> wipe() async {
    _world.calls.add('vault.wipe:$uid');
    if (_world.vaultWipeFails.contains(uid)) {
      throw const VaultOpenException(VaultStatus.unavailable);
    }
    closed = true;
    // Rows only: the (empty) database stays, as with the real vault.
    _file
      ..clearRows()
      ..stamped = false;
    await _cipher.destroy();
  }

  @override
  Future<void> close() async {
    if (closed) return;
    _world.calls.add('vault.close:$uid');
    closed = true;
    await _cipher.close();
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('$invocation');
}

class _FakeTx implements VaultTx {
  _FakeTx(this._file);

  final FakeVaultFile _file;
  final List<void Function()> _staged = [];
  bool ended = false;

  // Reads inside the body see the staged device row (as the real vault's
  // reads inside a transaction see its writes) only through the file once
  // committed; the service reads before it writes, so this is enough.
  bool _hasDevice = false;

  void _stage(void Function() op) {
    if (ended) throw StateError('transaction ended');
    _staged.add(op);
  }

  void commit() {
    for (final op in _staged) {
      op();
    }
    _file.commits++;
  }

  @override
  Future<void> holdOutbox(String key, DateTime until, Duration delay) async {
    // This fake has no outbox rows. A hold for an orphan is ignored.
    if (ended) throw StateError('transaction ended');
  }

  /// The setting keys this transaction writes.
  final Set<String> settingKeys = {};

  @override
  Future<void> putSetting(String key, Uint8List value) async {
    final v = String.fromCharCodes(value);
    settingKeys.add(key);
    _stage(() {
      _file.rows[key] = v;
      _file.settingWrites[key] = (_file.settingWrites[key] ?? 0) + 1;
    });
  }

  @override
  Future<void> putDevice(Uint8List deviceId, Uint8List deviceState) async {
    final id = Uint8List.fromList(deviceId);
    final state = Uint8List.fromList(deviceState);
    _hasDevice = true;
    _stage(() {
      _file
        ..deviceId = id
        ..deviceState = state;
    });
  }

  @override
  Future<void> putDeviceState(Uint8List deviceState) async {
    if (_file.deviceId == null && !_hasDevice) {
      throw StateError('putDeviceState before putDevice.');
    }
    final state = Uint8List.fromList(deviceState);
    _stage(() => _file.deviceState = state);
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('$invocation');
}

class FakeVaultOwner implements VaultOwner {
  FakeVaultOwner(this._world);

  final FakeVaultWorld _world;
  final StreamController<void> _lost = StreamController<void>.broadcast();
  String? owned;

  @override
  bool get supported => true;

  @override
  Future<bool> acquire(String uid) => acquireForAlias(vaultKeyAlias(uid));

  @override
  Future<bool> acquireForAlias(String alias) async {
    requireVaultKeyAlias(alias);
    if (owned != null && owned != alias) {
      throw StateError('acquire for another user while owning');
    }
    final uid = _world.uidOf(alias);
    _world.calls.add('acquire:$uid');
    if (_world.acquireThrows.contains(uid)) throw StateError('locks down');
    if (_world.heldElsewhere.contains(uid)) return false;
    owned = alias;
    return true;
  }

  @override
  Future<void> release() async {
    if (owned == null) return;
    _world.calls.add('release');
    owned = null;
  }

  @override
  Stream<void> get lost => _lost.stream;

  /// Another tab stole the lock.
  void steal() {
    owned = null;
    _lost.add(null);
  }
}

/// [VaultMarkers] in memory, keyed by alias (they survive "launches" of one
/// world).
class FakeVaultMarkers implements VaultMarkers {
  FakeVaultMarkers({this.persistent = true});

  @override
  bool persistent;

  late FakeVaultWorld world;

  final Map<String, KnownVault> knownByAlias = {};
  final Map<String, KeyLostSeen> keyLostByAlias = {};
  final Map<String, OwedWipe> owedByAlias = {};
  final Set<String> pendingAliases = {};

  /// Every marker write throws while set.
  bool failWrites = false;

  /// Every marker read throws while set.
  bool failReads = false;

  /// Only [writeKnown] throws while set.
  bool failKnownWrites = false;

  /// Runs inside [writeKnown] before it stores (to interleave events).
  Future<void> Function()? onWriteKnown;

  void _write(String token, String alias) {
    requireVaultKeyAlias(alias);
    world.calls.add('$token:${world.uidOf(alias)}');
    if (failWrites) throw StateError('markers down');
  }

  void _read(String alias) {
    requireVaultKeyAlias(alias);
    if (failReads) throw StateError('markers down');
  }

  /// Only [known] (one user's marker, as the open reads it) throws while
  /// set; [knownVaults] still answers.
  bool failKnownReads = false;

  /// Only [owedWipes] throws while set.
  bool failOwedReads = false;

  /// Runs inside [keyLostSeen] before it answers (to interleave events).
  void Function()? onKeyLostRead;

  /// Only [keyLostSeen] throws while set.
  bool failKeyLostReads = false;

  /// Only [writeKeyLostSeen] throws while set.
  bool failKeyLostWrites = false;

  /// Only [clearKeyLostSeen] throws while set (after logging the attempt).
  bool failKeyLostClears = false;

  @override
  Future<KnownVault?> known(String alias) async {
    _read(alias);
    if (failKnownReads) throw StateError('markers down');
    return knownByAlias[alias];
  }

  @override
  Future<List<KnownVault>> knownVaults() async {
    if (failReads) throw StateError('markers down');
    return [...knownByAlias.values];
  }

  @override
  Future<void> writeKnown(KnownVault vault) async {
    _write('markers.known', vault.alias);
    await onWriteKnown?.call();
    if (failKnownWrites) throw StateError('markers down');
    knownByAlias[vault.alias] = vault;
  }

  @override
  Future<KeyLostSeen?> keyLostSeen(String alias) async {
    _read(alias);
    onKeyLostRead?.call();
    if (failKeyLostReads) throw StateError('markers down');
    return keyLostByAlias[alias];
  }

  @override
  Future<void> writeKeyLostSeen(String alias, KeyLostSeen seen) async {
    _write('markers.keyLost', alias);
    if (failKeyLostWrites) throw StateError('markers down');
    keyLostByAlias[alias] = seen;
  }

  @override
  Future<void> clearKeyLostSeen(String alias) async {
    if (!keyLostByAlias.containsKey(alias)) return;
    _write('markers.keyLostClear', alias);
    if (failKeyLostClears) throw StateError('markers down');
    keyLostByAlias.remove(alias);
  }

  @override
  Future<List<OwedWipe>> owedWipes() async {
    if (failReads || failOwedReads) throw StateError('markers down');
    return [...owedByAlias.values];
  }

  /// Only [writeWipeOwed] throws while set (the journal is down).
  bool failOwedWrites = false;

  @override
  Future<void> writeWipeOwed(OwedWipe wipe) async {
    _write('markers.owed', wipe.alias);
    if (failOwedWrites) throw StateError('markers down');
    owedByAlias[wipe.alias] = wipe;
  }

  @override
  Future<List<String>> pendingEnds() async {
    if (failReads) throw StateError('markers down');
    return [...pendingAliases];
  }

  @override
  Future<void> writePendingEnd(String alias) async {
    _write('markers.pending', alias);
    pendingAliases.add(alias);
  }

  @override
  Future<void> clearPendingEnd(String alias) async {
    if (!pendingAliases.contains(alias)) return;
    _write('markers.pendingClear', alias);
    pendingAliases.remove(alias);
  }

  @override
  Future<void> clearAll(String alias) async {
    _write('markers.clear', alias);
    knownByAlias.remove(alias);
    keyLostByAlias.remove(alias);
    owedByAlias.remove(alias);
    pendingAliases.remove(alias);
  }
}
