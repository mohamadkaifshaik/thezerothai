import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/translation/translation_service.dart';
import 'package:dzeroth/core/translation/translation_settings.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_media_sends.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/domain/voice_messages.dart';
import 'package:dzeroth/features/messages/domain/chat_transcripts.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/presentation/bloc/message_composer_cubit.dart';
import 'package:dzeroth/features/messages/presentation/thread/media_send_rows.dart';
import 'package:dzeroth/features/messages/presentation/thread/voice_composer.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_input_bar.dart';
import 'package:dzeroth/features/messages/presentation/widgets/voice_message.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:dzeroth/core/speech/speech_service.dart';
import 'package:dzeroth/shared/widgets/speech/dictation_button.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_chat_media.dart';
import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/fakes/fake_speech.dart';
import '../../../../support/fakes/fake_transcripts.dart';
import '../../../../support/fakes/fake_translation.dart';
import '../../../../support/fakes/fake_voice.dart';
import '../../../../support/fakes/scheduled_flags.dart';
import '../../../../support/fixtures/thread_test_support.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';
import '../../groups/fake_group_chats.dart';

/// Voice messages in both kinds of chat (messages plan P2.2).
void main() {
  late FakeChatMedia media;
  late FakeVoiceRecorder mic;
  late FakeVoicePlayer player;
  late FakeSpeech speech;
  late ChatTranscripts transcripts;
  late FakeTranslation translation;
  setUp(() {
    translation = FakeTranslation(here: ['hi', 'en']);
    translation.dictation.value = translation.dictation.value.copyWith(
      mode: SpeechMode.dual,
      noticeAccepted: true,
    );
    media = FakeChatMedia();
    mic = FakeVoiceRecorder();
    player = FakeVoicePlayer();
    speech = FakeSpeech(here: packsFor(['hi']), spoken: const [Locale('hi')]);
    transcripts = ChatTranscripts(
      speech: speech.service,
      images: media.images,
      store: FakeTranscriptStore(),
    );
  });
  tearDown(() {
    media.sends.clearSession();
    transcripts.clearSession();
  });

  const flags = {
    'messaging',
    'graph',
    kFeatureE2eeDm,
    kFeatureChatMedia,
    kFeatureChatVoice,
  };

  List<RepositoryProvider<dynamic>> providers() => [
    RepositoryProvider<ChatImages>.value(value: media.images),
    RepositoryProvider<ChatMediaSends>.value(value: media.sends),
    RepositoryProvider<VoiceRecorder>.value(value: mic),
    RepositoryProvider<VoicePlayer>.value(value: player),
    RepositoryProvider<ChatTranscripts>.value(value: transcripts),
    RepositoryProvider<SpeechService>.value(value: speech.service),
    RepositoryProvider<TranslationService>.value(value: translation.service),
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

  Future<void> group(
    WidgetTester tester, {
    Set<String> on = flags,
    pb.MessageAttachment? theirs,
  }) async {
    final chats = FakeGroupChats()
      ..thread = GroupThread(
        group: aGroup(encrypted: true),
        items: [
          textItem('m1', 'hi'),
          textItem('m3', 'typo', from: kOwnId),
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

  final record = find.byKey(MessageInputBar.recordKey);
  final send = find.byKey(MessageInputBar.sendKey);
  final discard = find.byKey(VoiceRecordingBar.discardKey);
  final field = find.byKey(MessageInputBar.fieldKey);
  final toText = find.byKey(VoiceRecordingBar.toTextKey);
  const withText = {...flags, kFeatureLocalVoiceTranscribe};

  testWidgets('without the flag a recording has no way to text', (
    tester,
  ) async {
    await oneToOne(tester);
    await tester.tap(record);
    await beat(tester);
    expect(discard, findsOneWidget);
    expect(toText, findsNothing);
  });

  testWidgets('the first time, a sheet asks before anything is downloaded; '
      'closed, the recording is kept', (tester) async {
    speech.packs.kept.clear();
    await oneToOne(tester, on: withText);
    await tester.tap(record);
    await tester.pump();
    mic.tick(const Duration(seconds: 3));
    await beat(tester);
    await tester.tap(toText);
    await tester.pumpAndSettle();
    expect(find.text('Turn speech into text'), findsOneWidget);
    await tester.tapAt(const Offset(200, 10));
    await tester.pumpAndSettle();
    expect(speech.packs.asked, isEmpty);
    expect(find.byKey(VoiceRecordingBar.listenKey), findsOneWidget);
    expect(toText, findsOneWidget);
  });

  Future<pb.MessageAttachment> received() async {
    final sealed = await media.images.sealFile(
      Uint8List.fromList(List.filled(50, 3)),
      'audio/aac',
    );
    media.api.objects['c/x/voice'] = sealed.pieces.single;
    return pb.MessageAttachment(
      kind: kVoiceAttachment,
      media: sealed.media..objectId = 'c/x/voice',
      durationMs: 10000,
      waveform: [10, 200, 90],
    );
  }

  // The older message takes the field: what was dictated was not for it.
  for (final (name, open, edit) in [
    (
      'one-to-one',
      oneToOne,
      (WidgetTester tester) async => tester
          .element(find.byKey(MessageInputBar.fieldKey))
          .read<MessageComposerCubit>()
          .startEdit(
            'b' * 32,
            'typo',
            encrypted: true,
            save: (_) async => null,
          ),
    ),
    (
      'group',
      group,
      (WidgetTester tester) async {
        await tester.longPress(find.text('typo'));
        await beat(tester);
        await tester.tap(find.text('Edit'));
      },
    ),
  ]) {
    testWidgets('$name: editing another message ends what is dictated in '
        'another language', (tester) async {
      await open(
        tester,
        on: {...flags, kFeatureLocalDictation, kFeatureLocalTranslation},
      );
      await tester.tap(find.byKey(DictationButton.buttonKey));
      await beat(tester);
      translation.engine.hold = Completer();
      speech.engine.live!.add((finished: wordsOf('आओ।'), open: ''));
      await beat(tester);
      await edit(tester);
      await beat(tester);
      translation.engine.hold!.complete();
      await beat(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.widget<TextField>(field).controller!.text, 'typo');
      expect(speech.mic.on, isFalse);
    });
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
    testWidgets('$name: the microphone is there while the field is empty; '
        'recorded, it is sent as one message', (tester) async {
      await open(tester);
      expect(send, findsNothing);
      await tester.enterText(field, 'x');
      await tester.pump();
      expect(record, findsNothing);
      expect(send, findsOneWidget);
      await tester.enterText(field, '');
      await tester.pump();

      await tester.tap(record);
      await tester.pump();
      expect(field, findsNothing);
      mic
        ..tick(const Duration(seconds: 1))
        ..tick(const Duration(seconds: 4), 1);
      await tester.pump();
      expect(find.text('0:04'), findsOneWidget);
      final upload = Completer<void>();
      media.api.uploads.add((_) => upload.future);
      await tester.tap(send);
      await beat(tester);
      expect(field, findsOneWidget);
      expect(find.byType(MediaSendBubble), findsOneWidget);
      expect(find.byType(VoiceMessageView), findsOneWidget);
      upload.complete();
      await beat(tester);
      final (to, content) = media.delivered.single;
      expect(to, scope);
      final voice = content.attachments.single;
      expect(voice.kind, kVoiceAttachment);
      expect(voice.durationMs, 4000);
      expect(voice.waveform, [128, 255]);
    });

    testWidgets('$name: discarded, nothing is sent; the limit and the '
        'background hold it to listen to first', (tester) async {
      await open(tester);
      await tester.tap(record);
      await tester.pump();
      mic.tick(const Duration(seconds: 3));
      await tester.tap(discard);
      await beat(tester);
      expect(mic.calls.last, 'cancel');
      expect(field, findsOneWidget);

      await tester.tap(record);
      await tester.pump();
      mic.tick(kMaxVoiceDuration);
      await beat(tester);
      expect(find.text(VoiceRecordCopy.limit), findsOneWidget);
      await tester.tap(find.byKey(VoiceRecordingBar.listenKey));
      await tester.pump();
      expect(player.calls.last, startsWith('play recording'));
      await tester.tap(discard);
      await beat(tester);
      expect(player.state.value.id, '');

      await tester.tap(record);
      await tester.pump();
      mic.tick(const Duration(seconds: 3));
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await beat(tester);
      for (final s in [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await beat(tester);
      expect(find.byKey(VoiceRecordingBar.listenKey), findsOneWidget);
      expect(media.delivered, isEmpty);
      await tester.tap(send);
      await beat(tester);
      expect(media.delivered, hasLength(1));
    });

    testWidgets('$name: a recording becomes text in the field, and nothing is '
        'sent', (tester) async {
      await open(tester, on: withText);
      await tester.tap(record);
      await tester.pump();
      mic.tick(const Duration(seconds: 3));
      await beat(tester);
      await tester.tap(toText);
      await beat(tester);
      expect(mic.calls.last, 'stop');
      expect(tester.widget<TextField>(field).controller!.text, 'नमस्ते आशा');
      expect(find.byKey(VoiceRecordingBar.discardKey), findsNothing);
      expect(send, findsOneWidget);
      expect(media.delivered, isEmpty);
    });

    testWidgets('$name: a message is spoken instead of typed, and sending it '
        'switches the microphone off', (tester) async {
      await open(tester, on: {...flags, kFeatureLocalDictation});
      player.state.value = const VoicePlayback(id: 'x', playing: true);
      await tester.tap(find.byKey(DictationButton.buttonKey));
      await beat(tester);
      expect(player.calls, contains('stop'));
      speech.engine.live!.add((finished: wordsOf('नमस्ते'), open: ''));
      await beat(tester);
      expect(tester.widget<TextField>(field).controller!.text, 'नमस्ते');
      expect(speech.mic.on, isTrue);
      await tester.tap(send);
      await beat(tester);
      expect(speech.mic.on, isFalse);
      expect(tester.widget<TextField>(field).controller!.text, '');
    });

    testWidgets('$name: spoken in one language it is written in another, and '
        'nothing late comes into a field that was sent', (tester) async {
      await open(
        tester,
        on: {...flags, kFeatureLocalDictation, kFeatureLocalTranslation},
      );
      await tester.tap(find.byKey(DictationButton.buttonKey));
      await beat(tester);
      speech.engine.live!.add((finished: wordsOf('आओ।'), open: 'मैं'));
      await beat(tester);
      String text() => tester.widget<TextField>(field).controller!.text;
      expect(text(), 'en:आओ।');
      translation.engine.hold = Completer();
      speech.engine.live!.add((finished: wordsOf('मैं।'), open: ''));
      await beat(tester);
      await tester.tap(send);
      await beat(tester);
      expect(speech.mic.on, isFalse);
      translation.engine.hold!.complete();
      await beat(tester);
      expect(text(), '');
    });

    testWidgets('$name: a recording that cannot be written down is still '
        'there, to send as it is', (tester) async {
      speech.engine.fails = true;
      await open(tester, on: withText);
      await tester.tap(record);
      await tester.pump();
      mic.tick(const Duration(seconds: 3));
      await tester.pump();
      await tester.tap(toText);
      await beat(tester);
      expect(find.text("Couldn't transcribe it. Try again."), findsOneWidget);
      expect(find.byKey(VoiceRecordingBar.listenKey), findsOneWidget);
      speech.engine
        ..fails = false
        ..hold = Completer();
      await tester.tap(find.text('Try again'));
      await beat(tester);
      await tester.tap(find.text('Cancel'));
      await beat(tester);
      expect(toText, findsOneWidget);
      await tester.tap(send);
      await beat(tester);
      expect(media.delivered, hasLength(1));
      expect(field, findsOneWidget);
    });

    testWidgets('$name: no microphone says why, and it can be tried again', (
      tester,
    ) async {
      await open(tester);
      mic.answer = VoiceStart.denied;
      await tester.tap(record);
      await beat(tester);
      expect(find.text(VoiceRecordCopy.denied), findsOneWidget);
      mic.answer = VoiceStart.recording;
      await tester.tap(record);
      await tester.pump();
      expect(find.text(VoiceRecordCopy.denied), findsNothing);
      expect(discard, findsOneWidget);
    });

    testWidgets('$name: with the flag off there is no microphone, and a '
        'received one still plays', (tester) async {
      await open(
        tester,
        on: {...flags}..remove(kFeatureChatVoice),
        theirs: await received(),
      );
      expect(record, findsNothing);
      expect(send, findsOneWidget);
      expect(find.text('0:10'), findsOneWidget);
      await tester.tap(find.byKey(VoiceMessageView.playKey));
      await beat(tester);
      expect(player.calls, ['play c/x/voice 50 audio/aac null']);
      player.at(const Duration(seconds: 4));
      await tester.pump();
      expect(find.text('0:04'), findsOneWidget);
      // A tap in the middle of the bars goes there.
      await tester.tap(find.byKey(VoiceMessageView.waveKey));
      await beat(tester);
      expect(player.calls.last, 'play c/x/voice 50 audio/aac 5000');
      await tester.tap(find.byKey(VoiceMessageView.playKey));
      await beat(tester);
      expect(player.calls.last, 'pause');
    });

    testWidgets('$name: one that is gone or does not play says so', (
      tester,
    ) async {
      final theirs = await received();
      media.api.objects.clear();
      await open(tester, theirs: theirs);
      await tester.tap(find.byKey(VoiceMessageView.playKey));
      await beat(tester);
      expect(find.text(VoiceCopy.expired), findsOneWidget);

      media.images.remember('c/x/voice', Uint8List(5));
      player.fails = Exception('format');
      await tester.tap(find.byKey(VoiceMessageView.playKey));
      await beat(tester);
      expect(find.text(VoiceCopy.failed), findsOneWidget);
      await tester.tap(find.byKey(VoiceMessageView.playKey));
      await beat(tester);
      expect(find.text(VoiceCopy.failed), findsNothing);
      expect(player.state.value.playing, isTrue);
    });
  }

  both('a chat', ChatScope.conversation(kThreadId), oneToOne);
  both('a group', ChatScope.group(kGroupId), group);

  testWidgets('a screen reader hears what it is and can play it', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await group(tester, theirs: await received());
    final node = tester.getSemantics(
      find.bySemanticsLabel(RegExp('sent a voice message, 10 seconds')),
    );
    final play = node.getSemanticsData().customSemanticsActionIds!.firstWhere(
      (id) =>
          CustomSemanticsAction.getAction(id)?.label == VoiceCopy.playOrPause,
    );
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.customAction,
        nodeId: node.id,
        viewId: tester.view.viewId,
        arguments: play,
      ),
    );
    await beat(tester);
    expect(player.state.value.playing, isTrue);
    handle.dispose();
  });

  testWidgets('the screen closes while the phone asks for the microphone: '
      'nothing records', (tester) async {
    await group(tester);
    mic.asking = Completer();
    await tester.tap(record);
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    mic.asking!.complete();
    await beat(tester);
    expect(mic.calls, ['start', 'cancel']);
  });
}
