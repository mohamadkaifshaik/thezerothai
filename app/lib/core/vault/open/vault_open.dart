import 'dart:async';

import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift_flutter/drift_flutter.dart'
    show
        ExistingDatabase,
        MissingBrowserFeature,
        WasmStorageImplementation,
        WebStorageApi;
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../secure_vault.dart';
import '../cipher/vault_cipher.dart';
import '../db/vault_database.dart';
import 'vault_open_io.dart'
    if (dart.library.js_interop) 'vault_open_web.dart'
    as impl;
import '../vault_status.dart';

/// The drift web storages the vault accepts: only those that keep data
/// across reloads AND are safe when more than one tab opens the database.
///
/// - [WasmStorageImplementation.opfsShared], [WasmStorageImplementation.opfsLocks]:
///   the origin-private file system, behind one shared worker or with Web
///   Locks around every access.
/// - [WasmStorageImplementation.sharedIndexedDb]: IndexedDB behind one
///   shared worker that serialises every tab. Its writes reach IndexedDB
///   asynchronously after a commit (no durability guarantee at commit).
///
/// Refused:
/// - [WasmStorageImplementation.inMemory]: keeps nothing.
/// - [WasmStorageImplementation.unsafeIndexedDb]: a per-tab copy of the file
///   over IndexedDB with no cross-tab coordination; drift documents it as
///   unable to prevent data races between tabs. Single-tab ownership comes
///   from the Web Lock the vault session takes BEFORE it opens
///   (`vault_owner_web.dart`), but this function cannot verify that a lock
///   is held, and a writer that bypasses the session (or a lock lost
///   mid-write) would let two tabs overwrite each other's MLS state, which
///   is not recoverable. So it stays refused here; accepting it would need
///   a check in this open itself, not only the session's lock.
const Set<WasmStorageImplementation> kVaultAcceptedWebStorages = {
  WasmStorageImplementation.opfsShared,
  WasmStorageImplementation.opfsLocks,
  WasmStorageImplementation.sharedIndexedDb,
};

/// Whether the vault may live on the web storage drift chose.
bool isAcceptedVaultWebStorage(WasmStorageImplementation chosen) =>
    kVaultAcceptedWebStorages.contains(chosen);

/// False when drift's probe reported a failed worker
/// ([MissingBrowserFeature.workerError], which drift swallows): such a
/// probe is refused before both opening and wiping on the web.
///
/// True does NOT mean every existing copy was listed. Other gaps can also
/// hide an existing copy and are NOT detected here: a missing
/// [MissingBrowserFeature.fileSystemAccess] or
/// [MissingBrowserFeature.indexedDb], missing dedicated workers together
/// with missing nested workers, and a silent false answer from drift's
/// existence check. The storage-marker task (outside the vault) covers
/// those.
bool isTrustedVaultWebProbe(Set<MissingBrowserFeature> missingFeatures) =>
    !missingFeatures.contains(MissingBrowserFeature.workerError);

/// The web storage the vault database [name] opens on, from drift's probe:
/// the storages this browser offers ([available]), the drift databases
/// that already exist ([existing], as `(storage API, name)`) and what the
/// probe could not check ([missingFeatures]).
///
/// - [missingFeatures] contains [MissingBrowserFeature.workerError]: the
///   probe is refused and the result is [VaultOpenException] with
///   [VaultStatus.unavailable]. drift swallows a failed worker and only
///   records this flag; the databases that worker would have listed (an
///   OPFS vault, say) are then missing from [existing], and opening would
///   create an empty vault next to the real one.
///
/// Otherwise this mirrors drift's own choice in `WasmDatabase.open`: a
/// database that already exists stays in its storage API while some
/// storage of that API is available (the best one is used); otherwise the
/// best available storage. Then:
///
/// - a database named [name] exists under another storage API than the
///   choice (or under two): [VaultStatus.storageChanged]. Opening would
///   show an empty vault as ready while the real one sits in the other
///   storage.
/// - the choice is not in [kVaultAcceptedWebStorages]:
///   [VaultStatus.unavailable].
///
/// - [expectedStorage] (the storage marker the vault session keeps outside
///   the vault: the [WasmStorageImplementation.name] the vault was created
///   in) is given and no copy of [name] is listed under that storage's API,
///   or the storage this would choose is of another API:
///   [VaultStatus.storageChanged], decided BEFORE anything is opened or
///   created. This closes the probe gaps listed below: a copy the probe
///   cannot see is never answered with a new, empty vault. Storages are
///   compared by API ([WebStorageApi]): `opfsShared` and `opfsLocks` reach
///   the same OPFS file. A name that is not an accepted web storage is
///   [VaultStatus.unavailable] (fail closed). Null: no marker (a first run).
///
/// Never [VaultStatus.keyLost]. Pure, so the VM tests cover every case.
///
/// Known limit without [expectedStorage]: only `workerError` is detected. A
/// copy can also be missing from [existing] without it: when
/// `fileSystemAccess` or `indexedDb` is missing, when dedicated workers are
/// missing together with nested workers, or when drift's existence check
/// silently answers "not present". The storage marker ([expectedStorage])
/// closes them.
WasmStorageImplementation chooseVaultWebStorage({
  required Iterable<WasmStorageImplementation> available,
  required Iterable<ExistingDatabase> existing,
  required Set<MissingBrowserFeature> missingFeatures,
  required String name,
  String? expectedStorage,
  bool create = true,
}) {
  if (!isTrustedVaultWebProbe(missingFeatures)) {
    throw const VaultOpenException(VaultStatus.unavailable);
  }
  final ranked = [...available]..sort((a, b) => a.index - b.index);
  final mine = [
    for (final (api, existingName) in existing)
      if (existingName == name) api,
  ];
  // [create] false (the flag is not on): a vault is only ever opened, never
  // started. No copy listed in any storage means nothing is opened or
  // created ([VaultStatus.unavailable]); a copy under another storage than
  // [expectedStorage] still falls through to [VaultStatus.storageChanged].
  if (!create && mine.isEmpty) {
    throw const VaultOpenException(VaultStatus.unavailable);
  }
  var chosen = ranked.isEmpty
      ? WasmStorageImplementation.inMemory
      : ranked.first;
  for (final api in mine) {
    final sameApi = ranked.where((s) => s.storageApi == api);
    if (sameApi.isNotEmpty) {
      chosen = sameApi.first;
      break;
    }
  }
  if (expectedStorage != null) {
    final expectedApi = vaultWebStorageApi(expectedStorage);
    if (expectedApi == null) {
      throw const VaultOpenException(VaultStatus.unavailable);
    }
    if (!mine.contains(expectedApi) || chosen.storageApi != expectedApi) {
      throw const VaultOpenException(VaultStatus.storageChanged);
    }
  }
  if (mine.any((api) => api != chosen.storageApi)) {
    throw const VaultOpenException(VaultStatus.storageChanged);
  }
  if (!isAcceptedVaultWebStorage(chosen)) {
    throw const VaultOpenException(VaultStatus.unavailable);
  }
  return chosen;
}

/// The storage API of an accepted web storage name
/// ([WasmStorageImplementation.name] in [kVaultAcceptedWebStorages]); null
/// for any other name (`native`, `inMemory`, `unsafeIndexedDb`, garbage).
WebStorageApi? vaultWebStorageApi(String storageName) {
  for (final s in kVaultAcceptedWebStorages) {
    if (s.name == storageName) return s.storageApi;
  }
  return null;
}

/// The web wipe's marker check: throws [VaultOpenException] with
/// [VaultStatus.unavailable] when [expectedStorage] is given and no copy of
/// [name] is listed under its storage API (or the name is not an accepted
/// web storage). Null passes. Pure, for the VM tests.
void checkVaultWipeListed({
  required Iterable<ExistingDatabase> existing,
  required String name,
  required String? expectedStorage,
}) {
  if (expectedStorage == null) return;
  final api = vaultWebStorageApi(expectedStorage);
  final listed = existing.any((e) => e.$1 == api && e.$2 == name);
  if (api == null || !listed) {
    throw const VaultOpenException(VaultStatus.unavailable);
  }
}

/// The value of [SecureVault.storageName] for a vault on Android.
const String kVaultNativeStorage = 'native';

/// The storage chosen for the last vault database opened on the web; null
/// elsewhere or before any open.
@visibleForTesting
WasmStorageImplementation? get lastVaultWebStorage => impl.lastWebStorage;

/// How long opening or wiping the platform storage may take.
const Duration _platformTimeout = Duration(seconds: 30);

/// How long a whole platform wipe may take (every copy on the web).
const Duration _wipeTimeout = Duration(seconds: 60);

Future<void> _closeConnection(DatabaseConnection connection) async {
  try {
    await connection.executor.close();
  } catch (_) {
    // Dropped either way.
  }
}

/// Opens the platform connection of [uid]'s vault and names the storage it
/// is on; failures are [VaultOpenException]. A connection that arrives
/// after the timeout is closed.
Future<(VaultDatabase, String)> _openDatabase(
  String uid,
  String? expectedStorage,
  bool create, {
  bool readOnly = false,
}) async {
  if (uid.isEmpty) throw ArgumentError.value(uid, 'uid', 'empty');
  final pending = impl.openPlatformVaultConnection(
    vaultDatabaseName(uid),
    expectedStorage: expectedStorage,
    create: create,
    readOnly: readOnly,
  );
  try {
    final (connection, storage) = await pending.timeout(_platformTimeout);
    return (VaultDatabase(connection), storage);
  } on VaultOpenException {
    rethrow;
  } on TimeoutException {
    unawaited(
      pending.then((r) => _closeConnection(r.$1), onError: (Object _) {}),
    );
    throw const VaultOpenException(VaultStatus.unavailable);
  } catch (_) {
    throw const VaultOpenException(VaultStatus.unavailable);
  }
}

/// Opens [uid]'s vault with [cipher] (the cipher of the same [uid]).
///
/// One database per user, `vaultDatabaseName(uid)`: on Android
/// `<name>.sqlite` in the app's private documents directory; on the web an
/// OPFS file or a shared-worker IndexedDB database (see
/// [chooseVaultWebStorage]). Never in memory. Never deletes a row.
///
/// [expectedStorage] is the storage marker the session keeps outside the
/// vault ([SecureVault.storageName] of the open that created it). On the web
/// it is checked by [chooseVaultWebStorage] before anything is opened or
/// created; null keeps the plain probe decision. Ignored on Android.
///
/// Throws [VaultOpenException]: [VaultStatus.unsupported] on any platform
/// but Android and the web; [VaultStatus.storageChanged] on the web when
/// the vault exists in another storage than this browser would use now, or
/// is not listed under [expectedStorage];
/// [VaultStatus.unavailable] when the storage cannot be opened or is not
/// durable, or the cipher cannot run; [VaultStatus.keyLost] when the
/// sentinel shows the key no longer opens this vault (the file is left
/// untouched). See [openVaultOnDatabase].
///
/// [create] false (the e2ee_dm flag is not on): only an existing vault is
/// opened. Where none exists (Android: no file, or an empty one; web: no copy
/// listed in any storage; any platform: no `vault_meta` row and no rows) it
/// creates nothing, stamps nothing and throws [VaultOpenException] with
/// [VaultStatus.unavailable]. A web copy listed under another storage than
/// [expectedStorage] stays [VaultStatus.storageChanged].
Future<SecureVault> openVault({
  required String uid,
  required VaultCipher cipher,
  String? expectedStorage,
  bool create = true,
}) async {
  final (db, storage) = await _openDatabase(uid, expectedStorage, create);
  return openVaultOnDatabase(
    db,
    uid: uid,
    cipher: cipher,
    registerAs: vaultDatabaseName(uid),
    storageName: storage,
    create: create,
  );
}

/// [uid]'s existing vault, to read only (Android): a background isolate reads
/// what it needs to show a push while the app, which stays the only writer,
/// may hold the vault. sqlite itself refuses a write on this connection, so
/// no reader can move an encryption state. It creates nothing, and a vault
/// that would need a migration is [VaultStatus.unavailable] until the app has
/// opened it. Close it as soon as the reading is done.
Future<SecureVault> openVaultReadOnly({
  required String uid,
  required VaultCipher cipher,
}) async {
  final (db, storage) = await _openDatabase(uid, null, false, readOnly: true);
  return openVaultOnDatabase(
    db,
    uid: uid,
    cipher: cipher,
    storageName: storage,
    create: false,
  );
}

/// Erases every copy of [uid]'s vault that the platform can find: on
/// Android the one file; on the web every copy drift's storage probe LISTS
/// (OPFS and IndexedDB). A web copy in a storage the probe cannot list
/// survives, and without [expectedStorage] this call still succeeds; with
/// it, an unlisted marked copy makes the wipe refuse instead. No cipher is
/// needed (so it works when the key is lost or unavailable). Delete the
/// platform key separately (`deleteVaultKey`), after this succeeds.
///
/// Call it ONLY for an explicit user reset or sign-out, for a previous user
/// when a different user signs in, or after a key loss the session has
/// confirmed. NEVER call it because of [VaultStatus.storageChanged]: that
/// status means the history exists in another storage, and this would
/// destroy it.
///
/// Throws [StateError] while a vault of [uid] opened by [openVault] is open
/// in this isolate (close it first). Another tab or isolate is not seen by
/// that check. A wipe that outlives its timeout is abandoned and deletes
/// nothing more (see [runAbandonableVaultWipe]).
///
/// Every row is deleted and the file rebuilt (`VACUUM`, with
/// `secure_delete` on), then the storage itself is removed where the
/// platform allows it:
/// - Android: the `.sqlite` file and its `-journal`/`-wal`/`-shm` sidecars.
/// - Web: an OPFS copy is deleted (best effort: a file still held by a
///   worker is refused; its rows are already gone). An IndexedDB copy
///   stays as an empty, rebuilt vault schema, because a blocked IndexedDB
///   delete cannot be cancelled and could later delete a vault reopened in
///   the meantime (see `vault_open_web.dart`).
///
/// Must not run while a [SecureVault] of [uid] is open. Throws
/// [VaultOpenException] ([VaultStatus.unsupported],
/// [VaultStatus.unavailable] when the rows could not be deleted).
///
/// [expectedStorage] (the session's storage marker): on the web, when no
/// copy is listed under that storage's API the wipe throws
/// [VaultStatus.unavailable] and deletes nothing, so it never reports
/// success while the real copy is unlisted. Null (the explicit reset of a
/// `storageChanged` vault) erases whatever is listed. Ignored on Android.
Future<void> wipeVaultFile({
  required String uid,
  String? expectedStorage,
}) async {
  if (uid.isEmpty) throw ArgumentError.value(uid, 'uid', 'empty');
  return wipeVaultFileForAlias(
    alias: vaultKeyAlias(uid),
    expectedStorage: expectedStorage,
  );
}

/// [wipeVaultFile] by the vault's key [alias] ([vaultKeyAlias] of the uid),
/// for a caller that keeps no uid (the vault session's markers). A value
/// that is not an alias fails with [ArgumentError]; otherwise the same
/// contract as [wipeVaultFile].
Future<void> wipeVaultFileForAlias({
  required String alias,
  String? expectedStorage,
}) async {
  final name = vaultDatabaseNameForAlias(alias);
  if (isVaultOpenInProcess(name)) {
    throw StateError('wipeVaultFile while the vault is open; close it first.');
  }
  return runAbandonableVaultWipe(
    name,
    (stop) => impl.wipePlatformVaultFile(
      name,
      expectedStorage: expectedStorage,
      stop: stop,
    ),
  );
}

/// Asked by a running platform wipe immediately before each destructive
/// step (a row delete, `VACUUM`, a file or database delete): true means
/// stop at once and delete nothing more.
typedef VaultWipeStop = bool Function();

/// Runs one platform wipe of the vault database [name] under a [timeout].
///
/// A timeout cannot cancel the platform work (a stalled web probe or open,
/// a hung isolate), and the session may meanwhile retry and open a FRESH
/// vault under the same name. So the moment [wipe] times out, fails or
/// finishes it is ABANDONED: the [VaultWipeStop] it was handed answers true
/// from then on, as it does whenever a vault named [name] is open in this
/// isolate ([isVaultOpenInProcess]). A late-resuming wipe therefore deletes
/// nothing: it stops before its next row delete, `VACUUM` or file delete,
/// and closes any connection that arrives late. A step that had already
/// started before the timeout is not interrupted (one row-delete
/// transaction, or one file delete); that window is bounded by the step
/// itself. A timeout or any other failure is [VaultStatus.unavailable].
@visibleForTesting
Future<void> runAbandonableVaultWipe(
  String name,
  Future<void> Function(VaultWipeStop stop) wipe, {
  Duration timeout = _wipeTimeout,
}) async {
  var abandoned = false;
  bool stop() => abandoned || isVaultOpenInProcess(name);
  try {
    await wipe(stop).timeout(
      timeout,
      onTimeout: () {
        abandoned = true;
        throw const VaultOpenException(VaultStatus.unavailable);
      },
    );
  } on VaultOpenException {
    rethrow;
  } catch (_) {
    throw const VaultOpenException(VaultStatus.unavailable);
  } finally {
    abandoned = true;
  }
}

/// Deletes every row of [db], rebuilds the file, closes [db] and returns the
/// main file path sqlite reported (null or empty when there is no file).
/// The common part of [wipeVaultFile]; a failed row delete is
/// [VaultOpenException] with [VaultStatus.unavailable]. The rebuild
/// (`VACUUM`) is best effort, as in [SecureVault.wipe]: once the rows are
/// deleted (and zeroed by `secure_delete`) a failed VACUUM neither fails the
/// wipe nor stops the file deletion that follows on Android.
///
/// [stop] (see [runAbandonableVaultWipe]) is asked before the connection is
/// used, inside the row-delete transaction before each table (so a wipe
/// stalled in the lazy open rolls back instead of deleting) and before
/// `VACUUM`; true is [VaultStatus.unavailable] with nothing (more) deleted.
/// This call's own [timeout] stops its work the same way.
Future<String?> wipeVaultDatabase(
  VaultDatabase db, {
  Duration timeout = const Duration(seconds: 30),
  VaultWipeStop? stop,
}) async {
  var gaveUp = false;
  bool halted() => gaveUp || (stop?.call() ?? false);
  try {
    return await () async {
      if (halted()) throw StateError('vault wipe stopped');
      await db.deleteAllRows(halt: halted);
      if (halted()) throw StateError('vault wipe stopped');
      try {
        await db.vacuum();
      } catch (_) {
        // Best effort; see above.
      }
      return db.mainFilePath();
    }().timeout(
      timeout,
      onTimeout: () {
        gaveUp = true;
        throw const VaultOpenException(VaultStatus.unavailable);
      },
    );
  } catch (_) {
    throw const VaultOpenException(VaultStatus.unavailable);
  } finally {
    gaveUp = true;
    await db.closeQuietly();
  }
}
