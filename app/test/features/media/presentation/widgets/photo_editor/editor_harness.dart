import 'dart:typed_data';

import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_session.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_shell.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import '../../../../../support/fixtures/media_fixtures.dart';

/// A 4:3 photo (80 x 60).
final Uint8List editorTestPhoto = Uint8List.fromList(
  img.encodePng(img.Image(width: 80, height: 60)),
);

/// What the editor returned once it closed.
class EditorHarness {
  PhotoEditResult? result;
  bool closed = false;
}

/// Lets the engine finish its decodes and paints (they run outside the fake
/// clock), one stage per round.
Future<void> settleEditor(WidgetTester tester, {int rounds = 8}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

Widget _app(double scale, Widget Function(BuildContext) home) => MaterialApp(
  theme: buildAppTheme(brightness: Brightness.light),
  builder: (context, app) => MediaQuery(
    data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
    child: app!,
  ),
  home: Builder(
    builder: (context) => Scaffold(body: Center(child: home(context))),
  ),
);

void _size(WidgetTester tester, double width, double height) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Opens [showPhotoEditor] from a button and waits for the photo to decode.
Future<EditorHarness> openEditor(
  WidgetTester tester, {
  double width = 400,
  double height = 800,
  double scale = 1,
  Uint8List? source,
  bool noSource = false,
  Uint8List? preview,
  bool isGif = false,
  PhotoEdit initial = PhotoEdit.none,
  String alt = '',
  String? warning,
  ImagePickerService? picker,
  Future<void> Function(PhotoEdit)? onSaveToGallery,
}) async {
  final harness = EditorHarness();
  _size(tester, width, height);
  await tester.pumpWidget(
    _app(
      scale,
      (context) => TextButton(
        onPressed: () async {
          harness.result = await showPhotoEditor(
            context,
            source: noSource ? null : source ?? editorTestPhoto,
            preview: preview ?? editorTestPhoto,
            initialEdit: initial,
            initialAlt: alt,
            isGif: isGif,
            warning: warning,
            picker: picker ?? FakeImagePicker(),
            onSaveToGallery: onSaveToGallery,
          );
          harness.closed = true;
        },
        child: const Text('open'),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await settleEditor(tester);
  return harness;
}

/// Pushes an [EditorShell] over [session] (loaded by the caller), so a test
/// can change the session directly.
Future<EditorHarness> openShell(
  WidgetTester tester,
  EditorSession session, {
  double width = 400,
  double height = 800,
}) async {
  final harness = EditorHarness();
  _size(tester, width, height);
  await tester.pumpWidget(
    _app(
      1,
      (context) => TextButton(
        onPressed: () async {
          harness.result = await Navigator.of(context).push(
            MaterialPageRoute<PhotoEditResult>(
              builder: (_) =>
                  EditorShell(session: session, picker: FakeImagePicker()),
            ),
          );
          harness.closed = true;
        },
        child: const Text('open'),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return harness;
}

/// Taps [label] and lets the editor finish (Next flattens off the clock).
Future<void> tapAndSettle(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await settleEditor(tester);
}

/// Opens a tool from the main screen by its name (the grid scrolls on a
/// small phone).
Future<void> openTool(WidgetTester tester, String label) async {
  final tool = find.widgetWithText(EditorToolButton, label);
  await tester.ensureVisible(tool);
  await tester.pumpAndSettle();
  await tester.tap(tool);
  await tester.pumpAndSettle();
}

/// Whether the pill named [label] can be pressed.
bool pillEnabled(WidgetTester tester, String label) =>
    tester
        .widget<AppPillButton>(find.widgetWithText(AppPillButton, label))
        .onPressed !=
    null;
