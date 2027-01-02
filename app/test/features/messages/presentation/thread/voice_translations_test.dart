import 'dart:async';

import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/translation/translation_service.dart';
import 'package:dzeroth/core/translation/translation_settings.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_transcripts.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:dzeroth/features/messages/domain/voice_messages.dart';
import 'package:dzeroth/features/messages/domain/voice_transcript.dart';
import 'package:dzeroth/features/messages/presentation/widgets/voice_message.dart';
import 'package:dzeroth/features/messages/presentation/widgets/voice_transcript_view.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/speech/google_translate_badge.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_chat_media.dart';
import '../../../../support/fakes/fake_speech.dart';
import '../../../../support/fakes/fake_transcripts.dart';
import '../../../../support/fakes/fake_translation.dart';
import '../../../../support/fakes/fake_voice.dart';
import '../../../../support/fakes/scheduled_flags.dart';

const _chat = ChatScope.conversation('c1');
const _flags = {kFeatureLocalVoiceTranscribe, kFeatureLocalTranslation};

/// The words of a voice message in the person's own language.
void main() {
  late FakeSpeech speech;
  late FakeTranslation fake;
  late FakeTranscriptStore store;
  late FakeVoicePlayer player;

  setUp(() {
    speech = FakeSpeech(here: packsFor(const ['hi', 'pa', 'en']));
    speech.engine.says = 'मैं यहाँ हूँ। आओ।';
    fake = FakeTranslation(here: const ['hi', 'en', 'ta']);
    store = FakeTranscriptStore();
    player = FakeVoicePlayer();
  });

  Future<void> open(WidgetTester tester, {Set<String> flags = _flags}) async {
    tester.view
      ..physicalSize = const Size(400, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final media = FakeChatMedia();
    final sealed = await media.images.sealFile(
      Uint8List.fromList(List.filled(50, 3)),
      'audio/aac',
    );
    media.api.objects['c/x/voice'] = sealed.pieces.single;
    final transcripts = ChatTranscripts(
      speech: speech.service,
      images: media.images,
      store: store,
    );
    addTearDown(transcripts.clearSession);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<ChatImages>.value(value: media.images),
          RepositoryProvider<VoicePlayer>.value(value: player),
          RepositoryProvider<ChatTranscripts>.value(value: transcripts),
          RepositoryProvider<TranslationService>.value(value: fake.service),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboardingWithFlags(flags),
          child: MaterialApp(
            theme: appLightTheme,
            home: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: 300,
                  child: VoiceMessageView(
                    scope: _chat,
                    attachment: pb.MessageAttachment(
                      kind: kVoiceAttachment,
                      media: sealed.media..objectId = 'c/x/voice',
                      durationMs: 10000,
                      waveform: [10, 200, 90],
                    ),
                    messageId: 'm1',
                    own: false,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> transcribe(WidgetTester tester) async {
    await tester.tap(find.byKey(VoiceTranscribeButton.buttonKey));
    await tester.pumpAndSettle();
  }

  void mode(SpeechMode mode) =>
      fake.settings.value = fake.settings.value.copyWith(mode: mode);

  /// What is read on the screen, as a screen reader has it too.
  Finder said(String text) => find.bySemanticsLabel(text);
  final badge = find.byType(GoogleTranslateBadge);

  testWidgets('with the flag off it is as before, also for somebody who had '
      'turned translation on', (tester) async {
    mode(SpeechMode.translationOnly);
    await open(tester, flags: const {kFeatureLocalVoiceTranscribe});
    await transcribe(tester);
    expect(said('मैं यहाँ हूँ। आओ।'), findsOneWidget);
    expect(find.text('Translate with Google'), findsNothing);
    expect(find.text('Translation'), findsNothing);
    expect(badge, findsNothing);
    expect(fake.engine.untouched, isTrue);
  });

  testWidgets('not turned on: the text, and the way to turn it on', (
    tester,
  ) async {
    await open(tester);
    await transcribe(tester);
    expect(said('मैं यहाँ हूँ। आओ।'), findsOneWidget);
    expect(find.text('Translate with Google'), findsOneWidget);
    expect(badge, findsNothing);
    expect(fake.engine.untouched, isTrue);
  });

  testWidgets('the first time it says what Google is told, and does nothing '
      'before the person agrees', (tester) async {
    fake = FakeTranslation(here: const ['hi', 'en'], noticed: false);
    await open(tester);
    await transcribe(tester);
    await tester.tap(find.text('Translate with Google'));
    await tester.pumpAndSettle();
    expect(find.textContaining('not sent to Google'), findsOneWidget);
    expect(find.textContaining('the two languages'), findsOneWidget);
    expect(fake.engine.untouched, isTrue);
    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(fake.settings.value.noticeAccepted, isTrue);
    expect(fake.settings.value.mode, SpeechMode.dual);
    expect(find.text('en:मैं यहाँ हूँ।'), findsOneWidget);
    expect(badge, findsOneWidget);
  });

  testWidgets('swiped away, the sheet changes nothing', (tester) async {
    fake = FakeTranslation(here: const ['hi', 'en'], noticed: false);
    await open(tester);
    await transcribe(tester);
    await tester.tap(find.text('Translate with Google'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Turn on'), findsNothing);
    expect(fake.settings.value.mode, SpeechMode.sttOnly);
    expect(fake.settings.value.noticeAccepted, isFalse);
  });

  testWidgets('both: each sentence with its translation under it', (
    tester,
  ) async {
    mode(SpeechMode.dual);
    await open(tester);
    await transcribe(tester);
    final tops = [
      for (final finder in [
        said('मैं यहाँ हूँ।'),
        find.text('en:मैं यहाँ हूँ।'),
        said('आओ।'),
        find.text('en:आओ।'),
        badge,
      ])
        tester.getTopLeft(finder).dy,
    ];
    expect(tops, [...tops]..sort());
    expect(tops.toSet(), hasLength(5));
    expect(find.bySemanticsLabel('Translated by Google'), findsOneWidget);
  });

  testWidgets('only the translation', (tester) async {
    mode(SpeechMode.translationOnly);
    await open(tester);
    await transcribe(tester);
    expect(find.text('en:मैं यहाँ हूँ।'), findsOneWidget);
    expect(said('मैं यहाँ हूँ।'), findsNothing);
    expect(badge, findsOneWidget);
  });

  testWidgets('what is said shows while it is written down, and is '
      'translated when its sentence is over', (tester) async {
    mode(SpeechMode.dual);
    speech.engine.hold = Completer();
    await open(tester);
    await tester.tap(find.byKey(VoiceTranscribeButton.buttonKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(said('मैं'), findsOneWidget);
    expect(find.textContaining('Transcribing'), findsOneWidget);
    expect(fake.engine.translated, isEmpty);
    expect(badge, findsNothing);
    speech.engine.hold!.complete();
    await tester.pumpAndSettle();
    expect(find.text('en:मैं यहाँ हूँ।'), findsOneWidget);
  });

  testWidgets('a model that is not here is downloaded after a tap, with its '
      'size said', (tester) async {
    fake = FakeTranslation(
      here: const ['en'],
      mode: SpeechMode.translationOnly,
    );
    await open(tester);
    await transcribe(tester);
    expect(said('मैं यहाँ हूँ।'), findsOneWidget, reason: 'never blank');
    expect(
      find.text('To translate, download Hindi (about 30 MB).'),
      findsOneWidget,
    );
    expect(fake.engine.downloaded, isEmpty);
    fake.engine.downloading = Completer();
    await tester.tap(find.text('Download'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('Downloading Hindi'), findsOneWidget);
    fake.engine.downloading!.complete();
    await tester.pumpAndSettle();
    expect(find.text('en:मैं यहाँ हूँ।'), findsOneWidget);
  });

  testWidgets('a download that fails can be tried again', (tester) async {
    fake = FakeTranslation(here: const ['en'], mode: SpeechMode.dual);
    fake.engine.downloadFails = true;
    await open(tester);
    await transcribe(tester);
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't download it"), findsOneWidget);
    fake.engine.downloadFails = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('en:मैं यहाँ हूँ।'), findsOneWidget);
  });

  testWidgets('a language that cannot be translated keeps its text, and is '
      'named', (tester) async {
    mode(SpeechMode.translationOnly);
    speech.engine
      ..says = 'ਸਤ।'
      ..heard = (
        speechMs: 4000,
        guesses: const [(detectorCode: 'pa', confidence: 0.95)],
      );
    await open(tester);
    await transcribe(tester);
    expect(said('ਸਤ।'), findsOneWidget);
    expect(find.text("Punjabi can't be translated yet."), findsOneWidget);
    expect(badge, findsNothing);
  });

  testWidgets('a message in the person\'s own language looks as ever', (
    tester,
  ) async {
    mode(SpeechMode.translationOnly);
    speech.engine
      ..says = 'I am here. Come.'
      ..heard = (
        speechMs: 4000,
        guesses: const [(detectorCode: 'en', confidence: 0.95)],
      );
    await open(tester);
    await transcribe(tester);
    expect(said('I am here. Come.'), findsOneWidget, reason: 'one text');
    expect(badge, findsNothing);
    expect(find.text('Translation'), findsOneWidget);
    expect(fake.engine.untouched, isTrue);
  });

  testWidgets('seen again, it comes from what was kept', (tester) async {
    mode(SpeechMode.translationOnly);
    store.kept[(_chat, 'm1')] = VoiceTranscript(
      languageCode: 'hi',
      words: wordsOf('एक। दो।'),
    ).withTranslation('en', ['One.', 'Two.']);
    await open(tester);
    expect(find.text('One.'), findsOneWidget);
    expect(find.text('Two.'), findsOneWidget);
    expect(badge, findsOneWidget);
    expect(fake.engine.untouched, isTrue);
  });

  testWidgets('a new translation is kept with the message', (tester) async {
    mode(SpeechMode.dual);
    await open(tester);
    await transcribe(tester);
    expect(store.kept[(_chat, 'm1')]!.translations, {
      'en': ['en:मैं यहाँ हूँ।', 'en:आओ।'],
    });
  });

  testWidgets('a tap on a word plays from there in both lines too', (
    tester,
  ) async {
    mode(SpeechMode.dual);
    await open(tester);
    await transcribe(tester);
    await tester.tap(said('आओ।'));
    await tester.pumpAndSettle();
    expect(player.state.value.position, const Duration(milliseconds: 1500));
  });

  testWidgets('copies what is read, as private as the message', (tester) async {
    final copied = <(String, Object?)>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dzeroth/clipboard'),
      (call) async {
        copied.add((call.method, call.arguments));
        return null;
      },
    );
    mode(SpeechMode.translationOnly);
    await open(tester);
    await transcribe(tester);
    await tester.tap(find.text('Copy'));
    await tester.pumpAndSettle();
    expect(copied, [('copySensitive', 'en:मैं यहाँ हूँ। en:आओ।')]);
  });

  testWidgets('the sheet changes the mode and the language, and turns it '
      'off', (tester) async {
    mode(SpeechMode.dual);
    await open(tester);
    await transcribe(tester);
    await tester.tap(find.text('Translation'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Translation').last);
    await tester.pumpAndSettle();
    expect(fake.settings.value.mode, SpeechMode.translationOnly);

    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'tam');
    await tester.pumpAndSettle();
    await tester.tap(find.text('தமிழ்'));
    await tester.pumpAndSettle();
    expect(fake.settings.value.targetLanguage.code, 'ta');
    expect(find.text('ta:मैं यहाँ हूँ।'), findsOneWidget);

    await tester.tap(find.text('Transcript'));
    await tester.pumpAndSettle();
    expect(fake.settings.value.mode, SpeechMode.sttOnly);
    expect(fake.engine.open, isEmpty);
    expect(badge, findsNothing);
  });

  testWidgets('Urdu is read from the right, its translation from the '
      'left', (tester) async {
    mode(SpeechMode.dual);
    fake.engine.here.add('ur');
    speech = FakeSpeech(here: packsFor(const ['ur']));
    speech.engine
      ..says = 'آؤ۔'
      ..heard = (
        speechMs: 4000,
        guesses: const [(detectorCode: 'ur', confidence: 0.95)],
      );
    await open(tester);
    await transcribe(tester);
    TextDirection of(Finder finder) => tester
        .widget<RichText>(
          find.descendant(
            of: finder,
            matching: find.byType(RichText),
            matchRoot: true,
          ),
        )
        .textDirection!;
    expect(of(find.byKey(SpokenText.textKey)), TextDirection.rtl);
    expect(of(find.text('en:آؤ۔')), TextDirection.ltr);
    expect(speechLanguageOf('ur')!.rightToLeft, isTrue);
  });
}
