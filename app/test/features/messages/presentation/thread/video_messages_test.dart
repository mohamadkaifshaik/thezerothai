import 'dart:async';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/domain/chat_file_format.dart';
import 'package:dzeroth/features/messages/domain/chat_files.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_media_sends.dart';
import 'package:dzeroth/features/messages/domain/chat_videos.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/presentation/thread/attach_menu.dart';
import 'package:dzeroth/features/messages/presentation/thread/chat_photo_sender.dart';
import 'package:dzeroth/features/messages/presentation/widgets/chat_video.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_input_bar.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:dzeroth/features/media/domain/processing_cancellation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../support/fakes/fake_chat_files.dart';
import '../../../../support/fakes/fake_chat_media.dart';
import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/fakes/scheduled_flags.dart';
import '../../../../support/fixtures/thread_test_support.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';
import '../../groups/fake_group_chats.dart';

class _Picker implements ChatVideoPicker {
  /// What the next pick gives, once it is done preparing.
  Future<PreparedChatVideo?> Function(ProcessingCancellation c)? next;

  @override
  Future<PreparedChatVideo?> pick(
    ProcessingCancellation cancellation, {
    void Function()? onPreparing,
  }) async {
    onPreparing?.call();
    return next?.call(cancellation);
  }
}

class _Stage implements ChatVideoStage {
  final opened = <Uri>[];
  int closed = 0;

  @override
  Future<StagedChatVideo> open(
    ChatVideoReader video, {
    void Function(double done)? onProgress,
  }) async {
    final address = Uri.parse('http://127.0.0.1:1/${opened.length}.mp4');
    opened.add(address);
    return StagedChatVideo(address, () async => closed++);
  }
}

/// A player that is always ready.
class _Player extends VideoPlayerController {
  _Player(super.address, this.log) : super.networkUrl();

  final List<String> log;

  @override
  Future<void> initialize() async => value = const VideoPlayerValue(
    duration: Duration(seconds: 72),
    size: Size(1280, 720),
    isInitialized: true,
  );

  @override
  Future<void> play() async {
    log.add('play');
    value = value.copyWith(isPlaying: true);
  }

  @override
  Future<void> pause() async {
    log.add('pause');
    value = value.copyWith(isPlaying: false);
  }

  @override
  Future<void> seekTo(Duration position) async {
    log.add('seek ${position.inSeconds}');
    value = value.copyWith(position: position);
  }

  @override
  // The platform's own dispose is not there in a test.
  // ignore: must_call_super
  Future<void> dispose() async => log.add('dispose');
}

/// Videos in both kinds of chat (messages plan P2.3).
void main() {
  late FakeChatMedia media;
  late _Picker picker;
  late FakeFileSaver saver;
  setUp(() {
    media = FakeChatMedia();
    picker = _Picker();
    saver = FakeFileSaver();
  });
  tearDown(() => media.sends.clearSession());

  const flags = {
    'messaging',
    'graph',
    kFeatureE2eeDm,
    kFeatureChatMedia,
    kFeatureChatVideo,
  };

  List<RepositoryProvider<dynamic>> providers() => [
    RepositoryProvider<ChatImages>.value(value: media.images),
    RepositoryProvider<ChatMediaSends>.value(value: media.sends),
    RepositoryProvider<ChatVideoPicker>.value(value: picker),
    RepositoryProvider<ChatVideoStage>.value(value: _Stage()),
    RepositoryProvider<ChatFileSaver>.value(value: saver),
  ];

  Future<void> oneToOne(
    WidgetTester tester, {
    Set<String> on = flags,
    pb.MessageAttachment? theirs,
  }) async {
    final port = FakeEncryptedMessaging();
    addTearDown(port.dispose);
    port.setThread(
      ThreadRef.conversation(kThreadId),
      EncryptedThread(
        conversationId: kThreadId,
        security: const ConversationSecurity(
          state: ConversationEncryptionState.ready,
        ),
        entries: [
          if (theirs != null)
            DecryptedMessage(
              id: 'a' * 32,
              at: DateTime.now().subtract(const Duration(minutes: 1)),
              mine: false,
              text: '',
              attachment: theirs,
            ),
        ],
      ),
    );
    final server = MessagingFlowRig.serverWithConversation();
    server.conversations[kThreadId]!.encryption =
        ConversationEncryption.CONVERSATION_ENCRYPTION_MLS;
    server.messages[kThreadId] = [];
    await MessagingFlowRig(server: server, flags: on).pump(
      tester,
      location: AppRouter.messagePath(kThreadId),
      size: const Size(400, 900),
      encrypted: port,
      device: FakeEncryptionDevice(),
      extraProviders: providers(),
    );
  }

  Future<void> groupChat(
    WidgetTester tester, {
    Set<String> on = flags,
    pb.MessageAttachment? theirs,
  }) async {
    final chats = FakeGroupChats()
      ..thread = GroupThread(
        group: aGroup(encrypted: true),
        items: [
          textItem('m1', 'hi'),
          if (theirs != null)
            GroupThreadItem(
              message: textItem('m2', '').message,
              kind: GroupItemKind.text,
              attachment: theirs,
            ),
        ],
      );
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    final onboarding = onboardingWithFlags(on);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: providers(),
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: MaterialApp(
            theme: buildAppTheme(brightness: Brightness.light),
            home: BlocProvider.value(
              value: cubit..load(),
              child: GroupThreadScreen(
                ownUserId: kOwnId,
                onOpenInfo: () {},
                onBack: () {},
                now: DateTime.now,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> beat(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  final attach = find.byKey(MessageInputBar.attachKey);
  final field = find.byKey(MessageInputBar.fieldKey);
  final still = testPhoto(200, width: 64, height: 36).fullBytes;
  final film = Uint8List.fromList(
    List.generate(kChatFilePart + 5000, (i) => i % 247),
  );
  final prepared = PreparedChatVideo(
    video: film,
    poster: still,
    width: 1280,
    height: 720,
    duration: const Duration(seconds: 72),
    blurhash: '',
  );

  Future<void> pickVideo(WidgetTester tester) async {
    await tester.tap(attach);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ChatAttachChoice.video.key));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  Future<pb.MessageAttachment> received() async {
    final sealed = await media.images.sealParts(
      'video/mp4',
      prepared.length,
      prepared.read,
    );
    media.api.objects['c/x/video'] = Uint8List.fromList([
      for (final p in sealed.pieces) ...p,
    ]);
    return pb.MessageAttachment(
      kind: kVideoAttachment,
      media: sealed.media
        ..objectId = 'c/x/video'
        ..width = 1280
        ..height = 720,
      durationMs: 72000,
      posterBytes: still.length,
    );
  }

  void both(
    String name,
    ChatScope scope,
    Future<void> Function(
      WidgetTester, {
      Set<String> on,
      pb.MessageAttachment? theirs,
    })
    open,
  ) {
    testWidgets('$name: a video is prepared, then sent with the text as its '
        'caption', (tester) async {
      await open(tester);
      final ready = Completer<PreparedChatVideo?>();
      picker.next = (_) => ready.future;
      await tester.enterText(field, 'look');
      await tester.pump();
      await pickVideo(tester);
      expect(find.text(ChatFileCopy.preparing), findsOneWidget);
      ready.complete(prepared);
      await beat(tester);
      expect(find.text(ChatFileCopy.preparing), findsNothing);
      final (to, content) = media.delivered.single;
      expect(to, scope);
      expect(content.text, 'look');
      final a = content.attachments.single;
      expect(a.kind, kVideoAttachment);
      expect((a.durationMs, a.posterBytes), (72000, still.length));
      expect((a.media.width, a.media.height), (1280, 720));
      expect(validAttachment(a), isTrue);
    });

    testWidgets('$name: cancelled while it is prepared, nothing is sent; what '
        'cannot be used says why', (tester) async {
      await open(tester);
      late ProcessingCancellation job;
      picker.next = (c) async {
        job = c;
        await c.whenCancelled;
        return null;
      };
      await pickVideo(tester);
      await tester.tap(find.text('Cancel'));
      await beat(tester);
      expect(job.isCancelled, isTrue);
      expect(find.text(ChatFileCopy.preparing), findsNothing);
      picker.next = (_) =>
          throw const ChatVideoException('Choose a clip up to 5 minutes.');
      await pickVideo(tester);
      expect(find.text('Choose a clip up to 5 minutes.'), findsOneWidget);
      expect(media.api.asked, 0);
    });

    testWidgets('$name: a received one shows its still from the first part '
        'only, and says when it does not play', (tester) async {
      await open(
        tester,
        on: {...flags}..remove(kFeatureChatVideo),
        theirs: await received(),
      );
      expect(find.byTooltip('Send a photo'), findsOneWidget);
      expect(find.text('1:12'), findsOneWidget);
      expect(media.api.ranges, [(0, kSealedChatFilePart)]);
      expect(
        tester
            .widgetList<Image>(find.byType(Image))
            .any((i) => (i.image as MemoryImage).bytes.length == still.length),
        isTrue,
      );
      // There is no player in a test.
      await tester.tap(find.byKey(ChatVideoView.playKey));
      await beat(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ChatVideoScreen), findsOneWidget);
      expect(find.text(VideoCopy.failed), findsOneWidget);
      expect(find.text(VideoCopy.retry), findsOneWidget);
    });
  }

  testWidgets('Enter on a focused video plays it', (tester) async {
    await oneToOne(
      tester,
      on: {...flags}..remove(kFeatureChatVideo),
      theirs: await received(),
    );
    bool onVideo() {
      final focused = FocusManager.instance.primaryFocus?.context;
      return focused?.findAncestorWidgetOfExactType<ChatVideoView>() != null;
    }

    for (var i = 0; i < 30 && !onVideo(); i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    expect(onVideo(), isTrue, reason: 'Tab reaches the video');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await beat(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ChatVideoScreen), findsOneWidget);
  });

  both('a chat', ChatScope.conversation(kThreadId), oneToOne);
  both('a group', ChatScope.group(kGroupId), groupChat);

  group('the player', () {
    Future<(List<String>, _Stage)> play(
      WidgetTester tester,
      pb.MessageAttachment attachment,
    ) async {
      final log = <String>[];
      final stage = _Stage();
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: providers(),
          child: MaterialApp(
            theme: buildAppTheme(brightness: Brightness.dark),
            home: ChatVideoScreen(
              video: ChatVideoReader(
                media.images,
                const ChatScope.conversation('x'),
                attachment,
              ),
              stage: stage,
              createPlayer: (address) => _Player(address, log),
            ),
          ),
        ),
      );
      await beat(tester);
      return (log, stage);
    }

    testWidgets('plays at once, pauses, moves, and leaves nothing behind', (
      tester,
    ) async {
      final (log, stage) = await play(tester, await received());
      expect(log, ['play']);
      expect(find.text('0:00'), findsOneWidget);
      expect(find.text('1:12'), findsOneWidget);
      await tester.tap(find.byKey(ChatVideoScreen.playKey));
      await tester.pump();
      expect(log.last, 'pause');
      await tester.tap(find.byType(Slider));
      await tester.pump();
      expect(log.last, 'seek 36');
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(log.last, 'dispose');
      expect(stage.closed, 1);
    });

    testWidgets('saves the video without its still', (tester) async {
      await play(tester, await received());
      await tester.tap(find.byKey(ChatVideoScreen.saveKey));
      await beat(tester);
      expect(find.text(VideoCopy.saved), findsOneWidget);
      expect(saver.saved.values.single, film);
    });

    testWidgets('one that is gone says so, and nothing is opened', (
      tester,
    ) async {
      final theirs = await received();
      media.api.objects.clear();
      final (log, stage) = await play(tester, theirs);
      expect(find.text(VideoCopy.expired), findsOneWidget);
      expect(find.text(VideoCopy.retry), findsNothing);
      expect(stage.opened, isEmpty);
      expect(log, isEmpty);
    });
  });
}
