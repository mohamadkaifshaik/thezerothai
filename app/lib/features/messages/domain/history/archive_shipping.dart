import 'dart:typed_data';

import 'package:fixnum/fixnum.dart' show Int64;

import '../../../../core/crypto/crypto_engine.dart';
import '../../../../core/crypto/crypto_types.dart';
import '../../../../core/vault/secure_vault.dart';
import '../../../../core/vault/vault_session.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'archived_messages.dart';
import 'message_archive.dart';

/// The vault closed while an archive was made or taken.
class ArchiveInterrupted implements Exception {
  const ArchiveInterrupted();
}

/// Packs the messages of the vault into the sealed files of an archive, and
/// takes them out again: the same for the history of a new device and for a
/// backup.
class ArchiveShipping {
  ArchiveShipping({
    required this._session,
    required this._engine,
    required this._now,
  });

  final VaultSession _session;
  final CryptoEngine Function() _engine;
  final DateTime Function() _now;

  void _same(SecureVault vault) {
    if (!identical(_session.vault, vault)) throw const ArchiveInterrupted();
  }

  Future<String> newId() async => [
    for (final b in await _engine().randomBytes(16))
      b.toRadixString(16).padLeft(2, '0'),
  ].join();

  /// Uploads every message of [vault] under a fresh key. Answers the header
  /// that opens it, or null when there is none. [gently]: leaves the app time
  /// in between.
  Future<pb.ArchiveHeader?> pack(
    SecureVault vault,
    String archiveId, {
    required Future<void> Function(int file, Uint8List sealed) upload,
    void Function(double done)? onProgress,
    bool gently = false,
  }) async {
    final engine = _engine();
    final key = await engine.randomBytes(32);
    final sizes = <int>[];
    var messages = 0;
    Future<void> ship(Uint8List file) async {
      _same(vault);
      final n = sizes.length;
      await upload(n, await sealArchiveFile(engine, key, archiveId, n, file));
      sizes.add(file.length);
    }

    final packer = ArchivePacker();
    await for (final m in archivableMessages(
      vault,
      now: _now,
      gently: gently,
      onConversation: (done, of) => onProgress?.call(done / of * 0.95),
    )) {
      final full = packer.add(m);
      messages++;
      if (full == null) continue;
      await ship(full);
      // Half a gigabyte of text. The rest stays on this device.
      if (sizes.length == kArchiveFilesMax - 1) break;
    }
    if (packer.finish() case final rest?) await ship(rest);
    _same(vault);
    if (messages == 0) return null;
    return pb.ArchiveHeader(
      version: kArchiveVersion,
      archiveId: archiveId,
      key: key,
      fileSizes: [for (final s in sizes) Int64(s)],
      messages: messages,
      createdAtMicros: Int64(_now().microsecondsSinceEpoch),
    );
  }

  /// Puts the messages of the archive of [header] into [vault]. Answers how
  /// many are new there. [ArchiveException] when a file is not what the header
  /// says; what came before it stays. Can be repeated.
  Future<int> unpack(
    SecureVault vault,
    pb.ArchiveHeader header, {
    required Future<Uint8List> Function(int file, int maxBytes) download,
    void Function(double done)? onProgress,
  }) async {
    final engine = _engine();
    final sizes = [for (final s in header.fileSizes) s.toInt()];
    var added = 0;
    for (final (file, size) in sizes.indexed) {
      onProgress?.call(file / sizes.length);
      final Uint8List plain;
      try {
        plain = await openArchiveFile(
          engine,
          Uint8List.fromList(header.key),
          header.archiveId,
          file,
          size,
          await download(file, sealedArchiveSize(size)),
        );
      } on MlsException catch (e) {
        if (e.code != MlsErrorCode.badInput) rethrow;
        throw const ArchiveException();
      }
      final batch = <pb.ArchivedMessage>[];
      Future<void> store() async {
        _same(vault);
        added += await _session.runWrite(
          (v) => storeArchived(v, batch, now: _now()),
        );
        batch.clear();
      }

      for (final m in unpackArchive(plain)) {
        batch.add(m);
        if (batch.length == kArchivePage) await store();
      }
      if (batch.isNotEmpty) await store();
    }
    onProgress?.call(1);
    return added;
  }
}

/// The header in [bytes], if it is that of the archive [id] with [files] files;
/// [ArchiveException] otherwise.
pb.ArchiveHeader checkedArchiveHeader(Uint8List bytes, String id, int files) {
  try {
    final h = pb.ArchiveHeader.fromBuffer(bytes);
    if (h.version == kArchiveVersion &&
        h.archiveId == id &&
        h.key.length == 32 &&
        h.fileSizes.length == files &&
        files <= kArchiveFilesMax &&
        h.fileSizes.every((s) => s > Int64.ZERO && s <= kArchiveFileBytes)) {
      return h;
    }
  } on Object {
    // Below.
  }
  throw const ArchiveException();
}
