import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/core/speech/speech_engine.dart';
import 'package:dzeroth/core/speech/speech_flow.dart';
import 'package:dzeroth/core/speech/speech_languages.dart';
import 'package:dzeroth/core/speech/speech_pack_store.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/shared/widgets/speech/speech_flow_view.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fakes/fake_speech.dart';

SpeechLanguage _l(String code) => speechLanguageOf(code)!;

void main() {
  late FakeSpeech speech;
  late FakeSpeechMemory memory;
  late SpeechFlow flow;

  Future<void> open(
    WidgetTester tester, {
    List<String>? here = const ['hi', 'pa', 'en'],
    bool onMobileData = false,
    double width = 390,
    double textScale = 1,
    ThemeData? theme,
  }) async {
    tester.view.physicalSize = Size(width, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    speech = FakeSpeech(here: here == null ? const [] : packsFor(here));
    memory = FakeSpeechMemory();
    flow = SpeechFlow(
      speech.service,
      sound: (_) => speech.audio.ofBytes(Uint8List(1), 'audio/aac'),
      memory: memory,
    );
    addTearDown(flow.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: theme ?? appLightTheme,
        builder: (context, child) => MediaQuery.withClampedTextScaling(
          minScaleFactor: textScale,
          maxScaleFactor: textScale,
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 240,
              child: SpeechFlowView(
                flow: flow,
                speech: speech.service,
                color: Colors.black,
                onMobileData: onMobileData,
                done: (context, done) => Text(speechText(done.words)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  const unsure = (
    speechMs: 4000,
    guesses: [
      (detectorCode: 'hi', confidence: 0.42),
      (detectorCode: 'pa', confidence: 0.26),
    ],
  );

  testWidgets('one tap, and the words are there', (tester) async {
    await open(tester);
    await tester.tap(find.text('Transcribe'));
    await tester.pumpAndSettle();
    expect(find.text('नमस्ते आशा'), findsOneWidget);
    expect(find.text('Transcribe'), findsNothing);
  });

  testWidgets('it says how far it is, and can be stopped', (tester) async {
    await open(tester);
    speech.engine.hold = Completer();
    await tester.tap(find.text('Transcribe'));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Transcribing… 40%'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    expect(find.text('Transcribe'), findsOneWidget);
    speech.engine.hold!.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('the first time: what it is, one language, one download with its '
      'size', (tester) async {
    await open(tester, here: null);
    await tester.tap(find.text('Transcribe'));
    await tester.pumpAndSettle();
    expect(find.text('Turn speech into text'), findsOneWidget);
    expect(find.textContaining('stay on it'), findsOneWidget);
    expect(find.text('Download 40 MB'), findsOneWidget, reason: 'English');
    await tester.tap(find.text('Hindi'));
    await tester.pumpAndSettle();
    expect(speech.packs.asked, isEmpty, reason: 'nothing before the button');
    await tester.tap(find.text('Download 38 MB'));
    await tester.pumpAndSettle();
    expect(speech.packs.asked, ['vad', 'lid', 'par', 'hi-mr-ur']);
    expect(find.text('नमस्ते आशा'), findsOneWidget);
  });

  testWidgets('closing the setup downloads nothing', (tester) async {
    await open(tester, here: null);
    await tester.tap(find.text('Transcribe'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(speech.packs.asked, isEmpty);
    expect(find.text('Transcribe'), findsOneWidget);
  });

  testWidgets('not sure: the likely languages, and all the others', (
    tester,
  ) async {
    await open(tester);
    speech.engine.heard = unsure;
    await tester.tap(find.text('Transcribe'));
    await tester.pumpAndSettle();
    expect(find.text('Which language is this?'), findsOneWidget);
    for (final name in ['English', 'Hindi', 'Punjabi', 'More']) {
      expect(find.text(name), findsOneWidget);
    }
    await tester.tap(find.text('Punjabi'));
    await tester.pumpAndSettle();
    expect(speech.engine.transcribed.single.code, 'pa');
  });

  testWidgets('any language can be found by its own name', (tester) async {
    await open(tester);
    speech.engine.heard = unsure;
    await tester.tap(find.text('Transcribe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.text('বাংলা'), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'தமி');
    await tester.pumpAndSettle();
    expect(find.text('বাংলা'), findsNothing);
    await tester.tap(find.text('தமிழ்'));
    await tester.pumpAndSettle();
    expect(find.text('Tamil needs a 39 MB download.'), findsOneWidget);
    expect(memory.kept!.code, 'ta');
  });

  testWidgets('a language that is not here: its size first, and the mobile '
      'data', (tester) async {
    await open(tester, here: const ['en'], onMobileData: true);
    await tester.tap(find.text('Transcribe'));
    await tester.pumpAndSettle();
    expect(find.text('Hindi needs a 32 MB download.'), findsOneWidget);
    expect(find.text("You're on mobile data."), findsOneWidget);
    expect(speech.packs.asked, isEmpty);
    speech.packs.hold = Completer();
    await tester.tap(find.text('Download'));
    await tester.pump();
    await tester.pump();
    expect(find.text('Downloading Hindi… 50%'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Transcribe'), findsOneWidget);
  });

  testWidgets('what went wrong, and again', (tester) async {
    await open(tester, here: const ['en']);
    speech.packs.problem = SpeechPackProblem.noSpace;
    await tester.tap(find.text('Transcribe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    expect(find.text('Not enough space on this device.'), findsOneWidget);
    speech.packs.problem = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('नमस्ते आशा'), findsOneWidget);
  });

  testWidgets('no speech, and a language nobody can write', (tester) async {
    await open(tester);
    speech.engine.heard = (speechMs: 0, guesses: const []);
    await tester.tap(find.text('Transcribe'));
    await tester.pumpAndSettle();
    expect(find.text('No speech found.'), findsOneWidget);
    speech.engine.heard = (
      speechMs: 4000,
      guesses: const [(detectorCode: 'ne', confidence: 0.9)],
    );
    unawaited(flow.start());
    await tester.pumpAndSettle();
    expect(find.text("Nepali isn't supported yet."), findsOneWidget);
    await tester.tap(find.text('Another language'));
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsOneWidget);
  });

  testWidgets('what is gone shows nothing at all', (tester) async {
    await open(tester);
    memory.stillThere = false;
    await tester.tap(find.text('Transcribe'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(SpeechFlowView)).height, 0);
  });

  testWidgets('the state is announced, and every action is large enough', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester);
    speech.engine.heard = unsure;
    await tester.tap(find.text('Transcribe'));
    await tester.pumpAndSettle();
    expect(
      tester.getSemantics(find.text('Which language is this?')),
      isSemantics(isLiveRegion: true),
    );
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('it fits a narrow bubble at twice the text size', (tester) async {
    await open(tester, here: const ['en'], onMobileData: true, textScale: 2);
    for (final heard in [unsure, speech.engine.heard]) {
      speech.engine.heard = heard;
      unawaited(flow.start());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  test('the languages of the setup start with the ones of the device', () {
    expect(_l('hi').ownName, 'हिन्दी');
  });
}
