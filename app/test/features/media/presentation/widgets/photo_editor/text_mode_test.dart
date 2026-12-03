import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_canvas.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_session.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/text_mode.dart';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart'
    show EmojiPicker;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'editor_harness.dart';

/// X's Text mode and the movable items on the main screen, on the 80 x 60
/// test photo.
void main() {
  Future<EditorHarness> openText(
    WidgetTester tester, {
    double width = 400,
    double height = 800,
  }) async {
    final h = await openEditor(tester, width: width, height: height);
    await tapAndSettle(tester, 'Text');
    expect(find.byType(TextMode), findsOneWidget);
    return h;
  }

  Finder field() => find.byType(TextField);

  /// The text being edited, read back from the field.
  String typed(WidgetTester tester) =>
      tester.widget<TextField>(field()).controller!.text;

  Future<void> tapLabel(WidgetTester tester, String label) async {
    await tester.tap(find.bySemanticsLabel(label));
    await tester.pumpAndSettle();
  }

  Future<PhotoEdit> doneAndNext(WidgetTester tester, EditorHarness h) async {
    await tapAndSettle(tester, 'Done');
    expect(find.text('Edit image'), findsOneWidget);
    await tapAndSettle(tester, 'Next');
    expect(h.closed, isTrue);
    return h.result!.edit;
  }

  TextLayer onlyText(PhotoEdit edit) {
    expect(edit.layers, hasLength(1));
    return edit.layers.single as TextLayer;
  }

  /// The photo's centre: the canvas centres it, and the test photo is not
  /// cropped.
  Offset photoCentre(WidgetTester tester) =>
      tester.getCenter(find.byType(EditorCanvas));

  testWidgets('typed text becomes a centred layer with X\'s defaults', (
    tester,
  ) async {
    final h = await openText(tester);
    expect(find.text('Text'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    // X has no ✕ in Text mode.
    expect(find.byIcon(Icons.close), findsNothing);
    await tester.enterText(field(), 'Hello');
    await tester.pump();
    final layer = onlyText(await doneAndNext(tester, h));
    expect(
      layer,
      const TextLayer(
        'Hello',
        font: TextFont.basic,
        color: 0xffffffff,
        look: TextLook.filled,
        size: 0.08,
        x: 0.5,
        y: 0.5,
      ),
    );
    expect(h.result!.edit.markup, isNotNull);
  });

  testWidgets('Text style cycles filled, plain, inverse, filled', (
    tester,
  ) async {
    final h = await openText(tester);
    final semantics = tester.ensureSemantics();
    await tester.enterText(field(), 'Hi');
    TextLook look() =>
        tester.state<TextModeState>(find.byType(TextMode)).layer.look;
    expect(look(), TextLook.filled);
    await tapLabel(tester, 'Text style');
    expect(look(), TextLook.plain);
    await tapLabel(tester, 'Text style');
    expect(look(), TextLook.inverse);
    await tapLabel(tester, 'Text style');
    expect(look(), TextLook.filled);
    expect(onlyText(await doneAndNext(tester, h)).look, TextLook.filled);
    semantics.dispose();
  });

  testWidgets('Text colour shows the 11 named swatches; Green sets it', (
    tester,
  ) async {
    final h = await openText(tester);
    final semantics = tester.ensureSemantics();
    await tester.enterText(field(), 'Hi');
    await tapLabel(tester, 'Text colour');
    for (final colour in kEditorPalette) {
      expect(find.bySemanticsLabel(colour.name), findsOneWidget);
    }
    await tapLabel(tester, 'Green');
    expect(onlyText(await doneAndNext(tester, h)).color, 0xff34c759);
    semantics.dispose();
  });

  testWidgets('the font chips show Aa; Poster sets the font', (tester) async {
    final h = await openText(tester);
    final semantics = tester.ensureSemantics();
    expect(find.text('Aa'), findsNWidgets(4));
    for (final font in TextFont.values) {
      expect(find.bySemanticsLabel(font.label), findsOneWidget);
    }
    await tester.enterText(field(), 'Hi');
    await tapLabel(tester, 'Poster');
    expect(onlyText(await doneAndNext(tester, h)).font, TextFont.poster);
    semantics.dispose();
  });

  testWidgets(
    'Emoji swaps the keyboard for the panel, inserting at the caret',
    (tester) async {
      final h = await openText(tester);
      final semantics = tester.ensureSemantics();
      bool focused() => tester
          .state<EditableTextState>(find.byType(EditableText))
          .widget
          .focusNode
          .hasFocus;
      await tester.enterText(field(), 'Hi');
      // The caret between H and i.
      tester.widget<TextField>(field()).controller!.selection =
          const TextSelection.collapsed(offset: 1);
      await tester.pump();
      await tapLabel(tester, 'Emoji');
      await settleEditor(tester);
      expect(find.byType(EmojiPicker), findsOneWidget);
      // Unfocused, so no keyboard on any platform.
      expect(focused(), isFalse);
      await tester.tap(find.text('😀').first);
      await tester.pumpAndSettle();
      expect(typed(tester), 'H😀i');
      await tester.tap(find.text('😃').first);
      await tester.pumpAndSettle();
      expect(typed(tester), 'H😀😃i');
      // A tap on the field brings the keyboard back.
      await tester.tap(field());
      await tester.pumpAndSettle();
      expect(find.byType(EmojiPicker), findsNothing);
      expect(focused(), isTrue);
      expect(onlyText(await doneAndNext(tester, h)).text, 'H😀😃i');
      semantics.dispose();
    },
  );

  testWidgets('Done with empty text adds nothing', (tester) async {
    final h = await openText(tester);
    await tester.enterText(field(), '   ');
    expect(await doneAndNext(tester, h), PhotoEdit.none);
  });

  testWidgets('tapping a text on the main screen edits it', (tester) async {
    final h = await openEditor(
      tester,
      initial: const PhotoEdit(layers: [TextLayer('Hi')]),
    );
    await tester.tapAt(photoCentre(tester));
    await tester.pumpAndSettle();
    expect(find.byType(TextMode), findsOneWidget);
    expect(typed(tester), 'Hi');
    await tester.enterText(field(), 'Hey');
    expect(onlyText(await doneAndNext(tester, h)).text, 'Hey');
  });

  testWidgets('editing a text keeps its collage cell', (tester) async {
    final h = await openEditor(
      tester,
      initial: const PhotoEdit(layers: [TextLayer('Hi', cell: 2)]),
    );
    await tester.tapAt(photoCentre(tester));
    await tester.pumpAndSettle();
    await tester.enterText(field(), 'Hey');
    final semantics = tester.ensureSemantics();
    await tapLabel(tester, 'Text style');
    semantics.dispose();
    final layer = onlyText(await doneAndNext(tester, h));
    expect(layer.text, 'Hey');
    expect(layer.look, TextLook.plain);
    expect(layer.cell, 2);
  });

  testWidgets('emptying an edited text removes it', (tester) async {
    final h = await openEditor(
      tester,
      initial: const PhotoEdit(layers: [TextLayer('Hi')]),
    );
    await tester.tapAt(photoCentre(tester));
    await tester.pumpAndSettle();
    await tester.enterText(field(), '');
    final edit = await doneAndNext(tester, h);
    expect(edit.layers, isEmpty);
    expect(edit.markup, isNull);
  });

  testWidgets('a tap on empty canvas does nothing', (tester) async {
    await openEditor(
      tester,
      initial: const PhotoEdit(layers: [TextLayer('Hi', y: 0.2)]),
    );
    await tester.tapAt(photoCentre(tester));
    await tester.pumpAndSettle();
    expect(find.byType(TextMode), findsNothing);
    expect(find.text('Edit image'), findsOneWidget);
  });

  testWidgets('a text cut by the crop is hit only inside the crop', (
    tester,
  ) async {
    // The top half shows; the text sits on its bottom edge, half cut off.
    await openEditor(
      tester,
      initial: const PhotoEdit(bottom: 0.5, layers: [TextLayer('Hi', y: 0.5)]),
    );
    final semantics = tester.ensureSemantics();
    final visible = tester.getRect(find.bySemanticsLabel('Photo'));
    semantics.dispose();
    await tester.tapAt(visible.bottomCenter + const Offset(0, 6));
    await tester.pumpAndSettle();
    expect(find.byType(TextMode), findsNothing);
    await tester.tapAt(visible.bottomCenter - const Offset(0, 6));
    await tester.pumpAndSettle();
    expect(find.byType(TextMode), findsOneWidget);
  });

  testWidgets('dragging a text moves it', (tester) async {
    final h = await openEditor(
      tester,
      initial: const PhotoEdit(layers: [TextLayer('Hi')]),
    );
    final semantics = tester.ensureSemantics();
    final photo = tester.getRect(find.bySemanticsLabel('Photo'));
    final gesture = await tester.startGesture(photo.center);
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    expect(find.byType(TrashTarget), findsOneWidget);
    await gesture.moveBy(Offset(photo.width / 4, 0));
    await tester.pump();
    await gesture.up();
    await settleEditor(tester);
    expect(find.byType(TrashTarget), findsNothing);
    await tapAndSettle(tester, 'Next');
    final layer = onlyText(h.result!.edit);
    expect(layer.x, moreOrLessEquals(0.75, epsilon: 0.01));
    expect(layer.y, 0.5);
    semantics.dispose();
  });

  testWidgets('a dragged text forgets its collage cell', (tester) async {
    final h = await openEditor(
      tester,
      initial: const PhotoEdit(layers: [TextLayer('Hi', cell: 0)]),
    );
    final gesture = await tester.startGesture(photoCentre(tester));
    await gesture.moveBy(const Offset(0, -20));
    await tester.pump();
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    await gesture.up();
    await settleEditor(tester);
    await tapAndSettle(tester, 'Next');
    final layer = onlyText(h.result!.edit);
    expect(layer.x, greaterThan(0.55));
    expect(layer.cell, isNull);
  });

  testWidgets('dragging a text to the trash removes it', (tester) async {
    final h = await openEditor(
      tester,
      initial: const PhotoEdit(layers: [TextLayer('Hi')]),
    );
    final gesture = await tester.startGesture(photoCentre(tester));
    await gesture.moveBy(const Offset(0, 30));
    await tester.pump();
    final trash = find.byType(TrashTarget);
    expect(trash, findsOneWidget);
    expect(tester.widget<TrashTarget>(trash).active, isFalse);
    await gesture.moveTo(tester.getCenter(trash));
    await tester.pump();
    expect(tester.widget<TrashTarget>(trash).active, isTrue);
    await gesture.up();
    await settleEditor(tester);
    expect(find.byType(TrashTarget), findsNothing);
    await tapAndSettle(tester, 'Next');
    expect(h.result!.edit.layers, isEmpty);
    expect(h.result!.edit.markup, isNull);
  });

  testWidgets('a two-finger pinch scales a text', (tester) async {
    final h = await openEditor(
      tester,
      initial: const PhotoEdit(layers: [TextLayer('Hi', cell: 0)]),
    );
    final c = photoCentre(tester);
    // Both fingers on the text, 40 apart, spread to 80.
    final a = await tester.startGesture(c - const Offset(20, 0));
    final b = await tester.startGesture(c + const Offset(20, 0));
    for (var i = 0; i < 20; i++) {
      await a.moveBy(const Offset(-1, 0));
      await b.moveBy(const Offset(1, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await settleEditor(tester);
    await tapAndSettle(tester, 'Next');
    final layer = onlyText(h.result!.edit);
    expect(layer.scale, inInclusiveRange(1.8, 2.2));
    expect(layer.x, moreOrLessEquals(0.5, epsilon: 0.01));
    // Handled by the user: placed again by where it lies.
    expect(layer.cell, isNull);
  });

  testWidgets('system back in text mode discards the typed text', (
    tester,
  ) async {
    final h = await openText(tester);
    await tester.enterText(field(), 'Hello');
    await tester.binding.handlePopRoute();
    await settleEditor(tester);
    expect(h.closed, isFalse);
    expect(find.text('Edit image'), findsOneWidget);
    await tapAndSettle(tester, 'Next');
    expect(h.result!.edit, PhotoEdit.none);
  });

  testWidgets('the field stays above the keyboard on a small phone', (
    tester,
  ) async {
    await openText(tester, width: 320, height: 568);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.enterText(field(), 'Hello');
    await tester.pumpAndSettle();
    expect(field().hitTestable(), findsOneWidget);
    final rect = tester.getRect(field());
    expect(rect.bottom, lessThanOrEqualTo(308));
    expect(rect.top, greaterThanOrEqualTo(0));
  });

  testWidgets('Text mode itself keeps the field above an unhandled keyboard', (
    tester,
  ) async {
    // The shell alone: no sheet lifts it for the keyboard.
    final session = EditorSession(initialEdit: PhotoEdit.none, initialAlt: '');
    addTearDown(session.dispose);
    await tester.runAsync(() => session.load(editorTestPhoto));
    await openShell(tester, session, width: 320, height: 568);
    await tapAndSettle(tester, 'Text');
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(TextMode)).bottom, 568);
    await tester.enterText(field(), 'Hello');
    await tester.pumpAndSettle();
    expect(field().hitTestable(), findsOneWidget);
    expect(tester.getRect(field()).bottom, lessThanOrEqualTo(308));
  });

  testWidgets(
    'the controls keep the field focused where a tap outside unfocuses',
    (tester) async {
      await openText(tester);
      final semantics = tester.ensureSemantics();
      await tester.enterText(field(), 'Hi');
      bool focused() => tester
          .state<EditableTextState>(find.byType(EditableText))
          .widget
          .focusNode
          .hasFocus;
      expect(focused(), isTrue);
      for (final label in ['Text style', 'Poster', 'Text colour', 'Green']) {
        await tapLabel(tester, label);
        expect(focused(), isTrue, reason: label);
      }
      semantics.dispose();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
  );
}
