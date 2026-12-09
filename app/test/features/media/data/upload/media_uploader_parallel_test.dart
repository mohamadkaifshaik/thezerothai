import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/media/data/upload/media_repository.dart';
import 'package:dzeroth/features/media/data/upload/media_uploader.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/gen/dzeroth/media/v1/media.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/media_fixtures.dart';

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

  /// Numbers the media of each CreateUpload: batch k of the call gets
  /// `b<k>_<i>`. [failCreate] makes that CreateUpload (1-based) throw.
  void stubNumberedCreate({int? failCreate, Object? error}) {
    var creates = 0;
    when(
      () => repo.createUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        purpose: any(named: 'purpose'),
        images: any(named: 'images'),
      ),
    ).thenAnswer((invocation) async {
      final images = invocation.namedArguments[#images] as List;
      creates++;
      if (creates == failCreate) throw error!;
      return [
        for (var i = 0; i < images.length; i++) uploadTarget('b${creates}_$i'),
      ];
    });
  }

  void stubPutOk() =>
      when(() => repo.putObject(any(), any())).thenAnswer((_) async {});

  List<UploadJob> jobsOf(int count) => [
    for (var i = 0; i < count; i++)
      UploadJob(id: 'j$i', image: fakeProcessed('j$i')),
  ];

  test(
    'two batches of four are in flight together, a third waits for one',
    () async {
      stubNumberedCreate();
      final open = <String, Completer<void>>{};
      when(() => repo.putObject(any(), any())).thenAnswer((invocation) {
        final target = invocation.positionalArguments.first as pb.SignedUpload;
        return (open[target.url] = Completer<void>()).future;
      });

      final done = uploader.upload(
        purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
        jobs: jobsOf(12),
      );
      await pumpEventQueue();
      // Batches 1 and 2 are both reserved and their full files are on the
      // wire; batch 3 has not been asked for yet.
      verify(
        () => repo.createUpload(
          idempotencyKey: any(named: 'idempotencyKey'),
          purpose: any(named: 'purpose'),
          images: any(named: 'images'),
        ),
      ).called(2);
      expect(open, hasLength(8));

      var finished = false;
      unawaited(done.then((_) => finished = true));
      while (!finished) {
        for (final gate in open.values) {
          if (!gate.isCompleted) gate.complete();
        }
        await pumpEventQueue();
      }
      final out = await done;
      // Results stay in the order of the jobs, whichever batch finished first.
      expect([for (final o in out) o.id], [for (var i = 0; i < 12; i++) 'j$i']);
      expect(
        [for (final o in out) o.mediaId],
        [
          for (final b in [1, 2, 3])
            for (var i = 0; i < 4; i++) 'b${b}_$i',
        ],
      );
      expect(out.every((o) => o.status == UploadOutcomeStatus.ready), isTrue);
    },
  );

  test('a refused photo in one batch fails only that photo', () async {
    stubNumberedCreate();
    when(() => repo.putObject(any(), any())).thenAnswer((invocation) async {
      final target = invocation.positionalArguments.first as pb.SignedUpload;
      if (target.url == 'https://storage.example/upload/b2_1') {
        throw const StorageRefusedException(403);
      }
    });

    final out = await uploader.upload(
      purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
      jobs: jobsOf(8),
    );

    expect([for (final o in out) o.id], [for (var i = 0; i < 8; i++) 'j$i']);
    final failed = out.singleWhere(
      (o) => o.status == UploadOutcomeStatus.failed,
    );
    expect(failed.id, 'j5');
    expect(failed.error, isA<UploadInterruptedException>());
    expect(
      out.where((o) => o.status == UploadOutcomeStatus.ready).map((o) => o.id),
      ['j0', 'j1', 'j2', 'j3', 'j4', 'j6', 'j7'],
    );
  });

  test(
    'a batch that fails as a whole stops new batches and surfaces its error',
    () async {
      stubNumberedCreate(
        failCreate: 2,
        error: const NetworkException('offline'),
      );
      stubPutOk();

      await expectLater(
        uploader.upload(
          purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
          jobs: jobsOf(12),
        ),
        throwsA(isA<NetworkException>()),
      );
      // The batch that was already in flight finished (its finalize ran);
      // the third batch was never reserved.
      verify(
        () => repo.createUpload(
          idempotencyKey: any(named: 'idempotencyKey'),
          purpose: any(named: 'purpose'),
          images: any(named: 'images'),
        ),
      ).called(2);
      verify(
        () => repo.finalizeUpload(
          idempotencyKey: any(named: 'idempotencyKey'),
          items: any(named: 'items'),
        ),
      ).called(1);
    },
  );
}
