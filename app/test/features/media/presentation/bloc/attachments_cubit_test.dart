import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/media/data/upload/media_repository.dart';
import 'package:dzeroth/features/media/data/upload/media_uploader.dart';
import 'package:dzeroth/features/media/presentation/bloc/attachments_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/media_fixtures.dart';

void main() {
  setUpAll(registerMediaFallbacks);

  late MockMediaRepository repo;
  late FakeImagePicker picker;
  late FakeImageProcessor processor;
  late AttachmentsCubit cubit;

  setUp(() {
    repo = MockMediaRepository();
    picker = FakeImagePicker();
    processor = FakeImageProcessor();
    cubit = AttachmentsCubit(
      picker: picker,
      processor: processor,
      uploader: MediaUploader(repository: repo),
    );
  });

  tearDown(() => cubit.close());

  List<AttachmentStatus> statuses() => [
    for (final a in cubit.state.items) a.status,
  ];

  test('picking adds processed, ready photos in order', () async {
    picker.next = [imageBytes('a'), imageBytes('b')];

    await cubit.pick();

    expect(statuses(), [AttachmentStatus.ready, AttachmentStatus.ready]);
    expect(cubit.state.isSendable, isTrue);
    expect(cubit.state.items.first.previewBytes, isNotNull);
  });

  test(
    'at most twenty photos; the picker is asked only for what is left',
    () async {
      picker.next = [for (var i = 0; i < 19; i++) imageBytes(i.toString())];
      await cubit.pick();
      picker.next = [for (final t in 'defg'.split('')) imageBytes(t)];

      await cubit.pick();

      expect(picker.lastLimit, 1);
      expect(cubit.state.count, 20);
      expect(cubit.state.isFull, isTrue);
      picker.calls = 0;
      await cubit.pick();
      expect(picker.calls, 0, reason: 'full: the picker is not even opened');
    },
  );

  test(
    'a file that is not an image is marked unsupported and blocks Post',
    () async {
      picker.next = [imageBytes('a'), badBytes];

      await cubit.pick();

      expect(statuses(), [
        AttachmentStatus.ready,
        AttachmentStatus.unsupported,
      ]);
      expect(cubit.state.isSendable, isFalse);
      expect(cubit.state.hasUnusable, isTrue);

      cubit.remove(cubit.state.items.last.id);
      expect(cubit.state.isSendable, isTrue);
    },
  );

  test('cancelled picker changes nothing', () async {
    await cubit.pick();

    expect(cubit.state.isEmpty, isTrue);
  });

  test('alt text is trimmed and capped', () async {
    picker.next = [imageBytes('a')];
    await cubit.pick();
    final id = cubit.state.items.single.id;

    cubit.setAltText(id, '  a cat  ');
    expect(cubit.state.items.single.altText, 'a cat');

    cubit.setAltText(id, 'x' * 1500);
    expect(cubit.state.items.single.altText.length, 1000);
  });

  test(
    'uploadAll publishes everything and returns ids and alt texts',
    () async {
      stubHappyUpload(repo);
      picker.next = [imageBytes('a'), imageBytes('b')];
      await cubit.pick();
      cubit.setAltText(cubit.state.items.first.id, 'first');

      final result = await cubit.uploadAll();

      expect(result.mediaIds, ['m1', 'm2']);
      expect(result.altTexts, ['first', '']);
      expect(statuses(), everyElement(AttachmentStatus.uploaded));
    },
  );

  test('restored photos with a media id are not uploaded again', () async {
    stubHappyUpload(repo);
    cubit.restore([
      (image: fakeProcessed('a'), altText: 'kept', mediaId: 'old1'),
      (image: fakeProcessed('b'), altText: '', mediaId: ''),
    ]);
    expect(statuses(), [AttachmentStatus.uploaded, AttachmentStatus.ready]);

    final result = await cubit.uploadAll();

    expect(result.mediaIds, ['old1', 'm1']);
    expect(result.altTexts, ['kept', '']);
    verify(
      () => repo.createUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        purpose: any(named: 'purpose'),
        images: any(that: hasLength(1), named: 'images'),
      ),
    ).called(1);
    // Everything restored as uploaded: no request at all.
    cubit.restore([(image: fakeProcessed('a'), altText: '', mediaId: 'old2')]);
    clearInteractions(repo);
    expect((await cubit.uploadAll()).mediaIds, ['old2']);
    verifyNever(
      () => repo.createUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        purpose: any(named: 'purpose'),
        images: any(named: 'images'),
      ),
    );
  });

  test('a batch the checks could not take leaves the finished ones done, and '
      'the next upload sends only the rest', () async {
    await cubit.close();
    cubit = AttachmentsCubit(
      picker: picker,
      processor: processor,
      uploader: MediaUploader(repository: repo, screeningRetries: 0),
    );
    stubHappyUpload(repo);
    var paused = true;
    when(
      () => repo.finalizeUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        items: any(named: 'items'),
      ),
    ).thenAnswer((invocation) async {
      final items =
          invocation.namedArguments[#items] as List<FinalizeRequestItem>;
      if (paused && items.length < 4) {
        throw const ScreeningUnavailableException('later');
      }
      return [for (final i in items) readyResult(i.mediaId)];
    });
    picker.next = [for (final t in 'abcdef'.split('')) imageBytes(t)];
    await cubit.pick();

    await expectLater(
      cubit.uploadAll(),
      throwsA(isA<ScreeningUnavailableException>()),
    );
    expect(statuses(), [
      for (var i = 0; i < 4; i++) AttachmentStatus.uploaded,
      for (var i = 0; i < 2; i++) AttachmentStatus.unchecked,
    ]);

    paused = false;
    final seen = <AttachmentStatus>{};
    final sub = cubit.stream.listen((s) => seen.add(s.items.last.status));
    final done = await cubit.uploadAll();
    await sub.cancel();
    expect(done.mediaIds, hasLength(6));
    expect(seen, contains(AttachmentStatus.uploading));
  });

  test('markNotUploaded sends the bytes again with fresh media ids', () async {
    stubHappyUpload(repo);
    picker.next = [imageBytes('a')];
    await cubit.pick();
    expect((await cubit.uploadAll()).mediaIds, ['m1']);

    cubit.markNotUploaded();
    expect(statuses(), [AttachmentStatus.ready]);
    expect(cubit.state.items.single.mediaId, isEmpty);

    expect((await cubit.uploadAll()).mediaIds, ['m2']);
  });

  test('no alt text at all sends no alt list', () async {
    stubHappyUpload(repo);
    picker.next = [imageBytes('a')];
    await cubit.pick();

    final result = await cubit.uploadAll();

    expect(result.altTexts, isEmpty);
  });

  test('progress is reported while uploading', () async {
    final gate = Completer<void>();
    stubHappyUpload(repo, onPut: (_) => gate.future);
    picker.next = [imageBytes('a')];
    await cubit.pick();

    final future = cubit.uploadAll();
    await Future<void>.delayed(Duration.zero);
    expect(statuses(), [AttachmentStatus.uploading]);
    expect(cubit.state.isBusy, isTrue);

    gate.complete();
    await future;
    expect(statuses(), [AttachmentStatus.uploaded]);
  });

  test('a failed PUT marks that photo failed and throws; a retry succeeds '
      'without re-reserving', () async {
    var fail = true;
    stubHappyUpload(
      repo,
      onPut: (target) async {
        if (fail) throw const NetworkException('offline');
      },
    );
    picker.next = [imageBytes('a')];
    await cubit.pick();

    await expectLater(cubit.uploadAll(), throwsA(isA<NetworkException>()));
    expect(statuses(), [AttachmentStatus.failed]);
    expect(cubit.state.isSendable, isTrue, reason: 'failed photos are retried');

    fail = false;
    final result = await cubit.uploadAll();

    expect(result.mediaIds, ['m1']);
    verify(
      () => repo.createUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        purpose: any(named: 'purpose'),
        images: any(named: 'images'),
      ),
    ).called(1);
  });

  test(
    'a rejected photo throws a media validation error with the reason',
    () async {
      stubHappyUpload(repo, result: (id) => rejectedResult(id, 'Not allowed'));
      picker.next = [imageBytes('a')];
      await cubit.pick();

      await expectLater(
        cubit.uploadAll(),
        throwsA(
          isA<ValidationException>()
              .having((e) => e.field, 'field', 'media')
              .having((e) => e.message, 'message', 'Not allowed'),
        ),
      );

      expect(statuses(), [AttachmentStatus.rejected]);
      expect(cubit.state.items.single.rejectionReason, 'Not allowed');
      expect(cubit.state.isSendable, isFalse);
    },
  );

  test('a whole-call failure (quota) puts the photos back to ready', () async {
    when(
      () => repo.createUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        purpose: any(named: 'purpose'),
        images: any(named: 'images'),
      ),
    ).thenThrow(const QuotaExceededException('limit'));
    picker.next = [imageBytes('a')];
    await cubit.pick();

    await expectLater(
      cubit.uploadAll(),
      throwsA(isA<QuotaExceededException>()),
    );

    expect(statuses(), [AttachmentStatus.ready]);
    verifyNever(() => repo.putObject(any(), any()));
  });

  test('overlapping pick() calls open the picker once', () async {
    final gate = Completer<void>();
    final slow = _GatedPicker(gate.future)..next = [imageBytes('a')];
    final c = AttachmentsCubit(
      picker: slow,
      processor: processor,
      uploader: MediaUploader(repository: repo),
    );
    addTearDown(c.close);

    final first = c.pick();
    await c.pick();
    expect(slow.calls, 1, reason: 'second tap while the picker is open');
    gate.complete();
    await first;
    expect(c.state.count, 1);

    slow.next = [imageBytes('b')];
    await c.pick();
    expect(c.state.count, 2, reason: 'the flag is released afterwards');
  });
}

class _GatedPicker extends FakeImagePicker {
  _GatedPicker(this.gate);
  final Future<void> gate;

  @override
  Future<List<Uint8List>> pickImages({required int limit}) async {
    final out = await super.pickImages(limit: limit);
    if (calls == 1) await gate;
    return out;
  }
}
