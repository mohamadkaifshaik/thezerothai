import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_media_sends.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/domain/voice_messages.dart';
import 'package:dzeroth/features/messages/domain/voice_transcript.dart';
import 'package:dzeroth/features/messages/domain/chat_transcripts.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/presentation/widgets/voice_message.dart';
import 'package:dzeroth/features/messages/presentation/widgets/voice_transcript_view.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_chat_media.dart';
import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/fakes/fake_speech.dart';
import '../../../../support/fakes/fake_transcripts.dart';
import '../../../../support/fakes/fake_voice.dart';
import '../../../../support/fakes/scheduled_flags.dart';
import '../../../../support/fixtures/thread_test_support.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';
import '../../groups/fake_group_chats.dart';

/// Voice messages as text, in both kinds of chat.
void main() {
  late FakeChatMedia media;
  late FakeVoicePlayer player;
  late FakeSpeech speech;
  late FakeTranscriptStore store;
  late ChatTranscripts transcripts;

  setUp(() {
    media = FakeChatMedia();
    player = FakeVoicePlayer();
    speech = FakeSpeech(here: packsFor(['hi', 'en', 'ur']));
    store = FakeTranscriptStore();
    transcripts = ChatTranscripts(
      speech: speech.service,
      images: media.images,
      store: store,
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
    kFeatureLocalVoiceTranscribe,
  };
  final oneMessage = 'a' * 32;
  final chat = ChatScope.conversation(kThreadId);

  List<RepositoryProvider<dynamic>> providers() => [
    RepositoryProvider<ChatImages>.value(value: media.images),
    RepositoryProvider<ChatMediaSends>.value(value: media.sends),
    RepositoryProvider<VoicePlayer>.value(value: player),
    RepositoryProvider<ChatTranscripts>.value(value: transcripts),
  ];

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

  Future<void> oneToOne(
    WidgetTester tester, {
    Set<String> on = flags,
    bool mine = false,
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
          DecryptedMessage(
            id: oneMessage,
            at: DateTime.now().subtract(const Duration(minutes: 1)),
            mine: mine,
            text: '',
            attachment: await received(),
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
    await tester.pumpAndSettle();
  }

  Future<void> group(WidgetTester tester) async {
    final chats = FakeGroupChats()
      ..thread = GroupThread(
        group: aGroup(encrypted: true),
        items: [
          GroupThreadItem(
            message: textItem('m2', '').message,
            kind: GroupItemKind.text,
            attachment: await received(),
          ),
        ],
      );
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: providers(),
        child: BlocProvider<OnboardingBloc>.value(
          value: onboardingWithFlags(flags),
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

  final transcribe = find.byKey(VoiceTranscribeButton.buttonKey);

  /// The transcript as one text.
  String shown(WidgetTester tester) => tester
      .widget<RichText>(find.byKey(SpokenText.textKey))
      .text
      .toPlainText();

  /// Where on the screen the word at [offset] of the transcript is.
  Offset wordAt(WidgetTester tester, int offset) {
    final text = tester.renderObject<RenderParagraph>(
      find.byKey(SpokenText.textKey),
    );
    final box = text
        .getBoxesForSelection(
          TextSelection(baseOffset: offset, extentOffset: offset + 1),
        )
        .first
        .toRect();
    return text.localToGlobal(box.center);
  }

  testWidgets('one tap writes a voice message down and keeps it', (
    tester,
  ) async {
    await oneToOne(tester);
    expect(find.byType(SpokenText), findsNothing);
    await tester.tap(transcribe);
    await tester.pumpAndSettle();
    expect(shown(tester), 'नमस्ते आशा');
    expect(find.text('Hindi'), findsOneWidget);
    expect(transcribe, findsNothing);
    expect(store.kept[(chat, oneMessage)]!.text, 'नमस्ते आशा');
  });

  testWidgets('in a group as well, each chat with its own language', (
    tester,
  ) async {
    await group(tester);
    await tester.tap(transcribe);
    await tester.pumpAndSettle();
    expect(shown(tester), 'नमस्ते आशा');
    expect(store.kept.keys.single.$1, ChatScope.group(kGroupId));
  });

  testWidgets('what was written down before is there at once', (tester) async {
    store.kept[(chat, oneMessage)] = VoiceTranscript(
      languageCode: 'en',
      words: wordsOf('See you at six'),
    );
    await oneToOne(tester);
    expect(shown(tester), 'See you at six');
    expect(speech.engine.listened, isEmpty);
    expect(transcribe, findsNothing);
  });

  testWidgets('a tap on a word plays from there, and the word being said is '
      'marked', (tester) async {
    speech.engine.says = 'one two three';
    await oneToOne(tester);
    await tester.tap(transcribe);
    await tester.pumpAndSettle();
    await tester.tapAt(wordAt(tester, 'one two '.length + 1));
    await tester.pump();
    expect(player.calls.last, 'play c/x/voice 50 audio/aac 1000');

    String? marked() {
      String? found;
      tester
          .widget<RichText>(find.byKey(SpokenText.textKey))
          .text
          .visitChildren((span) {
            if (span is TextSpan && span.style?.backgroundColor != null) {
              found = span.text;
            }
            return true;
          });
      return found;
    }

    player.at(const Duration(milliseconds: 600));
    await tester.pump();
    expect(marked(), 'two');
    player.at(const Duration(milliseconds: 1100));
    await tester.pump();
    expect(marked(), 'three');
    player.state.value = const VoicePlayback(id: 'another', playing: true);
    await tester.pump();
    expect(marked(), isNull);
  });

  testWidgets('the wrong language: another one is chosen, and the chat '
      'remembers it', (tester) async {
    await oneToOne(tester);
    await tester.tap(transcribe);
    await tester.pumpAndSettle();
    speech.engine.says = 'سلام آشا';
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText).last, 'urdu');
    await tester.pumpAndSettle();
    await tester.tap(find.text('اردو'));
    await tester.pumpAndSettle();
    expect(shown(tester), 'سلام آشا');
    expect(
      tester.widget<RichText>(find.byKey(SpokenText.textKey)).textDirection,
      TextDirection.rtl,
    );
    expect(store.languages[chat], speechLanguageOf('ur'));
    expect(store.kept[(chat, oneMessage)]!.languageCode, 'ur');
  });

  testWidgets('a long one is cut, and opens', (tester) async {
    speech.engine.says = List.filled(200, 'word').join(' ');
    await oneToOne(tester);
    await tester.tap(transcribe);
    await tester.pumpAndSettle();
    final short = tester.getSize(find.byKey(SpokenText.textKey)).height;
    await tester.tap(find.text('Read more'));
    await tester.pumpAndSettle();
    expect(
      tester.getSize(find.byKey(SpokenText.textKey)).height,
      greaterThan(short * 2),
    );
    expect(find.text('Read more'), findsNothing);
  });

  testWidgets('a message that went while it was written down leaves nothing', (
    tester,
  ) async {
    store.gone.add(oneMessage);
    await oneToOne(tester);
    await tester.tap(transcribe);
    await tester.pumpAndSettle();
    expect(find.byKey(SpokenText.textKey), findsNothing);
    expect(store.kept, isEmpty);
  });

  testWidgets('it goes on when the chat is closed, and is there on return', (
    tester,
  ) async {
    speech.engine.hold = Completer();
    await oneToOne(tester);
    await tester.tap(transcribe);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('Transcribing'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    speech.engine.hold!.complete();
    await tester.pumpAndSettle();
    expect(store.kept[(chat, oneMessage)]!.text, 'नमस्ते आशा');
  });

  testWidgets('the vault closes while the chat is open: the words go, and it '
      'works again when it is back (another tab had it)', (tester) async {
    await oneToOne(tester);
    await tester.tap(transcribe);
    await tester.pumpAndSettle();
    expect(find.byKey(SpokenText.textKey), findsOneWidget);
    transcripts.clearSession();
    await tester.pumpAndSettle();
    expect(find.byKey(SpokenText.textKey), findsNothing);
    expect(speech.engine.released, 1);
    await tester.tap(transcribe);
    await tester.pumpAndSettle();
    expect(shown(tester), 'नमस्ते आशा');
  });

  testWidgets('no button without the flag, or where the device cannot', (
    tester,
  ) async {
    await oneToOne(
      tester,
      on: flags.difference({kFeatureLocalVoiceTranscribe}),
    );
    expect(find.byType(VoiceMessageView), findsOneWidget);
    expect(transcribe, findsNothing);
    expect(speech.service.available.value, isNull, reason: 'not even asked');
  });

  testWidgets('no button where the engine is missing', (tester) async {
    speech.engine.isSupported = false;
    await oneToOne(tester);
    expect(transcribe, findsNothing);
  });

  testWidgets('for a screen reader it is one text, and the button has a name', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await oneToOne(tester);
    expect(
      tester.getSemantics(transcribe),
      isSemantics(tooltip: 'Transcribe', isButton: true, hasTapAction: true),
    );
    await tester.tap(transcribe);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('नमस्ते आशा'), findsOneWidget);
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}
