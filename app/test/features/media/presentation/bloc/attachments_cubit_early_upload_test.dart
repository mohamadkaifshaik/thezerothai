import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/media/data/upload/media_uploader.dart';
import 'package:dzeroth/features/media/data/video/video_source.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart';
import 'package:dzeroth/features/media/presentation/bloc/attachments_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/media_fixtures.dart';
import 'attachments_cubit_video_test.dart' show FakeVideoPipeline;

/// A video starts uploading as soon as its editor closes (as on X), so Post
/// has little left to wait for. Photos still wait for Post, so a photo the
/// user discards spends no upload quota.
void main() {
  setUpAll(registerMediaFallbacks);

  late FakeVideoPipeline videos;
  late MockMediaRepository media;
  late FakeImagePicker picker;
  late AttachmentsCubit cubit;

  setUp(() {
    videos = FakeVideoPipeline();
    media = MockMediaRepository();
    picker = FakeImagePicker();
    cubit = AttachmentsCubit(
      picker: picker,
      processor: FakeImageProcessor(),
      uploader: MediaUploader(repository: media),
      videos: videos,
    );
  });

  tearDown(() => cubit.close());

  Future<void> pickVideo() async {
    videos.next = XFile.fromData(Uint8List(64), path: 'picked.mp4');
    await cubit.pickVideo(chooseProject: (_) async => uneditedVideo);
  }

  void verifyReservations(int times) => verify(
    () => media.createUpload(
      idempotencyKey: any(named: 'idempotencyKey'),
      purpose: any(named: 'purpose'),
      images: any(named: 'images'),
    ),
  ).called(times);

  test('a video uploads once its editor closes; Post reuses it', () async {
    stubHappyUpload(media);
    await pickVideo();
    await pumpEventQueue();
    final video = cubit.state.items.single;
    expect(video.status, AttachmentStatus.uploaded);
    expect(video.mediaId, 'm1');

    final sent = await cubit.uploadAll();
    expect(sent.mediaIds, ['m1']);
    verifyReservations(1);
  });

  test('Post during the upload waits for it; nothing is sent twice', () async {
    final gate = Completer<void>();
    stubHappyUpload(media, onPut: (_) => gate.future);
    await pickVideo();
    await pumpEventQueue();
    // Still uploading in the background: the tile stays ready, Post allowed.
    expect(cubit.state.items.single.status, AttachmentStatus.ready);
    expect(cubit.state.isSendable, isTrue);

    final post = cubit.uploadAll();
    await pumpEventQueue();
    gate.complete();
    final sent = await post;
    expect(sent.mediaIds, ['m1']);
    verifyReservations(1);
    verify(() => media.putObject(any(), any())).called(2);
  });

  test('a refused video shows before Post', () async {
    stubHappyUpload(
      media,
      result: (id) => rejectedResult(id, 'Not allowed here.'),
    );
    await pickVideo();
    await pumpEventQueue();
    final video = cubit.state.items.single;
    expect(video.status, AttachmentStatus.rejected);
    expect(video.rejectionReason, 'Not allowed here.');
    expect(cubit.state.hasUnusable, isTrue);
  });

  test('a failed upload leaves the video ready; Post finishes it', () async {
    var offline = true;
    stubHappyUpload(
      media,
      onPut: (_) async {
        if (offline) throw const NetworkException('offline');
      },
    );
    await pickVideo();
    await pumpEventQueue();
    expect(cubit.state.items.single.status, AttachmentStatus.ready);

    offline = false;
    final sent = await cubit.uploadAll();
    expect(sent.mediaIds, ['m1']);
    verifyReservations(1); // the reservation is kept
  });

  test('a re-edit uploads the new clip, never the old one', () async {
    stubHappyUpload(media);
    await pickVideo();
    await pumpEventQueue();
    final id = cubit.state.items.single.id;
    expect(cubit.state.items.single.mediaId, 'm1');

    await cubit.applyVideoEdit(
      id,
      const VideoProject(
        range: (start: Duration.zero, end: Duration(seconds: 3), muted: true),
      ),
    );
    await pumpEventQueue();
    final video = cubit.state.items.single;
    expect(video.status, AttachmentStatus.uploaded);
    expect(video.mediaId, 'm2');
    final sent = await cubit.uploadAll();
    expect(sent.mediaIds, ['m2']);
  });

  test('discarding the composer stops the upload', () async {
    final gate = Completer<void>();
    stubHappyUpload(media, onPut: (_) => gate.future);
    await pickVideo();
    await pumpEventQueue();
    await cubit.close();
    gate.complete();
    await pumpEventQueue();
    // The full file was on the wire; nothing after it is sent.
    verify(() => media.putObject(any(), any())).called(1);
    verifyNever(
      () => media.finalizeUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        items: any(named: 'items'),
      ),
    );
  });

  test('photos wait for Post', () async {
    stubHappyUpload(media);
    picker.next = [imageBytes('p')];
    await cubit.pick();
    await pumpEventQueue();
    expect(cubit.state.items.single.status, AttachmentStatus.ready);
    verifyNever(
      () => media.createUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        purpose: any(named: 'purpose'),
        images: any(named: 'images'),
      ),
    );
  });
}
