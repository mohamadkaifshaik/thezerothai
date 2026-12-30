import 'dart:async';

import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_transcripts.dart';
import 'package:dzeroth/features/messages/domain/chat_videos.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:dzeroth/features/messages/domain/voice_transcript.dart';
import 'package:dzeroth/features/messages/presentation/widgets/chat_video.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_chat_media.dart';
import '../../../../support/fakes/fake_speech.dart';
import '../../../../support/fakes/fake_transcripts.dart';
import '../../../../support/fakes/fake_video_controller.dart';
import '../../../../support/fakes/scheduled_flags.dart';

class _Stage implements ChatVideoStage {
  int closed = 0;

  @override
  Future<StagedChatVideo> open(
    ChatVideoReader video, {
    void Function(double done)? onProgress,
  }) async => StagedChatVideo(
    Uri.parse('http://127.0.0.1:1/x.mp4'),
    () async => closed++,
  );
}

/// A video whose still is there. Reading any of the video is counted.
class _Video extends ChatVideoReader {
  _Video(ChatImages images, {super.messageId})
    : super(images, _chat, pb.MessageAttachment(kind: kVideoAttachment));

  int reads = 0;

  @override
  Future<Uint8List> poster() async => Uint8List(1);

  @override
  Future<Uint8List> read(int from, int to) async {
    reads++;
    return Uint8List(0);
  }
}

const _chat = ChatScope.conversation('c1');

/// Captions of the videos in chats, made on this device.
void main() {
  late FakeChatMedia media;
  late FakeSpeech speech;
  late FakeTranscriptStore store;
  late FakeVideoController player;
  late _Video video;

  setUp(() {
    media = FakeChatMedia();
    speech = FakeSpeech(here: packsFor(['en', 'hi']));
    store = FakeTranscriptStore();
    speech.engine
      ..heard = (
        speechMs: 4000,
        guesses: [(detectorCode: 'en', confidence: 0.99)],
      )
      ..says = 'We leave. Come now';
  });

  Future<void> play(
    WidgetTester tester, {
    Set<String> flags = const {kFeatureLocalVideoCaptions},
    String messageId = 'm1',
  }) async {
    video = _Video(media.images, messageId: messageId);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ChatImages>.value(value: media.images),
          RepositoryProvider<ChatTranscripts>.value(
            value: ChatTranscripts(
              speech: speech.service,
              images: media.images,
              store: store,
            ),
          ),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboardingWithFlags(flags),
          child: MaterialApp(
            theme: buildAppTheme(brightness: Brightness.dark),
            home: ChatVideoScreen(
              video: video,
              stage: _Stage(),
              createPlayer: (address) => player = FakeVideoController(
                address,
                length: const Duration(seconds: 72),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final cc = find.byKey(ChatVideoScreen.captionsKey);
  Future<void> at(WidgetTester tester, int ms) async {
    await player.seekTo(Duration(milliseconds: ms));
    await tester.pump();
  }

  testWidgets('the line that is said shows while it is said, and what was '
      'heard is kept', (tester) async {
    await play(tester);
    expect(find.text('We leave.'), findsNothing);
    await tester.tap(cc);
    await tester.pumpAndSettle();
    expect(speech.audio.sources, [
      ('http://127.0.0.1:1/x.mp4', Duration.zero, const Duration(seconds: 72)),
    ]);
    await at(tester, 200);
    expect(find.text('We leave.'), findsOneWidget);
    await at(tester, 1200);
    expect(find.text('We leave.'), findsNothing);
    expect(find.text('Come now'), findsOneWidget);
    await at(tester, 30000);
    expect(find.text('Come now'), findsNothing);
    expect(store.kept[(_chat, 'm1')]!.text, 'We leave. Come now');
    expect(video.reads, 0, reason: 'the video is never taken into memory');

    await at(tester, 200);
    await tester.tap(cc);
    await tester.pump();
    expect(find.text('We leave.'), findsNothing);
  });

  testWidgets('what was written down before is used', (tester) async {
    store.kept[(_chat, 'm1')] = VoiceTranscript(
      languageCode: 'hi',
      words: wordsOf('नमस्ते'),
    );
    await play(tester);
    await tester.tap(cc);
    await tester.pumpAndSettle();
    await at(tester, 200);
    expect(find.text('नमस्ते'), findsOneWidget);
    expect(speech.engine.listened, isEmpty);
    expect(speech.audio.sources, isEmpty);
  });

  testWidgets('while it stands still, the language can be changed', (
    tester,
  ) async {
    await play(tester);
    await tester.tap(cc);
    await tester.pumpAndSettle();
    expect(find.text('Change'), findsNothing);
    await tester.tap(find.byKey(ChatVideoScreen.playKey));
    await tester.pumpAndSettle();
    speech.engine.says = 'चलो';
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'hindi');
    await tester.pumpAndSettle();
    await tester.tap(find.text('हिन्दी'));
    await tester.pumpAndSettle();
    await at(tester, 200);
    expect(find.text('चलो'), findsOneWidget);
    expect(store.kept[(_chat, 'm1')]!.languageCode, 'hi');
  });

  testWidgets('closing the video stops the work', (tester) async {
    speech.engine.hold = Completer();
    await play(tester);
    await tester.tap(cc);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('Transcribing'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    speech.engine.hold!.complete();
    await tester.pumpAndSettle();
    expect(speech.engine.stopped, 1);
    expect(store.kept, isEmpty);
  });

  testWidgets('no button without its flag, or where the device cannot', (
    tester,
  ) async {
    await play(tester, flags: const {kFeatureLocalVoiceTranscribe});
    expect(cc, findsNothing);
    speech.engine.isSupported = false;
    await tester.pumpWidget(const SizedBox());
    await play(tester);
    expect(cc, findsNothing);
  });
}
