import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import '../../../../core/crypto/crypto_engine.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;

/// The version of [pb.ArchiveHeader] and of the files.
const kArchiveVersion = 1;

/// The plaintext of one sealed part, the most the engine takes.
const kArchivePartBytes = 1 << 20;

/// The plaintext of one file: small enough for a slow network and to hold in
/// memory.
const kArchiveFileBytes = 8 * kArchivePartBytes;

/// The most files of an archive (the server's `MaxArchiveFiles`).
const kArchiveFilesMax = 64;

/// What the engine adds to a part: a nonce and a tag.
const kArchiveSealBytes = 28;

/// Something in an archive is not what it should be. No detail: the cause is
/// not the person's.
class ArchiveException implements Exception {
  const ArchiveException();
}

/// Puts messages into files of [kArchiveFileBytes] at most.
class ArchivePacker {
  final _file = BytesBuilder(copy: false);

  /// Adds [message]; answers the file it did not fit in any more, or null.
  Uint8List? add(pb.ArchivedMessage message) {
    final bytes = message.writeToBuffer();
    final head = _varint(bytes.length);
    if (head.length + bytes.length > kArchiveFileBytes) {
      throw const ArchiveException();
    }
    final full = _file.length + head.length + bytes.length > kArchiveFileBytes
        ? _file.takeBytes()
        : null;
    _file
      ..add(head)
      ..add(bytes);
    return full;
  }

  /// The last file, or null when nothing is left.
  Uint8List? finish() => _file.isEmpty ? null : _file.takeBytes();

  static Uint8List _varint(int n) {
    final out = <int>[];
    var v = n;
    while (v > 0x7f) {
      out.add(v & 0x7f | 0x80);
      v >>= 7;
    }
    return Uint8List.fromList(out..add(v));
  }
}

/// The messages of the [file] an [ArchivePacker] made.
Iterable<pb.ArchivedMessage> unpackArchive(Uint8List file) sync* {
  var at = 0;
  while (at < file.length) {
    var length = 0;
    for (var shift = 0; ; shift += 7) {
      if (at >= file.length || shift > 28) throw const ArchiveException();
      final b = file[at++];
      length |= (b & 0x7f) << shift;
      if (b < 0x80) break;
    }
    if (length > file.length - at) throw const ArchiveException();
    final pb.ArchivedMessage message;
    try {
      message = pb.ArchivedMessage.fromBuffer(
        Uint8List.sublistView(file, at, at + length),
      );
    } on Object {
      throw const ArchiveException();
    }
    at += length;
    yield message;
  }
}

int _partsOf(int length) =>
    (length + kArchivePartBytes - 1) ~/ kArchivePartBytes;

/// The size of the sealed form of a file of [length] bytes.
int sealedArchiveSize(int length) =>
    length + _partsOf(length) * kArchiveSealBytes;

/// Binds a part to its place: another archive, file, order or length does not
/// open.
Uint8List _aad(String archiveId, int file, int part, int length) =>
    utf8.encode('dz-archive-v1|$archiveId|$file|$part|$length');

/// [plain], file number [file] of the archive, sealed part by part.
Future<Uint8List> sealArchiveFile(
  CryptoEngine engine,
  Uint8List key,
  String archiveId,
  int file,
  Uint8List plain,
) async {
  final out = BytesBuilder(copy: false);
  for (var part = 0; part < _partsOf(plain.length); part++) {
    final from = part * kArchivePartBytes;
    out.add(
      await engine.seal(
        key,
        _aad(archiveId, file, part, plain.length),
        Uint8List.sublistView(
          plain,
          from,
          math.min(plain.length, from + kArchivePartBytes),
        ),
      ),
    );
  }
  return out.takeBytes();
}

/// What [sealArchiveFile] sealed; [length] is the size its header names.
Future<Uint8List> openArchiveFile(
  CryptoEngine engine,
  Uint8List key,
  String archiveId,
  int file,
  int length,
  Uint8List sealed,
) async {
  if (length <= 0 ||
      length > kArchiveFileBytes ||
      sealed.length != sealedArchiveSize(length)) {
    throw const ArchiveException();
  }
  const sealedPart = kArchivePartBytes + kArchiveSealBytes;
  final out = BytesBuilder(copy: false);
  for (var part = 0; part < _partsOf(length); part++) {
    final from = part * sealedPart;
    out.add(
      await engine.open(
        key,
        _aad(archiveId, file, part, length),
        Uint8List.sublistView(
          sealed,
          from,
          math.min(sealed.length, from + sealedPart),
        ),
      ),
    );
  }
  final plain = out.takeBytes();
  if (plain.length != length) throw const ArchiveException();
  return plain;
}
