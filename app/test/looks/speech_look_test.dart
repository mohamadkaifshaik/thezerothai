import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/speech/speech_flow.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/speech/speech_service.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/translation/translation_languages.dart';
import 'package:dzeroth/core/translation/translation_service.dart';
import 'package:dzeroth/core/translation/translation_settings.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_videos.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:dzeroth/features/messages/domain/message_text_rules.dart';
import 'package:dzeroth/features/messages/domain/voice_messages.dart';
import 'package:dzeroth/features/messages/domain/voice_transcript.dart';
import 'package:dzeroth/features/messages/domain/chat_transcripts.dart';
import 'package:dzeroth/features/messages/presentation/thread/attachment_view.dart';
import 'package:dzeroth/features/messages/presentation/widgets/chat_video.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_input_bar.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/settings/presentation/speech_settings_sheet.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/inputs/app_search_box.dart';
import 'package:dzeroth/shared/widgets/speech/dictation_button.dart';
import 'package:dzeroth/shared/widgets/speech/speech_language_sheet.dart';
import 'package:dzeroth/shared/widgets/speech/speech_setup_sheet.dart';
import 'package:dzeroth/shared/widgets/speech/translation_model_sheet.dart';
import 'package:dzeroth/shared/widgets/speech/translation_sheet.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes/fake_chat_media.dart';
import '../support/fakes/fake_speech.dart';
import '../support/fakes/fake_transcripts.dart';
import '../support/fakes/fake_translation.dart';
import '../support/fakes/fake_video_controller.dart';
import '../support/fakes/fake_voice.dart';
import '../support/fakes/scheduled_flags.dart';
import '../support/helpers/readable_check.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';

// Speech to text: what a voice message shows on its way to words, in both
// colours of bubble, and the two sheets.

const _chat = ChatScope.conversation('c1');
const _said = 'I am at the station, the train is ten minutes late.';

class _Stage implements ChatVideoStage {
  @override
  Future<StagedChatVideo> open(
    ChatVideoReader video, {
    void Function(double done)? onProgress,
  }) async =>
      StagedChatVideo(Uri.parse('http://127.0.0.1:1/x.mp4'), () async {});
}

class _Video extends ChatVideoReader {
  _Video(ChatImages images)
    : super(images, _chat, pb.MessageAttachment(), messageId: 'm1');

  @override
  Future<Uint8List> poster() async => Uint8List(1);
}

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
    final transcripts = ChatTranscripts(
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
          RepositoryProvider<ChatTranscripts>.value(value: transcripts),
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

  // Not [pictureScreen]: the player under the captions has a seek bar that shows
  // no keyboard focus and a tap area without a name, which are not theirs.
  for (final look in [kPhoneLight, kPhoneLargeText, kDesktopDark]) {
    testWidgets('chat_video_captions, ${look.name}', (tester) async {
      WidgetsApp.debugAllowBannerOverride = false;
      addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
      final media = FakeChatMedia();
      final store = FakeTranscriptStore();
      final speech = FakeSpeech(here: packsFor(['en']));
      final transcripts = ChatTranscripts(
        speech: speech.service,
        images: media.images,
        store: store,
      );
      store.kept[(_chat, 'm1')] = VoiceTranscript(
        languageCode: 'en',
        words: wordsOf(_said),
      );
      late FakeVideoController player;
      await show(
        tester,
        look,
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ChatImages>.value(value: media.images),
            RepositoryProvider<ChatTranscripts>.value(value: transcripts),
          ],
          child: BlocProvider<OnboardingBloc>.value(
            value: onboardingWithFlags({kFeatureLocalVideoCaptions}),
            child: ChatVideoScreen(
              video: _Video(media.images),
              stage: _Stage(),
              createPlayer: (address) => player = FakeVideoController(
                address,
                length: const Duration(seconds: 72),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(ChatVideoScreen.captionsKey));
      await tester.pumpAndSettle();
      await player.pause();
      await player.seekTo(const Duration(seconds: 2));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await expectScreenGolden(tester, 'chat_video_captions_${look.name}');
      expect(await faintInk(tester), isEmpty);
    });
  }

  pictureScreen('dictation', (tester, look) async {
    final speech = FakeSpeech(
      here: packsFor(['hi']),
      spoken: [const Locale('hi')],
    );
    final search = TextEditingController();
    final message = TextEditingController();
    await show(
      tester,
      look,
      RepositoryProvider<SpeechService>.value(
        value: speech.service,
        child: BlocProvider<OnboardingBloc>.value(
          value: onboardingWithFlags({kFeatureLocalDictation}),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: AppSearchBox(
                  hint: 'Search messages',
                  controller: search,
                  end: (clear) =>
                      DictationButton(controller: search, after: clear),
                ),
              ),
              const Spacer(),
              MessageInputBar(
                controller: message,
                hintText: 'Message',
                onChanged: (_) {},
                onSubmit: () {},
                draft: analyzeMessageDraft('On my way', encrypted: true),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(DictationButton.buttonKey).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    speech.engine.live!.add((finished: wordsOf('On my way'), open: ''));
    await tester.pump();
    await tester.tap(find.byKey(DictationButton.buttonKey).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }, looks: const [kPhoneLight, kPhoneDark, kPhoneLargeText]);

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

  const spanish = 'Estoy en la estación. El tren llega diez minutos tarde.';
  const english = ['I am at the station.', 'The train is ten minutes late.'];

  // Both lines of a received and of a sent message, a language that cannot be
  // translated, and one whose model is not here.
  pictureScreen('voice_translations', (tester, look) async {
    final media = FakeChatMedia();
    final store = FakeTranscriptStore();
    final transcripts = ChatTranscripts(
      speech: FakeSpeech(here: packsFor(['en'])).service,
      images: media.images,
      store: store,
    );
    addTearDown(transcripts.clearSession);
    final translation = FakeTranslation(
      here: ['en', 'es'],
      mode: SpeechMode.dual,
    );
    for (final (id, language) in const [
      ('theirs', 'es'),
      ('mine', 'es'),
      ('cannot', 'az'),
      ('needs', 'it'),
    ]) {
      store.kept[(_chat, id)] = VoiceTranscript(
        languageCode: language,
        words: wordsOf(language == 'es' ? spanish : 'Ciao.'),
      );
      if (language == 'es') {
        store.kept[(_chat, id)] = store.kept[(_chat, id)]!.withTranslation(
          'en',
          english,
        );
      }
    }
    final now = DateTime.now();
    await show(
      tester,
      look,
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ChatImages>.value(value: media.images),
          RepositoryProvider<VoicePlayer>.value(value: FakeVoicePlayer()),
          RepositoryProvider<ChatTranscripts>.value(value: transcripts),
          RepositoryProvider<TranslationService>.value(
            value: translation.service,
          ),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboardingWithFlags({
            kFeatureLocalVoiceTranscribe,
            kFeatureLocalTranslation,
          }),
          child: Builder(
            builder: (context) => ListView(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
              children: [
                for (final id in const ['theirs', 'mine', 'cannot', 'needs'])
                  MessageBubble.group(
                    id: id,
                    own: id == 'mine',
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
                      attachment: pb.MessageAttachment(
                        kind: kVoiceAttachment,
                        media: pb.MessageMedia(
                          objectId: id,
                          mimeType: 'audio/aac',
                        ),
                        durationMs: 10000,
                        waveform: Uint8List.fromList([
                          for (var i = 0; i < kVoiceWaveformBars; i++)
                            40 + (i * 53) % 200,
                        ]),
                      ),
                      own: id == 'mine',
                      messageId: id,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await loadAssetImages(tester);
  }, looks: const [kPhoneLight, kPhoneDark, kPhoneLargeText]);

  for (final look in [kPhoneLight, kPhoneLargeText]) {
    testWidgets('chat_video_translation, ${look.name}', (tester) async {
      WidgetsApp.debugAllowBannerOverride = false;
      addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
      final media = FakeChatMedia();
      final store = FakeTranscriptStore();
      store.kept[(_chat, 'm1')] = VoiceTranscript(
        languageCode: 'es',
        words: wordsOf(spanish),
      ).withTranslation('en', english);
      final translation = FakeTranslation(mode: SpeechMode.dual);
      late FakeVideoController player;
      await show(
        tester,
        look,
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<ChatImages>.value(value: media.images),
            RepositoryProvider<ChatTranscripts>.value(
              value: ChatTranscripts(
                speech: FakeSpeech(here: packsFor(['es'])).service,
                images: media.images,
                store: store,
              ),
            ),
            RepositoryProvider<TranslationService>.value(
              value: translation.service,
            ),
          ],
          child: BlocProvider<OnboardingBloc>.value(
            value: onboardingWithFlags({
              kFeatureLocalVideoCaptions,
              kFeatureLocalTranslation,
            }),
            child: ChatVideoScreen(
              video: _Video(media.images),
              stage: _Stage(),
              createPlayer: (address) => player = FakeVideoController(
                address,
                length: const Duration(seconds: 72),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(ChatVideoScreen.captionsKey));
      await tester.pumpAndSettle();
      await player.pause();
      await player.seekTo(const Duration(milliseconds: 500));
      await tester.pump();
      await loadAssetImages(tester);
      expect(tester.takeException(), isNull);
      await expectScreenGolden(tester, 'chat_video_translation_${look.name}');
    });
  }

  for (final (name, noticed) in const [
    ('translation_notice', false),
    ('translation_choice', true),
  ]) {
    pictureScreen(name, (tester, look) async {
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
      final translation = FakeTranslation(
        mode: SpeechMode.dual,
        noticed: noticed,
      );
      unawaited(showTranslationSheet(page, translation.service));
      await tester.pumpAndSettle();
    }, looks: const [kPhoneLight, kPhoneDark, kPhoneLargeText, kDesktopDark]);
  }

  // Spanish at the microphone, English in the field: once while it is said, and
  // once with a sentence that failed after the microphone went off.
  for (final (name, fails) in const [
    ('dictation_translation', false),
    ('dictation_translation_failed', true),
  ]) {
    pictureScreen(name, (tester, look) async {
      final speech = FakeSpeech(
        here: packsFor(['es']),
        spoken: const [Locale('es')],
      );
      final translation = FakeTranslation(here: ['es', 'en']);
      translation.dictation.value = translation.dictation.value.copyWith(
        mode: SpeechMode.dual,
        noticeAccepted: true,
      );
      if (fails) translation.engine.fails.add('Estoy en la estación.');
      final message = TextEditingController();
      await show(
        tester,
        look,
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<SpeechService>.value(value: speech.service),
            RepositoryProvider<TranslationService>.value(
              value: translation.service,
            ),
          ],
          child: BlocProvider<OnboardingBloc>.value(
            value: onboardingWithFlags({
              kFeatureLocalDictation,
              kFeatureLocalTranslation,
            }),
            child: Column(
              children: [
                const Spacer(),
                MessageInputBar(
                  controller: message,
                  hintText: 'Message',
                  onChanged: (_) {},
                  onSubmit: () {},
                  draft: analyzeMessageDraft('On my way', encrypted: true),
                ),
              ],
            ),
          ),
        ),
      );
      Future<void> beat() async {
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 20));
        }
      }

      await tester.tap(find.byKey(DictationButton.buttonKey));
      await beat();
      message.text = fails ? '' : 'Hi Asha!';
      await tester.pump(const Duration(seconds: 1));
      speech.engine.live!.add((
        finished: fails ? wordsOf('Estoy en la estación.') : const [],
        open: fails ? '' : 'Estoy en la estación y el tren llega',
      ));
      await beat();
      if (fails) {
        await tester.tap(find.byKey(DictationButton.buttonKey));
        await beat();
      }
      await tester.runAsync(
        () => precacheImage(
          tester.widget<Image>(find.byType(Image).last).image,
          tester.element(find.byType(Image).last),
        ),
      );
      await beat();
      addTearDown(() => tester.pumpWidget(const SizedBox()));
    }, looks: const [kPhoneLight, kPhoneDark, kPhoneLargeText]);
  }

  for (final (name, open) in <(String, Future<void> Function(BuildContext))>[
    (
      'dictation_translation_sheet',
      (page) => showDictationTranslationSheet(
        page,
        FakeTranslation(noticed: false).service,
      ),
    ),
    (
      'dictation_translation_models',
      (page) => showTranslationModelSheet(page, FakeTranslation().service, [
        translationLanguageOf('hi')!,
      ], onMobileData: true),
    ),
  ]) {
    pictureScreen(name, (tester, look) async {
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
      unawaited(open(page));
      await tester.pumpAndSettle();
    }, looks: const [kPhoneLight, kPhoneDark, kPhoneLargeText]);
  }
}

/// Google's badge is a file: a test draws it only once it was read.
Future<void> loadAssetImages(WidgetTester tester) async {
  await tester.runAsync(() async {
    for (final image in find.byType(Image).evaluate()) {
      await precacheImage((image.widget as Image).image, image);
    }
  });
  await tester.pumpAndSettle();
}
