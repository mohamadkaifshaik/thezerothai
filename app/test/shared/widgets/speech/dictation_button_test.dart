import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/speech/mic_samples.dart';
import 'package:dzeroth/core/speech/speech_service.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/shared/widgets/speech/dictation_button.dart';
import 'package:dzeroth/shared/widgets/speech/speech_copy.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fakes/fake_speech.dart';
import '../../../support/fakes/scheduled_flags.dart';

void main() {
  late FakeSpeech speech;
  late TextEditingController field;

  setUp(() {
    speech = FakeSpeech(here: packsFor(['en']));
    field = TextEditingController();
  });

  Future<void> show(
    WidgetTester tester, {
    Set<String> flags = const {kFeatureLocalDictation},
  }) async {
    await tester.pumpWidget(
      RepositoryProvider<SpeechService>.value(
        value: speech.service,
        child: BlocProvider<OnboardingBloc>.value(
          value: onboardingWithFlags(flags),
          child: MaterialApp(
            theme: buildAppTheme(brightness: Brightness.light),
            home: Scaffold(
              body: Row(
                children: [
                  Expanded(child: TextField(controller: field)),
                  DictationButton(controller: field),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final button = find.byKey(DictationButton.buttonKey);

  testWidgets('a tap listens in the first language and says so, another tap '
      'stops', (tester) async {
    await show(tester);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Listening in English'), findsOneWidget);
    speech.engine.live!.add((finished: wordsOf('Hello there'), open: ''));
    await tester.pump();
    expect(field.text, 'Hello there');
    expect(
      tester.getSemantics(button),
      isSemantics(isToggled: true, tooltip: SpeechCopy.stopDictating),
    );
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(speech.mic.on, isFalse);
    expect(field.text, 'Hello there');
  });

  testWidgets('the first time, the pack is asked for and downloaded in the '
      'sheet, then it listens', (tester) async {
    speech.packs.kept.clear();
    await show(tester);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(speech.mic.started, 0);
    await tester.tap(find.text('Hindi'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Download '));
    await tester.pumpAndSettle();
    expect(find.text('Listening in Hindi'), findsOneWidget);
    expect((await speech.service.spoken.read()).first.code, 'hi');
    speech.engine.live!.add((finished: wordsOf('नमस्ते'), open: ''));
    await tester.pump();
    expect(field.text, 'नमस्ते');
  });

  testWidgets('another language is chosen from the message that names it', (
    tester,
  ) async {
    speech = FakeSpeech(here: packsFor(['en', 'hi']));
    await show(tester);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('हिन्दी'));
    await tester.pumpAndSettle();
    expect([for (final l in speech.engine.followed) l.code], ['en', 'hi']);
    expect(find.text('Listening in Hindi'), findsOneWidget);
  });

  testWidgets('a refused microphone is explained', (tester) async {
    speech.mic.answer = MicStart.denied;
    await show(tester);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(SpeechCopy.micDenied), findsOneWidget);
  });

  testWidgets('no button without the flag, or where the engine cannot keep up '
      '(a browser)', (tester) async {
    await show(tester, flags: const {kFeatureLocalVoiceTranscribe});
    expect(button, findsNothing);
    speech.engine.canFollow = false;
    await show(tester);
    expect(button, findsNothing);
  });
}
