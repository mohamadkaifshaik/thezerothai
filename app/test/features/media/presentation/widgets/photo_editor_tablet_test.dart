import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/domain/photo_look.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_canvas.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_frame.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/dz_finders.dart';
import '../../../../support/fixtures/media_fixtures.dart';
import '../../../../support/rigs/tablet_modal_harness.dart';
import 'photo_editor/editor_harness.dart';

/// The photo editor on the tablet and desktop layouts: the whole window, the
/// tools at the photo's start and the settings at its end.
void main() {
  Future<EditorHarness> open(
    WidgetTester tester, {
    double width = 1440,
    double height = 900,
    double textScale = 1,
    PhotoEdit initial = PhotoEdit.none,
    String alt = '',
    bool isGif = false,
    Future<void> Function(PhotoEdit)? onSaveToGallery,
  }) async {
    final h = EditorHarness();
    await pumpTabletModalHost(
      tester,
      width: width,
      height: height,
      textScale: textScale,
      trigger: (context) => TextButton(
        onPressed: () async {
          h.result = await showPhotoEditor(
            context,
            source: editorTestPhoto,
            preview: editorTestPhoto,
            initialEdit: initial,
            initialAlt: alt,
            isGif: isGif,
            picker: FakeImagePicker(),
            onSaveToGallery: onSaveToGallery,
          );
          h.closed = true;
        },
        child: const Text('open'),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await settleEditor(tester);
    return h;
  }

  Finder rail(String label) => find.widgetWithText(EditorRailButton, label);
  bool usable(WidgetTester tester, String label) =>
      tester.widget<EditorRailButton>(rail(label)).tool.onPressed != null;
  Rect photo(WidgetTester tester) =>
      tester.getRect(find.byKey(kEditorPhotoKey));
  PhotoEdit shown(WidgetTester tester) =>
      tester.widget<EditorCanvas>(find.byType(EditorCanvas)).edit!;
  Future<void> tool(WidgetTester tester, String label) async {
    await tester.tap(rail(label));
    await settleEditor(tester);
  }

  for (final (w, h, scale) in [
    (1024.0, 768.0, 1.0),
    (1440.0, 900.0, 1.0),
    (1440.0, 900.0, 2.0),
    (840.0, 390.0, 1.0),
  ]) {
    testWidgets('${w.toInt()} x ${h.toInt()}, ${scale}x text: the whole '
        'window, tools, photo, settings', (tester) async {
      final harness = await open(tester, width: w, height: h, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(find.byType(BottomSheet), findsNothing);
      expect(
        tester.getRect(find.byType(PhotoEditorView)),
        Rect.fromLTWH(0, 0, w, h),
      );
      final tools = tester.getRect(rail('Crop'));
      final settings = tester.getRect(find.text('This photo'));
      expect(tools.right, lessThan(photo(tester).left));
      expect(photo(tester).right, lessThan(settings.left));
      expect(find.byType(EditorRailButton), findsNWidgets(10));
      await tapAndSettle(tester, 'Next');
      expect(harness.closed, isTrue);
      expect(harness.result!.edit, PhotoEdit.none);
    });
  }

  for (final (w, h, scale) in [
    (834.0, 1194.0, 1.0),
    (834.0, 1194.0, 2.0),
    (600.0, 800.0, 2.0),
  ]) {
    testWidgets('${w.toInt()} x ${h.toInt()}, ${scale}x text: the whole '
        'window, the tools under the photo', (tester) async {
      await open(tester, width: w, height: h, textScale: scale);
      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(find.byType(PhotoEditorView)),
        Rect.fromLTWH(0, 0, w, h),
      );
      expect(find.byType(EditorToolButton), findsNWidgets(10));
      expect(
        tester.getRect(find.widgetWithText(EditorToolButton, 'Crop')).top,
        greaterThanOrEqualTo(photo(tester).bottom),
      );
    });
  }

  testWidgets('the description is in view: typing it is enough', (
    tester,
  ) async {
    final h = await open(tester, alt: 'a cat');
    expect(find.text('5 / 1000'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'a dog');
    await tester.pump();
    await tapAndSettle(tester, 'Next');
    expect(h.result!.altText, 'a dog');
  });

  testWidgets('a description over the limit turns Next off', (tester) async {
    final h = await open(tester);
    await tester.enterText(find.byType(TextField), 'a' * 1001);
    await tester.pump();
    await tapAndSettle(tester, 'Next');
    expect(h.closed, isFalse);
    await tester.enterText(find.byType(TextField), 'a' * 1000);
    await tester.pump();
    await tapAndSettle(tester, 'Next');
    expect(h.result!.altText, hasLength(1000));
  });

  testWidgets('an open tool: the others stay beside it and Next waits', (
    tester,
  ) async {
    final h = await open(tester);
    await tool(tester, 'Crop');
    expect(tester.widget<EditorRailButton>(rail('Crop')).tool.selected, isTrue);
    expect(find.byType(EditorRailButton), findsNWidgets(10));
    expect(pillEnabled(tester, 'Next'), isFalse);
    await tester.tap(find.text('Square'));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, 'Cancel');
    expect(find.text('This photo'), findsOneWidget);
    await tapAndSettle(tester, 'Next');
    expect(h.result!.edit.hasCrop, isFalse);
  });

  testWidgets('choosing another tool keeps the open one\'s changes', (
    tester,
  ) async {
    final h = await open(tester);
    await tool(tester, 'Crop');
    await tester.tap(find.text('Square'));
    await tester.pumpAndSettle();
    await tool(tester, 'Filters');
    await tester.tap(find.text('Warm'));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, 'Done');
    await tapAndSettle(tester, 'Next');
    expect(h.result!.edit.hasCrop, isTrue);
    expect(h.result!.edit.filter, PhotoFilter.warm);
  });

  testWidgets('Save to gallery in a tool saves its changes too', (
    tester,
  ) async {
    final saved = <PhotoEdit>[];
    await open(tester, onSaveToGallery: (edit) async => saved.add(edit));
    await tool(tester, 'Enhance');
    await tester.tap(find.byType(SettingsSwitch));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, 'Save to gallery');
    expect(saved.single.enhance, isTrue);
    expect(find.text('Saved to gallery.'), findsOneWidget);
    expect(find.text('This photo'), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    await tool(tester, 'Collage');
    expect(pillEnabled(tester, 'Save to gallery'), isFalse);
  });

  testWidgets('Blur right after Draw starts as Blur', (tester) async {
    final h = await open(tester);
    await tool(tester, 'Draw');
    await tester.dragFrom(photo(tester).center, const Offset(60, 20));
    await tester.pumpAndSettle();
    await tool(tester, 'Blur');
    expect(find.text('Eraser'), findsNothing);
    await tester.dragFrom(photo(tester).center, const Offset(-60, 20));
    await tester.pumpAndSettle();
    await tapAndSettle(tester, 'Done');
    await tapAndSettle(tester, 'Next');
    final layers = h.result!.edit.layers;
    expect(layers.whereType<StrokeLayer>(), hasLength(1));
    expect(
      layers.whereType<PixelateStroke>().single.width,
      0.06,
      reason: 'not Draw\'s size',
    );
  });

  testWidgets('a collage with an empty cell keeps the other tools off, and '
      'closing asks', (tester) async {
    final h = await open(tester);
    await tool(tester, 'Collage');
    expect(find.text('Add 1 more photo to finish.'), findsOneWidget);
    expect(usable(tester, 'Crop'), isFalse);
    expect(pillEnabled(tester, 'Done'), isFalse);
    await tester.tap(findDz(DzIcons.close));
    await tester.pumpAndSettle();
    expect(find.text('Discard edits?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(h.closed, isTrue);
    expect(h.result, isNull);
  });

  testWidgets('✕ in a tool asks about its changes too', (tester) async {
    final h = await open(tester);
    await tool(tester, 'Enhance');
    await tester.tap(find.byType(SettingsSwitch));
    await tester.pumpAndSettle();
    await tester.tap(findDz(DzIcons.close));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep editing'));
    await settleEditor(tester);
    expect(h.closed, isFalse);
    await tapAndSettle(tester, 'Next');
    expect(h.result!.edit.enhance, isTrue);
  });

  testWidgets('all 15 filters are in view, three across', (tester) async {
    await open(tester);
    await tool(tester, 'Filters');
    final tops = <double>{};
    for (final filter in PhotoFilter.values) {
      final at = tester.getRect(find.text(filter.label));
      expect(at.bottom, lessThan(900), reason: filter.label);
      tops.add(at.top);
    }
    expect(tops, hasLength(5));
  });

  testWidgets('the mouse wheel over a text resizes it, once in the end', (
    tester,
  ) async {
    final h = await open(
      tester,
      initial: const PhotoEdit(layers: [TextLayer('Hi')]),
    );
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    final at = photo(tester).center;
    await tester.sendEventToBinding(mouse.hover(at));
    for (var i = 0; i < 4; i++) {
      await tester.sendEventToBinding(mouse.scroll(const Offset(0, -20)));
      await tester.pump(const Duration(milliseconds: 40));
    }
    expect(find.byType(TrashTarget), findsNothing);
    await tester.pump(const Duration(milliseconds: 400));
    await settleEditor(tester);
    await tapAndSettle(tester, 'Next');
    final layer = h.result!.edit.layers.single as TextLayer;
    expect(layer.scale, moreOrLessEquals(1.2155, epsilon: 0.001));
    expect((layer.x, layer.y), (0.5, 0.5));
  });

  testWidgets('the wheel beside every item does nothing', (tester) async {
    final h = await open(
      tester,
      initial: const PhotoEdit(layers: [TextLayer('Hi', y: 0.2)]),
    );
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(photo(tester).center));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -20)));
    await tester.pump(const Duration(milliseconds: 400));
    await settleEditor(tester);
    await tapAndSettle(tester, 'Next');
    expect((h.result!.edit.layers.single as TextLayer).scale, 1);
  });

  testWidgets('a GIF has its description beside it', (tester) async {
    final h = await open(tester, isGif: true);
    expect(find.byType(EditorRailButton), findsNothing);
    expect(find.text('Description'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'a dancing cat');
    await tester.pump();
    await tapAndSettle(tester, 'Done');
    expect(h.result!.altText, 'a dancing cat');
  });

  testWidgets('Esc cancels a tool, then closes the editor', (tester) async {
    final h = await open(tester);
    await tool(tester, 'Enhance');
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await settleEditor(tester);
    expect(find.text('This photo'), findsOneWidget);
    expect(h.closed, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(h.closed, isTrue);
    expect(h.result, isNull);
  });

  testWidgets('system back in a tool drops its changes only', (tester) async {
    final h = await open(tester);
    await tool(tester, 'Redact');
    await tester.dragFrom(photo(tester).center, const Offset(80, 60));
    await tester.pumpAndSettle();
    expect(shown(tester).layers, hasLength(1));
    await tester.binding.handlePopRoute();
    await settleEditor(tester);
    expect(h.closed, isFalse);
    await tapAndSettle(tester, 'Next');
    expect(h.result!.edit.layers, isEmpty);
  });
}
