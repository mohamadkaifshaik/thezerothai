import 'dart:async';

import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/speech/speech_service.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/translation/translation_service.dart';
import 'package:dzeroth/core/translation/translation_settings.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/shared/widgets/speech/dictation_button.dart';
import 'package:dzeroth/shared/widgets/speech/google_translate_badge.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fakes/fake_speech.dart';
import '../../../support/fakes/fake_translation.dart';
import '../../../support/fakes/scheduled_flags.dart';

const _flags = {kFeatureLocalDictation, kFeatureLocalTranslation};

/// The button beside a message field: Hindi is spoken, English is wanted.
void main() {
  late FakeSpeech speech;
  late FakeTranslation fake;
  late TextEditingController field;

  setUp(() {
    speech = FakeSpeech(
      here: packsFor(['hi', 'pa', 'en']),
      spoken: const [Locale('hi'), Locale('en')],
    );
    fake = FakeTranslation(here: ['hi', 'en']);
    field = TextEditingController();
  });

  void on({bool noticed = true}) => fake.dictation.value = fake.dictation.value
      .copyWith(mode: SpeechMode.dual, noticeAccepted: noticed);

  Future<void> show(
    WidgetTester tester, {
    Set<String> flags = _flags,
    bool translates = true,
    Object? writing,
  }) async {
    tester.view
      ..physicalSize = const Size(400, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<SpeechService>.value(value: speech.service),
          RepositoryProvider<TranslationService>.value(value: fake.service),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboardingWithFlags(flags),
          child: MaterialApp(
            theme: buildAppTheme(brightness: Brightness.light),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: Row(
                  children: [
                    Expanded(child: TextField(controller: field)),
                    DictationButton(
                      controller: field,
                      translates: translates,
                      writing: writing,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final button = find.byKey(DictationButton.buttonKey);
  final badge = find.byType(GoogleTranslateBadge);

  /// Not `pumpAndSettle`: what is at work turns a spinner.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> hear(
    WidgetTester tester, {
    String finished = '',
    String open = '',
  }) async {
    speech.engine.live!.add((
      finished: finished.isEmpty ? const [] : wordsOf(finished),
      open: open,
    ));
    await settle(tester);
  }

  testWidgets('the pill has what is still said and the badge; the field gets '
      'the finished sentence', (tester) async {
    on();
    await show(tester);
    await tap(tester, button);
    expect(find.text('Hindi → English'), findsOneWidget);
    expect(badge, findsOneWidget);
    await hear(tester, open: 'मैं यहाँ');
    expect(find.text('मैं यहाँ'), findsOneWidget);
    expect(field.text, '');
    await hear(tester, finished: 'मैं यहाँ हूँ।');
    expect(field.text, 'en:मैं यहाँ हूँ।');
    expect(find.text('मैं यहाँ हूँ।'), findsNothing);
    await tap(tester, button);
    expect(speech.mic.on, isFalse);
    expect(badge, findsNothing);
    expect(fake.engine.open, isEmpty);
  });

  testWidgets('turned off for dictation it types what is said, also while '
      'reading is translated', (tester) async {
    fake.settings.value = fake.settings.value.copyWith(mode: SpeechMode.dual);
    await show(tester);
    await tap(tester, button);
    expect(find.text('Listening in Hindi'), findsOneWidget);
    await hear(tester, finished: 'आओ।', open: 'मैं');
    expect(field.text, 'आओ। मैं');
    expect(badge, findsNothing);
    expect(fake.engine.untouched, isTrue);
    expect(find.text('Translate with Google'), findsOneWidget);
  });

  testWidgets('a field that is not for it, or without the flag: nothing of it '
      'shows or works', (tester) async {
    on();
    for (final (flags, translates) in [
      (_flags, false),
      (const {kFeatureLocalDictation}, true),
    ]) {
      await show(tester, flags: flags, translates: translates);
      await tap(tester, button);
      expect(find.text('Listening in Hindi'), findsOneWidget);
      expect(find.text('Translate with Google'), findsNothing);
      field.clear();
      await settle(tester);
      await tester.pumpWidget(const SizedBox());
    }
    expect(fake.engine.untouched, isTrue);
  });

  testWidgets('it is turned on from the pill, after the notice, and listens '
      'again', (tester) async {
    fake = FakeTranslation(here: ['hi', 'en'], noticed: false);
    await show(tester);
    await tap(tester, button);
    await hear(tester, finished: 'आओ।');
    await tap(tester, find.text('Translate with Google'));
    expect(speech.mic.on, isFalse, reason: 'not while a sheet is open');
    expect(find.textContaining('the two languages'), findsOneWidget);
    expect(fake.engine.untouched, isTrue);
    await tap(tester, find.text('Turn on'));
    await settle(tester);
    expect(fake.dictation.value.isTranslationEnabled, isTrue);
    expect(fake.settings.value.isTranslationEnabled, isFalse);
    expect(speech.mic.on, isTrue);
    await hear(tester, finished: 'मैं।');
    expect(field.text, 'आओ। en:मैं।');
  });

  testWidgets('the sheet closed without a choice leaves the microphone '
      'off', (tester) async {
    await show(tester);
    await tap(tester, button);
    await tap(tester, find.text('Translate with Google'));
    await tester.tapAt(const Offset(10, 10));
    await settle(tester);
    expect(speech.mic.on, isFalse);
    expect(speech.mic.started, 1);
    expect(fake.dictation.value.isTranslationEnabled, isFalse);
  });

  testWidgets('it is turned off from the pill too', (tester) async {
    on();
    await show(tester);
    await tap(tester, button);
    await tap(tester, find.text('Translation'));
    await tap(tester, find.text('Turn off'));
    await settle(tester);
    expect(fake.dictation.value.isTranslationEnabled, isFalse);
    await hear(tester, finished: 'आओ।');
    expect(field.text, 'आओ।');
  });

  testWidgets('a missing model is asked for before the microphone is on, and '
      'after the download it waits for a tap', (tester) async {
    on();
    fake.engine.here.clear();
    await show(tester);
    await tap(tester, button);
    expect(speech.mic.started, 0);
    expect(
      find.text('To translate, download Hindi and English (about 60 MB).'),
      findsOneWidget,
    );
    expect(fake.engine.downloaded, isEmpty);
    fake.engine.downloading = Completer();
    await tap(tester, find.text('Download'));
    expect(
      find.textContaining('Downloading Hindi and English'),
      findsOneWidget,
    );
    fake.engine.downloading!.complete();
    await settle(tester);
    expect(speech.mic.started, 0, reason: 'nobody said so');
    await tap(tester, find.text('Start speaking'));
    await settle(tester);
    expect(speech.mic.on, isTrue);
    await hear(tester, finished: 'आओ।');
    expect(field.text, 'en:आओ।');
  });

  testWidgets('without the model a person can still dictate, once, as '
      'said', (tester) async {
    on();
    fake.engine.here.clear();
    await show(tester);
    await tap(tester, button);
    await tap(tester, find.text('Without translation'));
    await settle(tester);
    expect(speech.mic.on, isTrue);
    await hear(tester, finished: 'आओ।');
    expect(field.text, 'आओ।');
    expect(fake.dictation.value.isTranslationEnabled, isTrue);
  });

  testWidgets('a download that fails is said in the sheet, and can be tried '
      'again', (tester) async {
    on();
    fake.engine.here.clear();
    fake.engine.downloadFails = true;
    await show(tester);
    await tap(tester, button);
    await tap(tester, find.text('Download'));
    expect(find.textContaining("Couldn't download it"), findsOneWidget);
    fake.engine.downloadFails = false;
    await tap(tester, find.text('Try again'));
    expect(find.text('Start speaking'), findsOneWidget);
  });

  testWidgets('a language that cannot be translated is typed as said, and '
      'named', (tester) async {
    on();
    speech = FakeSpeech(here: packsFor(['pa']), spoken: const [Locale('pa')]);
    await show(tester);
    await tap(tester, button);
    expect(find.text('Listening in Punjabi'), findsOneWidget);
    expect(find.text("Punjabi can't be translated yet."), findsOneWidget);
    await hear(tester, finished: 'ਸਤ।');
    expect(field.text, 'ਸਤ।');
    expect(fake.engine.untouched, isTrue);
  });

  testWidgets('a sentence that fails waits in the pill, with two ways on', (
    tester,
  ) async {
    on();
    fake.engine.fails.add('आओ।');
    await show(tester);
    await tap(tester, button);
    await hear(tester, finished: 'आओ।');
    expect(field.text, '');
    expect(find.text('आओ।'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tap(tester, button);
    expect(speech.mic.on, isFalse);
    expect(find.text('आओ।'), findsOneWidget, reason: 'it is not lost');
    await tap(tester, find.text('Insert as said'));
    expect(field.text, 'आओ।');
    expect(badge, findsNothing);
  });

  testWidgets('the language is changed without losing the last '
      'sentence', (tester) async {
    on();
    fake.engine.here.add('ur');
    speech = FakeSpeech(
      here: packsFor(['hi', 'ur']),
      spoken: const [Locale('hi'), Locale('ur')],
    );
    await show(tester);
    await tap(tester, button);
    fake.engine.hold = Completer();
    await hear(tester, finished: 'मैं यहाँ');
    await tap(tester, find.text('Change'));
    await tap(tester, find.text('اردو'));
    expect(field.text, '');
    fake.engine.hold!.complete();
    fake.engine.hold = null;
    await settle(tester);
    expect(field.text, 'en:मैं यहाँ');
    expect(find.text('Urdu → English'), findsOneWidget);
    expect(speech.mic.on, isTrue);
    await hear(tester, open: 'آؤ');
    expect(
      tester.widget<Text>(find.text('آؤ')).textDirection,
      TextDirection.rtl,
    );
  });

  testWidgets('a tap that waits for the last sentence does not switch the '
      'microphone on after the message was sent', (tester) async {
    on();
    fake.engine.fails.add('आओ।');
    await show(tester);
    await tap(tester, button);
    await hear(tester, finished: 'आओ।');
    await tap(tester, button);
    field.text = 'typed';
    await settle(tester);
    await tap(tester, button);
    expect(speech.mic.on, isFalse, reason: 'a sentence still waits');
    field.clear();
    await settle(tester);
    expect(speech.mic.on, isFalse);
    expect(speech.mic.started, 1);
    await tap(tester, button);
    expect(speech.mic.on, isTrue, reason: 'this one is meant');
  });

  testWidgets('another message in the field ends it', (tester) async {
    on();
    await show(tester);
    await tap(tester, button);
    fake.engine.hold = Completer();
    await hear(tester, finished: 'आओ।');
    field.text = 'An older message';
    await show(tester, writing: 'm1');
    fake.engine.hold!.complete();
    await settle(tester);
    expect(field.text, 'An older message');
    expect(speech.mic.on, isFalse);
    expect(badge, findsNothing);
  });
}
