import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_session.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/layer_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'photo_editor/editor_harness.dart';

/// The X-style editor's main screen: the top bar, the tool row, Next, the ✕
/// and system back with the Discard prompt.
void main() {
  testWidgets('shows the title, Next and the tools', (tester) async {
    await openEditor(tester);
    expect(find.text('Edit image'), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
    for (final label in ['Crop', 'Text', 'Draw', 'Blur', 'Redact', 'Collage']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.text('Grok'), findsNothing);
    expect(find.bySemanticsLabel('Cancel'), findsOneWidget);
    for (final button in tester.widgetList<EditorToolButton>(
      find.byType(EditorToolButton),
    )) {
      expect(button.onPressed, isNotNull, reason: button.label);
    }
  });

  testWidgets('the photo itself adds no semantics label', (tester) async {
    final semantics = tester.ensureSemantics();
    await openEditor(tester);
    expect(find.bySemanticsLabel('Photo'), findsNothing);
    semantics.dispose();
  });

  testWidgets('Next with no change returns the initial edit and alt', (
    tester,
  ) async {
    final h = await openEditor(tester, alt: 'a cat');
    await tapAndSettle(tester, 'Next');
    expect(h.closed, isTrue);
    expect(identical(h.result!.edit, PhotoEdit.none), isTrue);
    expect(h.result!.altText, 'a cat');
  });

  testWidgets('unchanged Next keeps a flattened edit identical', (
    tester,
  ) async {
    final initial = PhotoEdit(
      layers: const [TextLayer('x')],
      markup: (png: editorTestPhoto, quarterTurns: 0),
    );
    final h = await openEditor(tester, initial: initial);
    await tapAndSettle(tester, 'Next');
    expect(identical(h.result!.edit, initial), isTrue);
  });

  testWidgets('Next flattens the layers into markup', (tester) async {
    const initial = PhotoEdit(layers: [TextLayer('x')]);
    final h = await openEditor(tester, initial: initial);
    await tapAndSettle(tester, 'Next');
    expect(h.result!.edit.markup, isNotNull);
    expect(h.result!.edit.markup!.png, isNotEmpty);
    expect(h.result!.edit.layers, initial.layers);
  });

  testWidgets('✕ with no change closes with nothing and no prompt', (
    tester,
  ) async {
    final h = await openEditor(tester);
    await tester.tap(find.bySemanticsLabel('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Discard edits?'), findsNothing);
    expect(h.closed, isTrue);
    expect(h.result, isNull);
  });

  testWidgets('system back with no change closes with nothing', (tester) async {
    final h = await openEditor(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard edits?'), findsNothing);
    expect(h.closed, isTrue);
    expect(h.result, isNull);
  });

  testWidgets('two taps on Next in one frame pop once', (tester) async {
    const initial = PhotoEdit(layers: [TextLayer('x')]);
    final h = await openEditor(tester, initial: initial);
    await tester.tap(find.text('Next'));
    await tester.tap(find.text('Next'));
    await settleEditor(tester);
    expect(h.closed, isTrue);
    expect(h.result!.edit.markup, isNotNull);
    // The page under the editor is still there.
    expect(find.text('open'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed flatten says so inside the editor and stays open', (
    tester,
  ) async {
    Future<LayerImages> failing(List<EditLayer> l, {LayerImages? reuse}) =>
        Future.error(StateError('decode failed'));
    final session = EditorSession(
      initialEdit: PhotoEdit.none,
      initialAlt: '',
      decodeImages: failing,
    );
    addTearDown(session.dispose);
    await tester.runAsync(() => session.load(editorTestPhoto));
    final h = await openShell(tester, session);
    await tester.runAsync(
      () => session.apply(PhotoEdit(layers: [PhotoLayer(editorTestPhoto)])),
    );
    await tester.pump();
    await tapAndSettle(tester, 'Next');
    expect(h.closed, isFalse);
    expect(find.text("Couldn't apply the edits. Try again."), findsOneWidget);
    expect(find.text('Edit image'), findsOneWidget);
  });

  group('with changes', () {
    late EditorSession session;

    Future<void> load(WidgetTester tester) async {
      session = EditorSession(initialEdit: PhotoEdit.none, initialAlt: '');
      addTearDown(session.dispose);
      await tester.runAsync(() => session.load(editorTestPhoto));
    }

    testWidgets('system back asks; Keep editing stays, Discard closes', (
      tester,
    ) async {
      await load(tester);
      final h = await openShell(tester, session);
      session.setAlt('a dog');
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard edits?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.text('Discard edits?'), findsNothing);
      expect(find.text('Edit image'), findsOneWidget);
      expect(h.closed, isFalse);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(h.closed, isTrue);
      expect(h.result, isNull);
    });

    testWidgets('✕ after an edit asks before closing', (tester) async {
      await load(tester);
      final h = await openShell(tester, session);
      await tester.runAsync(() => session.apply(session.edit.rotatedLeft()));
      await tester.pump();

      await tester.tap(find.bySemanticsLabel('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Discard edits?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(h.closed, isTrue);
      expect(h.result, isNull);
    });
  });

  testWidgets('a GIF opens straight to Alt text; Done returns the text', (
    tester,
  ) async {
    const initial = PhotoEdit(quarterTurns: 1);
    final h = await openEditor(tester, isGif: true, initial: initial);
    expect(find.text('Alt text'), findsOneWidget);
    expect(find.text('Edit image'), findsNothing);
    await tester.enterText(find.byType(TextField), 'a dancing cat');
    await tester.pump();
    await tapAndSettle(tester, 'Done');
    expect(identical(h.result!.edit, initial), isTrue);
    expect(h.result!.altText, 'a dancing cat');
  });

  group('Alt text alone (a GIF): system back', () {
    testWidgets('with the text unchanged closes with nothing', (tester) async {
      final h = await openEditor(tester, isGif: true, alt: 'a cat');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard edits?'), findsNothing);
      expect(h.closed, isTrue);
      expect(h.result, isNull);
    });

    testWidgets('after typing asks; Keep editing stays, Discard closes', (
      tester,
    ) async {
      final h = await openEditor(tester, isGif: true, alt: 'a cat');
      await tester.enterText(find.byType(TextField), 'a dancing cat');
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard edits?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(h.closed, isFalse);
      expect(find.text('Alt text'), findsOneWidget);
      expect(find.text('a dancing cat'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(h.closed, isTrue);
      expect(h.result, isNull);
    });

    testWidgets('after typing the text back closes with nothing', (
      tester,
    ) async {
      final h = await openEditor(tester, noSource: true, alt: 'a cat');
      await tester.enterText(find.byType(TextField), 'a dog');
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'a cat');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard edits?'), findsNothing);
      expect(h.closed, isTrue);
    });
  });

  testWidgets('a missing source opens straight to Alt text', (tester) async {
    final h = await openEditor(tester, noSource: true, alt: 'old');
    expect(find.text('Alt text'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'new');
    await tester.pump();
    await tapAndSettle(tester, 'Done');
    expect(identical(h.result!.edit, PhotoEdit.none), isTrue);
    expect(h.result!.altText, 'new');
  });

  testWidgets('the warning shows under the top bar', (tester) async {
    await openEditor(tester, warning: 'This photo is very thin.');
    expect(find.text('This photo is very thin.'), findsOneWidget);
  });

  testWidgets('fits a 320 x 568 phone at 2x text', (tester) async {
    await openEditor(tester, width: 320, height: 568, scale: 2);
    expect(tester.takeException(), isNull);
    expect(find.text('Next'), findsOneWidget);
  });
}
