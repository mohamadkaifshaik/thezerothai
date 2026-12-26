import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/features/media/data/upload/media_uploader.dart';
import 'package:dzeroth/features/media/presentation/bloc/attachments_cubit.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/composer/composer_cubit.dart';
import 'package:dzeroth/features/posts/presentation/composer/reply_sender.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/media_fixtures.dart';
import '../../../../support/fixtures/posts_fixtures.dart';

class _Posts extends Mock implements PostsRepository {}

/// A reply with media is handed to the session's [ReplySender]: the reply
/// page closes at once, the photos upload and CreatePost runs in the
/// background, a failure keeps the key and the uploads for Retry, and a
/// sign-out sends nothing.
void main() {
  setUpAll(registerMediaFallbacks);

  late _Posts posts;
  late MockMediaRepository media;
  late FakeImagePicker picker;
  late AttachmentsCubit attachments;
  late SessionEpoch session;
  late ReplySender sender;
  late ComposerCubit cubit;
  late List<Map<Symbol, Object?>> sent;
  late List<PendingReply> changes;
  late StreamSubscription<PendingReply> sub;

  setUp(() {
    posts = _Posts();
    media = MockMediaRepository();
    picker = FakeImagePicker();
    session = SessionEpoch();
    sent = [];
    changes = [];
    attachments = AttachmentsCubit(
      picker: picker,
      processor: FakeImageProcessor(),
      uploader: MediaUploader(repository: media),
    );
    sender = ReplySender(repository: posts, sessionEpoch: session);
    sub = sender.changes.listen(changes.add);
    cubit = ComposerCubit.reply(
      postsRepository: posts,
      replyToPostId: postId(7),
      attachments: attachments,
      mediaOn: true,
      sessionEpoch: session,
      replySender: sender,
    );
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    stubHappyUpload(media);
  });

  tearDown(() async {
    await cubit.close();
    await attachments.close();
    await sub.cancel();
    await sender.dispose();
  });

  void stubCreate({bool failFirst = false, Completer<void>? gate}) {
    var fail = failFirst;
    when(
      () => posts.createPost(
        idempotencyKey: any(named: 'idempotencyKey'),
        text: any(named: 'text'),
        replyToPostId: any(named: 'replyToPostId'),
        mediaIds: any(named: 'mediaIds'),
        mediaAltTexts: any(named: 'mediaAltTexts'),
      ),
    ).thenAnswer((invocation) async {
      sent.add(invocation.namedArguments);
      await gate?.future;
      if (fail) {
        fail = false;
        throw const NetworkException('offline');
      }
      return postView(1);
    });
  }

  Future<void> attach(List<String> tags) async {
    picker.next = [for (final t in tags) imageBytes(t)];
    await attachments.pick();
    await Future<void>.delayed(Duration.zero);
  }

  test('a reply with photos is handed off: the composer is done at once and '
      'the reply is sent in the background', () async {
    final gate = Completer<void>();
    stubCreate(gate: gate);
    await attach(['a', 'b']);
    cubit.textChanged('nice shots');

    await cubit.submit();

    // The page closes without waiting for the upload or CreatePost.
    expect(cubit.state.status, ComposerStatus.handedOff);
    expect(sender.replies.value, hasLength(1));
    expect(sender.replies.value.single.replyToPostId, postId(7));
    expect(sender.replies.value.single.status, PendingReplyStatus.sending);

    // The composer route goes away meanwhile: the retained photos still send.
    await cubit.close();
    await attachments.close();
    gate.complete();
    await sender.idle;
    await Future<void>.delayed(Duration.zero);

    final call = sent.single;
    expect(call[#replyToPostId], postId(7));
    expect(call[#text], 'nice shots');
    expect(call[#mediaIds], ['m1', 'm2']);
    expect(sender.replies.value, isEmpty);
    expect(changes.map((c) => c.status), [
      PendingReplyStatus.sending,
      PendingReplyStatus.sent,
    ]);
    expect(changes.last.created?.post.postId, postView(1).post.postId);
  });

  test('a failed reply keeps its key and uploads for Retry', () async {
    stubCreate(failFirst: true);
    await attach(['a']);
    cubit.textChanged('look');

    await cubit.submit();
    await sender.idle;

    final failed = sender.replies.value.single;
    expect(failed.status, PendingReplyStatus.failed);
    expect(failed.error, isNotEmpty);

    sender.retry(failed.localId);
    await sender.idle;
    await Future<void>.delayed(Duration.zero);

    expect(sent, hasLength(2));
    expect(sent[0][#idempotencyKey], sent[1][#idempotencyKey]);
    expect(sent[1][#mediaIds], ['m1']);
    verify(
      () => media.createUpload(
        idempotencyKey: any(named: 'idempotencyKey'),
        purpose: any(named: 'purpose'),
        images: any(named: 'images'),
      ),
    ).called(1);
    expect(sender.replies.value, isEmpty);
    expect(changes.last.status, PendingReplyStatus.sent);
  });

  test('a dismissed failure is forgotten', () async {
    stubCreate(failFirst: true);
    await attach(['a']);

    await cubit.submit();
    await sender.idle;
    sender.dismiss(sender.replies.value.single.localId);

    expect(sender.replies.value, isEmpty);
  });

  test(
    'sign-out before CreatePost sends nothing and forgets the reply',
    () async {
      stubCreate();
      await attach(['a']);

      await cubit.submit();
      session.end();
      await sender.idle;

      expect(sent, isEmpty);
      expect(sender.replies.value, isEmpty);
    },
  );

  test('a text-only reply is still sent by the composer itself', () async {
    stubCreate();
    final plain = ComposerCubit.reply(
      postsRepository: posts,
      replyToPostId: postId(7),
      replySender: sender,
    );
    addTearDown(plain.close);
    plain.textChanged('just words');

    await plain.submit();

    expect(plain.state.status, ComposerStatus.posted);
    expect(sent.single[#mediaIds], isEmpty);
    expect(sender.replies.value, isEmpty);
  });

  test('a reply whose photos the server no longer has uploads them again on '
      'Retry', () async {
    var gone = true;
    when(
      () => posts.createPost(
        idempotencyKey: any(named: 'idempotencyKey'),
        text: any(named: 'text'),
        replyToPostId: any(named: 'replyToPostId'),
        mediaIds: any(named: 'mediaIds'),
        mediaAltTexts: any(named: 'mediaAltTexts'),
      ),
    ).thenAnswer((invocation) async {
      sent.add(invocation.namedArguments);
      if (gone) throw const MediaNotReadyException('expired');
      return postView(1);
    });
    await attach(['a']);
    cubit.textChanged('late');
    await cubit.submit();
    await sender.idle;
    expect(sender.replies.value.single.status, PendingReplyStatus.failed);

    gone = false;
    sender.retry(sender.replies.value.single.localId);
    await sender.idle;
    expect(sent.map((c) => (c[#mediaIds]! as List).single), ['m1', 'm2']);
  });
}
