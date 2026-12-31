import 'dart:async';

import 'package:dzeroth/core/feature_flags/speech_feature_flags.dart';
import 'package:dzeroth/core/speech/speech_service.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/video_editor.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fakes/fake_speech.dart';
import '../../support/fakes/fake_video_controller.dart';
import '../../support/fakes/scheduled_flags.dart';

/// The captions of a post's video, made on this device.
void main() {
  late FakeSpeech speech;
  late List<String> sent;
  VideoProject? result;

  setUp(() {
    speech = FakeSpeech(here: packsFor(['en', 'hi']));
    sent = [];
    result = null;
  });

  Future<void> open(
    WidgetTester tester, {
    Set<String> flags = const {kFeatureLocalVideoCaptions},
  }) async {
    tester.view
      ..physicalSize = const Size(400, 860)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepositoryProvider<SpeechService>.value(
        value: speech.service,
        child: BlocProvider<OnboardingBloc>.value(
          value: onboardingWithFlags(flags),
          child: MaterialApp(
            theme: buildAppTheme(brightness: Brightness.light),
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () async => result = await showVideoEditor(
                    context,
                    'clip.mp4',
                    const VideoProject(
                      range: (
                        start: Duration(seconds: 2),
                        end: Duration(seconds: 8),
                        muted: false,
                      ),
                    ),
                    transcribe: (_, language) async {
                      sent.add(language);
                      return const [];
                    },
                    player: (_) => FakeVideoController(
                      Uri.parse('https://example.invalid/clip.mp4'),
                      length: const Duration(seconds: 10),
                    ),
                    filmstrip: (_, _, _) async => const <Uint8List>[],
                    frameAt: (_, _) async => Uint8List(4),
                    editCover: (_, _, _) async => null,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Captions'));
    await tester.pumpAndSettle();
  }

  testWidgets('what is said in the part that is kept becomes captions, and '
      'nothing is sent', (tester) async {
    speech.engine.says = 'See you at six';
    await open(tester);
    expect(find.text('English'), findsOneWidget);
    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    expect(speech.audio.sources, [
      ('clip.mp4', const Duration(seconds: 2), const Duration(seconds: 6)),
    ]);
    expect(find.text('1 caption'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    final cue = result!.captions.single;
    expect(cue.text, 'See you at six');
    expect(cue.start, const Duration(seconds: 2));
    expect(sent, isEmpty);
  });

  testWidgets('every language can be chosen; one that is not here is asked '
      'for with its size', (tester) async {
    speech.engine.says = 'வணக்கம்';
    await open(tester);
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'tamil');
    await tester.pumpAndSettle();
    await tester.tap(find.text('தமிழ்'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    expect(find.text('Tamil needs a 39 MB download.'), findsOneWidget);
    expect(speech.packs.asked, isEmpty);
    await tester.tap(find.text('Download'));
    await tester.pumpAndSettle();
    expect(find.text('வணக்கம்'), findsWidgets);
    expect(sent, isEmpty);
  });

  testWidgets('a failure is said, can be tried again, and is never taken to '
      'the server', (tester) async {
    speech.engine.fails = true;
    await open(tester);
    await tester.tap(find.text('Generate'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't transcribe it. Try again."), findsOneWidget);
    expect(find.text('Import file'), findsOneWidget);
    speech.engine.fails = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('1 caption'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('leaving the tool stops the work', (tester) async {
    speech.engine.hold = Completer();
    await open(tester);
    await tester.tap(find.text('Generate'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('Transcribing'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Cancel').first);
    await tester.pumpAndSettle();
    speech.engine.hold!.complete();
    await tester.pumpAndSettle();
    expect(speech.engine.stopped, 1);
  });

  testWidgets('when it cannot be told whether the device can, nothing goes to '
      'the server: it is asked again', (tester) async {
    speech.engine.unclear = true;
    await open(tester);
    expect(find.text('English (US)'), findsNothing);
    expect(find.text('Generate'), findsNothing);
    expect(find.text('Import file'), findsOneWidget);
    expect(
      find.text("Couldn't get ready. Check your connection and try again."),
      findsOneWidget,
    );
    speech.engine.unclear = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('English'), findsOneWidget);
    expect(find.text('Generate'), findsOneWidget);
    expect(sent, isEmpty);
  });

  testWidgets('without the flag, and where the device cannot, the server makes '
      'them as before', (tester) async {
    await open(tester, flags: const {});
    expect(find.text('English (US)'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    speech.engine.isSupported = false;
    await open(tester);
    expect(find.text('English (US)'), findsOneWidget);
    expect(speech.audio.sources, isEmpty);
  });
}
