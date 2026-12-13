import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../domain/processed_image.dart';

/// Size of every part of a video uploaded in parts but the last (backend
/// `media.UploadPartBytes`). A dropped connection costs at most one part.
const kUploadPartBytes = 8 * 1024 * 1024;

/// What CreateUpload needs to sign a video in parts: the base64 MD5 of each
/// [kUploadPartBytes] part and the base64 big-endian CRC32C of the whole file
/// (the server checks the composed object against it).
class VideoParts {
  const VideoParts({required this.md5s, required this.crc32c});
  final List<String> md5s;
  final String crc32c;
}

/// A video larger than one part goes up in parts; everything else in one PUT.
bool uploadsInParts(ProcessedImage image) =>
    image.contentType == kVideoContentType &&
    image.fullBytes.length > kUploadPartBytes;

/// Part [index] of [bytes], without copying.
Uint8List partOf(Uint8List bytes, int index) {
  final start = index * kUploadPartBytes;
  final end = start + kUploadPartBytes < bytes.length
      ? start + kUploadPartBytes
      : bytes.length;
  return Uint8List.sublistView(bytes, start, end);
}

/// How many parts [length] bytes are cut into.
int partCount(int length) =>
    (length + kUploadPartBytes - 1) ~/ kUploadPartBytes;

/// Hashes [bytes] in 256 KiB slices, yielding to the event loop between them
/// so a 96 MiB clip does not freeze the UI (web has no isolate here).
Future<VideoParts> videoPartsOf(Uint8List bytes) async {
  const slice = 256 * 1024;
  final md5s = <String>[];
  var crc = 0;
  for (var p = 0; p < partCount(bytes.length); p++) {
    final part = partOf(bytes, p);
    late Digest digest;
    final sink = md5.startChunkedConversion(
      ChunkedConversionSink<Digest>.withCallback((d) => digest = d.single),
    );
    for (var at = 0; at < part.length; at += slice) {
      final end = at + slice < part.length ? at + slice : part.length;
      final view = Uint8List.sublistView(part, at, end);
      sink.add(view);
      crc = crc32cUpdate(crc, view);
      await Future<void>.delayed(Duration.zero);
    }
    sink.close();
    md5s.add(base64.encode(digest.bytes));
  }
  final out = ByteData(4)..setUint32(0, crc);
  return VideoParts(
    md5s: md5s,
    crc32c: base64.encode(out.buffer.asUint8List()),
  );
}

/// CRC32C (Castagnoli, reflected polynomial 0x82F63B78) of [bytes], continuing
/// from [crc] (0 to start). The same value GCS keeps for every object.
int crc32cUpdate(int crc, Uint8List bytes) {
  var c = (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  final table = _crc32cTable;
  for (var i = 0; i < bytes.length; i++) {
    c = table[(c ^ bytes[i]) & 0xFF] ^ (c >>> 8);
  }
  return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
}

final Uint32List _crc32cTable = () {
  final t = Uint32List(256);
  for (var n = 0; n < 256; n++) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0x82F63B78 ^ (c >>> 1) : c >>> 1;
    }
    t[n] = c;
  }
  return t;
}();
