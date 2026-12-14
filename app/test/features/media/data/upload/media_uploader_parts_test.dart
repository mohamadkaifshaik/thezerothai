import 'dart:typed_data';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/media/data/upload/media_repository.dart';
import 'package:dzeroth/features/media/data/upload/media_uploader.dart';
import 'package:dzeroth/features/media/data/upload/video_parts.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/gen/dzeroth/media/v1/media.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:uuid/uuid.dart';

import '../../../../support/fixtures/media_fixtures.dart';

/// A clip of two and a bit parts: parts 0 and 1 are 8 MiB, part 2 is 7 bytes.
ProcessedImage _clip() => ProcessedImage(
  fullBytes: Uint8List(2 * kUploadPartBytes + 7),
  thumbBytes: Uint8List(10),
  width: 64,
  height: 48,
  fullMd5: 'clip-md5',
  thumbMd5: 'thumb-md5',
  blurhash: 'LEHV6nWB2yk8pyo0adR*.7kCMdnj',
  contentType: kVideoContentType,
  thumbContentType: 'image/jpeg',
);

pb.UploadTarget _partedTarget(String mediaId, int round) => pb.UploadTarget(
  mediaId: mediaId,
  thumb: pb.SignedUpload(url: 'https://storage.example/$mediaId/thumb/$round'),
  fullParts: [
    for (var p = 0; p < 3; p++)
      pb.SignedUpload(url: 'https://storage.example/$mediaId/p$p/$round'),
  ],
);

void main() {
  setUpAll(() {
    registerMediaFallbacks();
    registerFallbackValue(<VideoParts?>[]);
  });

  late MockMediaRepository repo;
  late DateTime now;
  late MediaUploader uploader;
  late List<String> putUrls;
  late List<int> putSizes;
  late List<List<VideoParts?>?> sentParts;
  late List<String> keys;
  var round = 0;

  setUp(() {
    repo = MockMediaRepository();
    now = DateTime.utc(2026, 12, 13, 12);
    putUrls = [];
    putSizes = [];
    sentParts = [];
    keys = [];
    round = 0;
    var n = 0;
    uploader = MediaUploader(
      repository: repo,
      clock: () => now,
      uuid: _CountingUuid(() => 'key-${++n}'),
      delay: (_) async {},
    );
    when(
      () => repo.createUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        purpose: any(named: 'purpose'),
        images: any(named: 'images'),
        parts: any(named: 'parts'),
      ),
    ).thenAnswer((call) async {
      keys.add(call.namedArguments[#idempotencyKey] as String);
      sentParts.add(call.namedArguments[#parts] as List<VideoParts?>?);
      return [_partedTarget('m1', ++round)];
    });
    when(
      () => repo.finalizeUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        items: any(named: 'items'),
      ),
    ).thenAnswer((_) async => [readyResult('m1')]);
  });

  /// Every PUT succeeds except the ones [fail] throws for.
  void stubPuts([Object? Function(String url)? fail]) {
    when(() => repo.putObject(any(), any())).thenAnswer((call) async {
      final target = call.positionalArguments[0] as pb.SignedUpload;
      final bytes = call.positionalArguments[1] as Uint8List;
      putUrls.add(target.url);
      putSizes.add(bytes.length);
      final error = fail?.call(target.url);
      if (error != null) throw error;
    });
  }

  Future<UploadOutcome> upload() async => (await uploader.upload(
    purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
    jobs: [UploadJob(id: 'v', image: _clip())],
  )).single;

  test('a video over one part is reserved and PUT in 8 MiB parts', () async {
    stubPuts();

    final out = await upload();

    expect(out.status, UploadOutcomeStatus.ready);
    final parts = sentParts.single!.single!;
    expect(parts.md5s, hasLength(3));
    expect(parts.crc32c, hasLength(8));
    expect(putUrls, [
      'https://storage.example/m1/p0/1',
      'https://storage.example/m1/p1/1',
      'https://storage.example/m1/p2/1',
      'https://storage.example/m1/thumb/1',
    ]);
    expect(putSizes, [kUploadPartBytes, kUploadPartBytes, 7, 10]);
  });

  test('a dropped part is resumed: the retry sends only the missing parts '
      'on the same URLs', () async {
    var failed = false;
    stubPuts((url) {
      if (url.contains('/p1/') && !failed) {
        failed = true;
        return const NetworkException('The upload could not reach storage.');
      }
      return null;
    });

    final first = await upload();
    expect(first.status, UploadOutcomeStatus.failed);
    expect(putUrls, hasLength(2), reason: 'part 0, then part 1 failed');
    putUrls.clear();

    final second = await upload();

    expect(second.status, UploadOutcomeStatus.ready);
    expect(putUrls, [
      'https://storage.example/m1/p1/1',
      'https://storage.example/m1/p2/1',
      'https://storage.example/m1/thumb/1',
    ]);
    expect(keys, hasLength(1), reason: 'the URLs were still valid');
  });

  test('expired URLs are re-signed under the same key and the parts '
      'already stored are not sent again', () async {
    stubPuts(
      (url) =>
          url.endsWith('/p2/1') ? const StorageRefusedException(403) : null,
    );

    final first = await upload();
    expect(first.status, UploadOutcomeStatus.failed);
    putUrls.clear();

    final second = await upload();

    expect(second.status, UploadOutcomeStatus.ready);
    expect(keys, hasLength(2));
    expect(keys[1], keys[0], reason: 'a replay re-signs the same media id');
    expect(putUrls, [
      'https://storage.example/m1/p2/2',
      'https://storage.example/m1/thumb/2',
    ]);
  });

  test('a part the server did not find is sent again with the rest', () async {
    stubPuts();
    var finalizes = 0;
    when(
      () => repo.finalizeUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        items: any(named: 'items'),
      ),
    ).thenAnswer((_) async {
      // The first call and its three quiet repeats (a video waits out a
      // busy screening slot) all find a part missing.
      if (++finalizes <= 4) {
        throw const MediaNotReadyException(
          'The upload is not complete yet.',
          mediaId: 'm1',
        );
      }
      return [readyResult('m1')];
    });

    await expectLater(upload(), throwsA(isA<MediaNotReadyException>()));
    putUrls.clear();
    final out = await upload();

    expect(out.status, UploadOutcomeStatus.ready);
    expect(putUrls, hasLength(4), reason: 'every part and the thumbnail');
  });

  test('a short video and every photo still go up in one PUT', () async {
    when(
      () => repo.createUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        purpose: any(named: 'purpose'),
        images: any(named: 'images'),
        parts: any(named: 'parts'),
      ),
    ).thenAnswer((call) async {
      sentParts.add(call.namedArguments[#parts] as List<VideoParts?>?);
      return [uploadTarget('m1')];
    });
    stubPuts();

    final out = await uploader.upload(
      purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
      jobs: [UploadJob(id: 'a', image: fakeProcessed())],
    );

    expect(out.single.status, UploadOutcomeStatus.ready);
    expect(sentParts.single, isNull);
    expect(putUrls, hasLength(2));
  });
}

class _CountingUuid implements Uuid {
  _CountingUuid(this._next);
  final String Function() _next;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #v4) return _next();
    return super.noSuchMethod(invocation);
  }
}
