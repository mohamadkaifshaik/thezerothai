import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/deferred_fonts.dart';
import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/media_feature_flag.dart';
import 'package:dzeroth/features/media/domain/video_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_frame.dart';
import 'package:dzeroth/features/media/presentation/widgets/video_editor.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes/drawn_pictures.dart';
import '../support/fakes/drawn_video.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/search_field_rig.dart';

// The video editor and each of its tools.

const _tablet = ScreenLook('tablet', Size(1024, 768), Brightness.light);
const _desktop = ScreenLook('desktop', Size(1440, 900), Brightness.light);
const _portrait = ScreenLook('portrait', Size(744, 1133), Brightness.light);

const _project = VideoProject(
  range: (
    start: Duration(seconds: 4),
    end: Duration(seconds: 28),
    muted: false,
  ),
  overlay: TextLayer('Sunday loop', y: 0.24, look: TextLook.inverse),
  captions: [
    (
      start: Duration(milliseconds: 4200),
      end: Duration(milliseconds: 7800),
      text: 'Right, helmets on.',
    ),
    (
      start: Duration(seconds: 9),
      end: Duration(milliseconds: 14500),
      text: 'Two chai stops, that was the deal.',
    ),
    (
      start: Duration(milliseconds: 16100),
      end: Duration(milliseconds: 19400),
      text: 'Whose tyre was that?',
    ),
    (
      start: Duration(seconds: 21),
      end: Duration(milliseconds: 26600),
      text: 'Mine. Of course it was mine.',
    ),
  ],
  coverFrame: Duration(seconds: 12),
  labels: kAllowVideoDownload,
);

/// Decoding the strip's frames takes real time.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 400));
  }
}

Future<void> _open(
  WidgetTester tester,
  ScreenLook look, {
  String? tool,
  VideoProject project = _project,
}) async {
  useDrawnVideo();
  tester.view.physicalSize = look.size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late DrawnVideoController player;
  final onboarding = MockSearchOnboardingBloc();
  whenListen(
    onboarding,
    const Stream<OnboardingState>.empty(),
    initialState: const OnboardingState(
      enabledFeatures: {kFeatureContentDisclosure},
    ),
  );
  await tester.pumpWidget(
    BlocProvider<OnboardingBloc>.value(
      value: onboarding,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildAppTheme(brightness: look.brightness),
        home: MediaQuery(
          data: MediaQueryData(
            size: look.size,
            textScaler: TextScaler.linear(look.textScale),
          ),
          child: VideoEditorView(
            path: 'clip.mp4',
            initial: project,
            transcribe: (_, _) async => const [],
            player: (_) => player = DrawnVideoController(
              Uri.parse('https://example.invalid/clip.mp4'),
              length: const Duration(seconds: 42),
            ),
            filmstrip: (_, _, count) async => List.filled(count, drawnPicture),
            frameAt: (_, _) async => drawnPicture,
            editCover: (_, _, _) async => null,
          ),
        ),
      ),
    ),
  );
  await _settle(tester);
  if (tool != null) {
    final button = editorIsWide(look.size.width)
        ? find.widgetWithText(EditorRailButton, tool)
        : find.widgetWithText(EditorToolButton, tool);
    await tester.tap(button);
    await _settle(tester);
  }
  if (tool != 'Cover') await player.seekTo(const Duration(seconds: 12));
  await _settle(tester);
}

void main() {
  setUpAll(() async {
    await loadScreenFonts();
    startDeferredFonts();
    await deferredFontsReady();
  });

  pictureScreen(
    'video_editor',
    _open,
    looks: const [kPhoneLight, kPhoneLargeText, _portrait, _tablet, _desktop],
  );

  const looks = [kPhoneLight, _tablet, _desktop];
  void tool(
    String name,
    String label, {
    Future<void> Function(WidgetTester tester)? then,
    VideoProject project = _project,
  }) => pictureScreen('video_editor_$name', (tester, look) async {
    await _open(tester, look, tool: label, project: project);
    await then?.call(tester);
    await _settle(tester);
  }, looks: looks);

  tool('trim', 'Trim');
  tool(
    'captions',
    'Captions',
    then: (t) => t.tap(find.text('Two chai stops, that was the deal.').last),
  );
  tool(
    'captions_none',
    'Captions',
    project: VideoProject(range: _project.range),
  );
  tool('text', 'Text');
  tool('cover', 'Cover');
  tool('settings', 'Settings');
}
