import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dzeroth/features/media/data/upload/video_parts.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fixtures/media_fixtures.dart';

void main() {
  test('CRC32C matches the Castagnoli check value and continues', () {
    final digits = Uint8List.fromList(utf8.encode('123456789'));
    expect(crc32cUpdate(0, digits), 0xE3069283);
    expect(crc32cUpdate(0, Uint8List(0)), 0);
    final first = crc32cUpdate(0, Uint8List.sublistView(digits, 0, 4));
    expect(crc32cUpdate(first, Uint8List.sublistView(digits, 4)), 0xE3069283);
  });

  test('a file is cut into 8 MiB parts, the last holding the rest', () async {
    final bytes = Uint8List(kUploadPartBytes + 5);
    for (var i = 0; i < bytes.length; i++) {
      bytes[i] = i * 31 & 0xFF;
    }
    expect(partCount(bytes.length), 2);
    expect(partOf(bytes, 1), hasLength(5));

    final parts = await videoPartsOf(bytes);

    expect(parts.md5s, [
      base64.encode(md5.convert(partOf(bytes, 0)).bytes),
      base64.encode(md5.convert(partOf(bytes, 1)).bytes),
    ]);
    final crc = ByteData(4)..setUint32(0, crc32cUpdate(0, bytes));
    expect(parts.crc32c, base64.encode(crc.buffer.asUint8List()));
    expect(parts.crc32c, hasLength(8));
  });

  test('only a video larger than one part goes up in parts', () {
    ProcessedImage video(int n) => ProcessedImage(
      fullBytes: Uint8List(n),
      thumbBytes: Uint8List(1),
      width: 64,
      height: 48,
      fullMd5: 'm',
      thumbMd5: 't',
      blurhash: '',
      contentType: kVideoContentType,
    );
    expect(uploadsInParts(video(kUploadPartBytes)), isFalse);
    expect(uploadsInParts(video(kUploadPartBytes + 1)), isTrue);
    expect(uploadsInParts(fakeProcessed()), isFalse);
  });
}
