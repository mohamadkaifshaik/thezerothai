import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

import '../../../../core/crypto/crypto_engine.dart';
import '../../../../core/crypto/crypto_types.dart';
import '../../../../core/vault/secure_vault.dart';
import '../../../../core/vault/vault_session.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'archive_shipping.dart';

/// The wire name of FEATURE_ENCRYPTED_BACKUP.
const kFeatureEncryptedBackup = 'encrypted_backup';

/// How often a backup is made by itself, and for how long it waits for a
/// network that costs nothing.
const kBackupEvery = Duration(days: 1);
const kBackupOnMeteredAfter = Duration(days: 7);

/// The backup RPCs and the transfer of their files.
abstract interface class BackupApi {
  Future<void> upload(String archiveId, int file, Uint8List sealed);

  Future<void> put(pb.PutBackupRequest request);

  /// The newest first.
  Future<List<pb.Backup>> list();

  Future<Uint8List> download(
    String archiveId,
    String deviceId,
    int file, {
    required int maxBytes,
  });

  Future<void> delete(String archiveId);
}

/// The recovery code does not open the backup.
class WrongBackupCode implements Exception {
  const WrongBackupCode();
}

/// The backup of this device, as it knows it. Holds the recovery code: no
/// `toString`.
class BackupState {
  const BackupState({required this.code, this.archiveId, this.madeAt});

  /// 32 characters ([formatBackupCode] shows them).
  final String code;

  /// The last one it made, and when; null before the first.
  final String? archiveId;
  final DateTime? madeAt;
}

/// Letters and digits that are not taken for one another.
const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
const _codeLength = 32;

/// [code] in groups of four, as it is shown and written down.
String formatBackupCode(String code) =>
    [for (var i = 0; i < code.length; i += 4) code.substring(i, i + 4)]
        .join(' ');

/// The code in what a person typed, or null when it is none: in any case, with
/// any spaces and dashes, and with O, I and L for 0 and 1.
String? parseBackupCode(String typed) {
  final code = typed
      .toUpperCase()
      .replaceAll(RegExp(r'[\s-]'), '')
      .replaceAll('O', '0')
      .replaceAll(RegExp('[IL]'), '1');
  return code.length == _codeLength && code.split('').every(_alphabet.contains)
      ? code
      : null;
}

/// A sealed backup of the messages of this device (messages plan P3.2).
///
/// - It is sealed under a key made of a recovery code of 160 random bits, which
///   the person writes down. The server never gets it and nobody can find it
///   out: a lost code is a lost backup. So much chance needs no slow key
///   derivation.
/// - The code stays in the vault of this device, for the next backup and to be
///   shown again.
/// - Each device has its own backup, so that one that has just begun does not
///   replace that of a lost one.
class MessageBackup {
  MessageBackup({
    required this._session,
    required this._engine,
    required this._api,
    this._now = DateTime.now,
    this._onStored,
  });

  final VaultSession _session;
  final CryptoEngine Function() _engine;
  final BackupApi _api;
  final DateTime Function() _now;
  final void Function()? _onStored;
  late final _shipping = ArchiveShipping(
    session: _session,
    engine: _engine,
    now: _now,
  );

  static const _setting = 'messages.backup';

  SecureVault _vault() => _session.vault ?? (throw const ArchiveInterrupted());

  Future<String> _me(SecureVault vault) async => utf8.decode(
    await vault.deviceId() ?? (throw const ArchiveInterrupted()),
    allowMalformed: true,
  );

  /// The backup of this device, or null while it is off.
  Future<BackupState?> state() async {
    final bytes = await _vault().setting(_setting);
    if (bytes == null) return null;
    final m = jsonDecode(utf8.decode(bytes)) as Map<String, Object?>;
    final at = m['at'] as int?;
    return BackupState(
      code: m['code']! as String,
      archiveId: m['id'] as String?,
      madeAt: at == null ? null : DateTime.fromMicrosecondsSinceEpoch(at),
    );
  }

  Future<void> _put(SecureVault vault, BackupState s) {
    if (!identical(_session.vault, vault)) throw const ArchiveInterrupted();
    return _session.runWrite(
      (v) => v.transaction(
        (tx) => tx.putSetting(
          _setting,
          utf8.encode(
            jsonEncode({
              'code': s.code,
              'id': s.archiveId,
              'at': s.madeAt?.microsecondsSinceEpoch,
            }),
          ),
        ),
      ),
    );
  }

  /// A new recovery code.
  Future<String> newCode() async => [
    for (final b in await _engine().randomBytes(_codeLength))
      // 256 is a multiple of 32: every character is as likely.
      _alphabet[b & 31],
  ].join();

  static Uint8List _keyOf(String code) => Uint8List.fromList(
    sha256.convert(utf8.encode('dz-backup-key-v1|$code')).bytes,
  );

  static Uint8List _aad(String archiveId) =>
      utf8.encode('dz-backup-v1|$archiveId');

  /// Turns the backup on with [code], which the person has written down. The
  /// first one is made by [backUp].
  Future<void> turnOn(String code) async {
    final vault = _vault();
    await _put(vault, BackupState(code: code));
  }

  Future<void>? _running;

  /// Makes a backup now. One at a time: a second call waits for the first.
  /// Does nothing while it is off.
  Future<void> backUp({
    void Function(double done)? onProgress,
    bool gently = false,
  }) => _running ??= _backUp(
    onProgress,
    gently,
  ).whenComplete(() => _running = null);

  Future<void> _backUp(
    void Function(double done)? onProgress,
    bool gently,
  ) async {
    final vault = _vault();
    final before = await state();
    if (before == null) return;
    final id = await _shipping.newId();
    final contents = await _shipping.pack(
      vault,
      id,
      upload: (file, sealed) => _api.upload(id, file, sealed),
      onProgress: onProgress,
      gently: gently,
    );
    if (contents != null) {
      await _api.put(
        pb.PutBackupRequest(
          archiveId: id,
          deviceId: await _me(vault),
          header: await _engine().seal(
            _keyOf(before.code),
            _aad(id),
            contents.writeToBuffer(),
          ),
          files: contents.fileSizes.length,
        ),
      );
      // Turned off meanwhile: it is not to stay.
      if ((await state())?.code != before.code) return _api.delete(id);
    }
    await _put(
      vault,
      BackupState(
        code: before.code,
        archiveId: contents == null ? before.archiveId : id,
        madeAt: _now(),
      ),
    );
    onProgress?.call(1);
  }

  /// Makes a backup when it is time for one: once a day, on a [metered] network
  /// once a week. For work nobody waits for.
  Future<void> backUpIfDue({required bool metered}) async {
    final s = await state();
    if (s == null) return;
    final at = s.madeAt;
    if (at != null &&
        _now().difference(at) <
            (metered ? kBackupOnMeteredAfter : kBackupEvery)) {
      return;
    }
    await backUp(gently: true);
  }

  /// The backups on the server, of every device of the person, newest first.
  Future<List<pb.Backup>> stored() => _api.list();

  /// Puts the messages of [backup] into this device. Answers how many are new
  /// here, and when the backup was made: as its device wrote it into it, so the
  /// server cannot pass an old one off as new. [WrongBackupCode] when [code] does not open it. The backup of this
  /// device then goes on with the same code, unless it has one already.
  Future<({int added, DateTime madeAt})> restore(
    pb.Backup backup,
    String code, {
    void Function(double done)? onProgress,
  }) async {
    final vault = _vault();
    final Uint8List opened;
    try {
      opened = await _engine().open(
        _keyOf(code),
        _aad(backup.archiveId),
        Uint8List.fromList(backup.header),
      );
    } on MlsException catch (e) {
      if (e.code != MlsErrorCode.badInput) rethrow;
      throw const WrongBackupCode();
    }
    final header = checkedArchiveHeader(opened, backup.archiveId, backup.files);
    final me = await _me(vault);
    final added = await _shipping.unpack(
      vault,
      header,
      download: (file, maxBytes) =>
          _api.download(backup.archiveId, me, file, maxBytes: maxBytes),
      onProgress: onProgress,
    );
    if (added > 0) _onStored?.call();
    if (await state() == null) await turnOn(code);
    return (
      added: added,
      madeAt: DateTime.fromMicrosecondsSinceEpoch(
        header.createdAtMicros.toInt(),
      ),
    );
  }

  /// Turns the backup of this device off and deletes it.
  Future<void> turnOff() async {
    final id = (await state())?.archiveId;
    if (id != null) await _api.delete(id);
    await _session.runWrite(
      (v) => v.transaction((tx) => tx.deleteSettings(_setting)),
    );
  }

  /// Deletes [backup], of this device or another one.
  Future<void> delete(pb.Backup backup) => _api.delete(backup.archiveId);
}
