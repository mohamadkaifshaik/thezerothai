import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/media/data/upload/media_uploader.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/media/presentation/bloc/attachments_cubit.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/data/unsent_posts_store.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/features/posts/presentation/composer/post_sender.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pbenum.dart'
    show ReplyPolicy;
import 'package:dzeroth/shared/widgets/post/pending/pending_post_status_row.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/fake_network_type_service.dart';
import '../../../../support/fixtures/media_fixtures.dart';
import '../../../../support/fixtures/posts_fixtures.dart';

class _MockPosts extends Mock implements PostsRepository {}

ProcessedImage _video() => ProcessedImage(
  fullBytes: Uint8List.fromList(List.filled(40, 7)),
  thumbBytes: Uint8List.fromList([1, 2, 3]),
  width: 1080,
  height: 1920,
  fullMd5: 'full-v',
  thumbMd5: 'thumb-v',
  blurhash: 'LEHV6nWB2yk8pyo0adR*.7kCMdnj',
  contentType: kVideoContentType,
  thumbContentType: 'image/jpeg',
);

PostSendJob _job(String text, AttachmentsCubit attachments) => PostSendJob(
  text: text,
  author: common.AuthorSnapshot(userId: 'u1', handle: 'me'),
  policy: ReplyPolicy.REPLY_POLICY_UNSPECIFIED,
  attachments: attachments,
  uid: 'u1',
);

/// A post with a video names the video in every message about its
/// attachment: the upload, CreatePost, and a "Not sent" row after a restart.
void main() {
  setUpAll(() {
    registerMediaFallbacks();
    registerFallbackValue(ReplyPolicy.REPLY_POLICY_UNSPECIFIED);
  });

  late _MockPosts posts;
  late MockMediaRepository media;
  late PendingPostsCubit pending;
  late FakeNetworkTypeService net;
  late AppDatabase db;
  Object? createError;

  AttachmentsCubit cubit() => AttachmentsCubit(
    picker: FakeImagePicker(),
    processor: FakeImageProcessor(),
    uploader: MediaUploader(repository: media),
  );

  AttachmentsCubit videoPost() =>
      cubit()..restore([(image: _video(), altText: '', mediaId: '')]);

  Future<AttachmentsCubit> photoPost() async {
    final picker = FakeImagePicker();
    final c = AttachmentsCubit(
      picker: picker,
      processor: FakeImageProcessor(),
      uploader: MediaUploader(repository: media),
    );
    picker.next = [imageBytes('p0')];
    await c.pick();
    await Future<void>.delayed(Duration.zero);
    return c;
  }

  PostSender make(UnsentPostsStore? store, {PendingPostsCubit? into}) =>
      PostSender(
        pending: into ?? pending,
        repository: posts,
        sessionEpoch: db.sessionEpoch,
        network: net,
        unsent: store,
        newAttachments: cubit,
      );

  PendingPost row(String text, [PendingPostsCubit? from]) =>
      (from ?? pending).state.firstWhere((p) => p.text == text);

  setUp(() {
    posts = _MockPosts();
    media = MockMediaRepository();
    pending = PendingPostsCubit();
    net = FakeNetworkTypeService();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    createError = null;
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    when(
      () => posts.createPost(
        idempotencyKey: any(named: 'idempotencyKey'),
        text: any(named: 'text'),
        mediaIds: any(named: 'mediaIds'),
        mediaAltTexts: any(named: 'mediaAltTexts'),
        replyPolicy: any(named: 'replyPolicy'),
        poll: any(named: 'poll'),
        communityId: any(named: 'communityId'),
        beaconId: any(named: 'beaconId'),
      ),
    ).thenAnswer((_) async {
      if (createError case final error?) throw error;
      return postView(1);
    });
    stubHappyUpload(media);
  });

  tearDown(() async {
    await pending.close();
    net.dispose();
    await db.close();
  });

  test('a refused video upload names the video', () async {
    when(
      () => media.createUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        purpose: any(named: 'purpose'),
        images: any(named: 'images'),
      ),
    ).thenThrow(const ValidationException('x'));
    final sender = make(null);
    addTearDown(sender.dispose);
    await sender.start(_job('clip', videoPost()));
    await sender.idle;
    final failed = row('clip');
    expect(failed.video, isTrue);
    expect(
      failed.error,
      "This video can't be uploaded. Remove it and try again.",
    );
  });

  test('CreatePost without the uploaded video names the video', () async {
    createError = const MediaNotReadyException('x', mediaId: 'm1');
    final sender = make(null);
    addTearDown(sender.dispose);
    await sender.start(_job('clip', videoPost()));
    await sender.idle;
    expect(
      row('clip').error,
      'Your video is no longer available. Remove it and try again.',
    );
  });

  test('after a restart, a video that could not be kept is named as the '
      'video', () async {
    final tiny = UnsentPostsStore(
      db,
      keepsPhotoBytes: true,
      maxPostsWithPhotos: 1,
    );
    final sender = make(tiny);
    addTearDown(sender.dispose);
    net.setOnline(false);
    await sender.start(_job('photo', await photoPost()));
    await sender.start(_job('clip', videoPost()));
    await sender.idle;
    expect(row('clip').photosNotSaved, isTrue);
    expect(
      PendingPostStatusRow.statusText(row('clip')),
      'Waiting for connection. The video is lost if you close the app.',
    );
    // The shed post keeps no attachment rows: only the post says "video".
    final stored = await tiny.load('u1');
    final clip = stored.firstWhere((r) => r.text == 'clip');
    expect(clip.photos, isEmpty);
    expect(clip.video, isTrue);

    final pending2 = PendingPostsCubit();
    addTearDown(pending2.close);
    final sender2 = make(tiny, into: pending2);
    addTearDown(sender2.dispose);
    await sender2.restore('u1');
    final back = row('clip', pending2);
    expect(back.video, isTrue);
    expect(back.error, 'Not sent. Its video could not be kept.');
    expect(row('photo', pending2).video, isFalse);
  });
}
