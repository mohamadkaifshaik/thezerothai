import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/speech/speech_flow.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:dzeroth/features/messages/domain/voice_messages.dart';
import 'package:dzeroth/features/messages/domain/voice_transcript.dart';
import 'package:dzeroth/features/messages/domain/voice_transcripts.dart';
import 'package:dzeroth/features/messages/presentation/thread/attachment_view.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/settings/presentation/speech_settings_sheet.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/speech/speech_language_sheet.dart';
import 'package:dzeroth/shared/widgets/speech/speech_setup_sheet.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes/fake_chat_media.dart';
import '../support/fakes/fake_speech.dart';
import '../support/fakes/fake_transcripts.dart';
import '../support/fakes/fake_voice.dart';
import '../support/fakes/scheduled_flags.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';

// Speech to text: what a voice message shows on its way to words, in both
// colours of bubble, and the two sheets.

const _chat = ChatScope.conversation('c1');
const _said = 'I am at the station, the train is ten minutes late.';

void main() {
  setUpAll(loadScreenFonts);

  Future<void> show(WidgetTester tester, ScreenLook look, Widget home) async {
    tester.view
      ..physicalSize = look.size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: look.brightness),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(look.textScale)),
          child: child!,
        ),
        home: Scaffold(body: SafeArea(child: home)),
      ),
    );
    await tester.pumpAndSettle();
  }

  pictureScreen('voice_transcripts', (tester, look) async {
    final media = FakeChatMedia();
    final player = FakeVoicePlayer();
    final store = FakeTranscriptStore();
    final speech = FakeSpeech(here: packsFor(['en']));
    final transcripts = VoiceTranscripts(
      speech: speech.service,
      images: media.images,
      store: store,
    );
    addTearDown(transcripts.clearSession);
    pb.MessageAttachment voice(String id) => pb.MessageAttachment(
      kind: kVoiceAttachment,
      media: pb.MessageMedia(objectId: id, mimeType: 'audio/aac'),
      durationMs: 10000,
      waveform: Uint8List.fromList([
        for (var i = 0; i < kVoiceWaveformBars; i++) 40 + (i * 53) % 200,
      ]),
    );
    store.kept[(_chat, 'kept')] = VoiceTranscript(
      languageCode: 'en',
      words: wordsOf(_said),
    );
    final english = speechLanguageOf('en')!;
    final hindi = speechLanguageOf('hi')!;
    final states = <(String, bool, SpeechFlowState?)>[
      ('new', false, null),
      ('kept', false, null),
      ('working', true, const SpeechWorking(0.4)),
      ('asks', false, SpeechAsks([english, hindi])),
      ('needs', true, SpeechNeedsPack(hindi, 31900000)),
      ('failed', false, const SpeechFailed(SpeechFailure.offline)),
    ];
    final now = DateTime.now();
    await show(
      tester,
      look,
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ChatImages>.value(value: media.images),
          RepositoryProvider<VoicePlayer>.value(value: player),
          RepositoryProvider<VoiceTranscripts>.value(value: transcripts),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboardingWithFlags({kFeatureLocalVoiceTranscribe}),
          child: Builder(
            builder: (context) => ListView(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              children: [
                for (final (id, own, _) in states)
                  MessageBubble.group(
                    id: id,
                    own: own,
                    text: '',
                    at: now,
                    now: now,
                    peerName: 'Sam Rivera',
                    firstOfGroup: true,
                    lastOfGroup: false,
                    onOpenLink: (_) {},
                    attachment: bubbleAttachment(
                      context,
                      scope: _chat,
                      attachment: voice(id),
                      own: own,
                      messageId: id,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    for (final (id, _, state) in states) {
      if (state == null) continue;
      transcripts.open(_chat, id, voice(id)).value = state;
      transcripts.close(_chat, id);
    }
    // Where the word "station" is said.
    player.state.value = const VoicePlayback(
      id: 'kept',
      position: Duration(milliseconds: 2100),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }, looks: const [kPhoneLight, kPhoneDark, kPhoneLargeText, kTabletLight]);

  pictureScreen('speech_setup', (tester, look) async {
    final speech = FakeSpeech();
    late BuildContext page;
    await show(
      tester,
      look,
      Builder(
        builder: (context) {
          page = context;
          return const SizedBox.expand();
        },
      ),
    );
    unawaited(showSpeechSetupSheet(page, speech.service, onMobileData: true));
    await tester.pumpAndSettle();
  }, looks: const [kPhoneLight, kPhoneDark, kPhoneLargeText, kDesktopDark]);

  pictureScreen('speech_settings', (tester, look) async {
    final speech = FakeSpeech(here: packsFor(['hi', 'en']));
    late BuildContext page;
    await show(
      tester,
      look,
      Builder(
        builder: (context) {
          page = context;
          return const SizedBox.expand();
        },
      ),
    );
    unawaited(showSpeechSettingsSheet(page, speech.service));
    await tester.pumpAndSettle();
  }, looks: const [kPhoneLight, kPhoneDark, kPhoneLargeText, kDesktopDark]);

  pictureScreen('speech_languages', (tester, look) async {
    late BuildContext page;
    await show(
      tester,
      look,
      Builder(
        builder: (context) {
          page = context;
          return const SizedBox.expand();
        },
      ),
    );
    unawaited(
      showSpeechLanguageSheet(
        page,
        first: [speechLanguageOf('en')!, speechLanguageOf('es')!],
        selected: speechLanguageOf('en'),
      ),
    );
    await tester.pumpAndSettle();
  }, looks: kOverlayLooks);
}
