import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/deferred_fonts.dart';
import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_canvas.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_frame.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes/drawn_pictures.dart';
import '../support/fixtures/media_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';

// The photo editor and each of its tools.

const _tablet = ScreenLook('tablet', Size(1024, 768), Brightness.light);
const _desktop = ScreenLook('desktop', Size(1440, 900), Brightness.light);
const _portrait = ScreenLook('portrait', Size(744, 1133), Brightness.light);

/// Decoding the photo takes real time, one stage per round.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 400));
  }
}

const _text = TextLayer(
  'Rummy, 7 pm',
  font: TextFont.strong,
  look: TextLook.inverse,
  size: 0.09,
  y: 0.78,
);

Future<void> _open(
  WidgetTester tester,
  ScreenLook look, {
  String? tool,
  PhotoEdit initial = const PhotoEdit(layers: [_text]),
}) async {
  tester.view.physicalSize = look.size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(brightness: look.brightness),
      home: MediaQuery(
        data: MediaQueryData(
          size: look.size,
          textScaler: TextScaler.linear(look.textScale),
        ),
        child: PhotoEditorView(
          source: drawnPicture,
          initialEdit: initial,
          initialAlt: 'A sunset over the river, with a teal shore.',
          picker: FakeImagePicker(),
          onSaveToGallery: (_) async {},
        ),
      ),
    ),
  );
  await _settle(tester);
  if (tool == null) return;
  final button = editorIsWide(look.size.width)
      ? find.widgetWithText(EditorRailButton, tool)
      : find.widgetWithText(EditorToolButton, tool);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await _settle(tester);
}

void main() {
  setUpAll(() async {
    await loadScreenFonts();
    startDeferredFonts();
    await deferredFontsReady();
  });

  pictureScreen(
    'photo_editor',
    _open,
    looks: const [kPhoneLight, kPhoneLargeText, _portrait, _tablet, _desktop],
  );

  const looks = [kPhoneLight, _tablet, _desktop];
  void tool(
    String name,
    String label, {
    Future<void> Function(WidgetTester tester)? then,
    PhotoEdit initial = PhotoEdit.none,
  }) => pictureScreen('photo_editor_$name', (tester, look) async {
    await _open(tester, look, tool: label, initial: initial);
    await then?.call(tester);
    await _settle(tester);
  }, looks: looks);

  Future<void> drag(WidgetTester tester, Offset from, Offset by) async {
    final photo = tester.getRect(find.byKey(kEditorPhotoKey));
    Offset at(Offset share) =>
        Offset(share.dx * photo.width, share.dy * photo.height);
    await tester.dragFrom(photo.topLeft + at(from), at(by));
  }

  tool('crop', 'Crop', then: (t) => t.tap(find.text('Square')));
  tool(
    'text',
    'Text',
    then: (t) => t.enterText(find.byType(EditableText), 'Rummy, 7 pm'),
  );
  tool(
    'draw',
    'Draw',
    then: (t) => drag(t, const Offset(0.2, 0.3), const Offset(0.5, 0.1)),
  );
  tool(
    'blur',
    'Blur',
    then: (t) => drag(t, const Offset(0.5, 0.35), const Offset(0.4, 0.1)),
  );
  tool(
    'redact',
    'Redact',
    then: (t) => drag(t, const Offset(0.2, 0.4), const Offset(0.4, 0.3)),
  );
  tool('enhance', 'Enhance', then: (t) => t.tap(find.byType(SettingsSwitch)));
  tool('filters', 'Filters', then: (t) => t.tap(find.text('Warm')));
  tool('alt', 'Alt text');
  tool('collage', 'Collage');
}
