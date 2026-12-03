import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/features/media/data/media_repository.dart';
import 'package:dzeroth/features/media/data/media_uploader.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/gen/dzeroth/media/v1/media.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/media_fixtures.dart';

/// Quick uploads: the pictures of one post go up at the same time (each
/// full file before its thumbnail), and a large file reports its progress
/// as its bytes go out rather than only when it is done.
void main() {
  setUpAll(registerMediaFallbacks);

  late MockMediaRepository repo;
  late MediaUploader uploader;

  setUp(() {
    repo = MockMediaRepository();
    uploader = MediaUploader(repository: repo);
    when(
      () => repo.finalizeUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        items: any(named: 'items'),
      ),
    ).thenAnswer((invocation) async {
      final items =
          invocation.namedArguments[#items] as List<FinalizeRequestItem>;
      return [for (final item in items) readyResult(item.mediaId)];
    });
  });

  void stubCreate(List<String> ids) => when(
    () => repo.createUpload(
      idempotencyKey: any(named: 'idempotencyKey'),
      purpose: any(named: 'purpose'),
      images: any(named: 'images'),
    ),
  ).thenAnswer((_) async => [for (final id in ids) uploadTarget(id)]);

  test('the pictures of one post upload at the same time', () async {
    stubCreate(['m1', 'm2', 'm3']);
    final open = <String, Completer<void>>{};
    when(() => repo.putObject(any(), any())).thenAnswer((invocation) {
      final target = invocation.positionalArguments.first as pb.SignedUpload;
      return (open[target.url] = Completer<void>()).future;
    });

    final done = uploader.upload(
      purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
      jobs: [
        for (final id in ['a', 'b', 'c'])
          UploadJob(id: id, image: fakeProcessed(id)),
      ],
    );
    await pumpEventQueue();
    // All three full files are on the wire together; no thumbnail yet.
    expect(open.keys, [
      for (final m in ['m1', 'm2', 'm3']) 'https://storage.example/upload/$m',
    ]);

    var finished = false;
    unawaited(done.then((_) => finished = true));
    while (!finished) {
      for (final gate in open.values) {
        if (!gate.isCompleted) gate.complete();
      }
      await pumpEventQueue();
    }
    final out = await done;
    expect(out.map((o) => o.mediaId), ['m1', 'm2', 'm3']);
    expect(open, hasLength(6));
  });

  test('a large file reports progress while its bytes go out', () async {
    stubCreate(['m1']);
    const size = 1 << 20;
    final video = ProcessedImage(
      fullBytes: Uint8List(size),
      thumbBytes: Uint8List(1000),
      width: 1080,
      height: 1920,
      fullMd5: 'full-v',
      thumbMd5: 'thumb-v',
      blurhash: 'LEHV6nWB2yk8pyo0adR*.7kCMdnj',
      contentType: kVideoContentType,
      thumbContentType: 'image/jpeg',
    );
    when(() => repo.putObject(any(), any(), onSent: any(named: 'onSent')))
        .thenAnswer((invocation) async {
          // Only the large file streams; the small thumbnail goes in one piece.
          final onSent =
              invocation.namedArguments[#onSent] as void Function(int sent)?;
          final bytes = invocation.positionalArguments[1] as Uint8List;
          onSent?.call(bytes.length ~/ 2);
          onSent?.call(bytes.length);
        });
    final progress = <double>[];

    await uploader.upload(
      purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
      jobs: [UploadJob(id: 'v', image: video)],
      onProgress: (_, p) => progress.add(p),
    );

    expect(progress.first, closeTo(0.5 * size / (size + 1000), 1e-9));
    expect(progress.last, 1);
    expect(progress, orderedEquals([...progress]..sort()));
  });
}
