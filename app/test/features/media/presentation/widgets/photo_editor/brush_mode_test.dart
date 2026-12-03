import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/brush_mode.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_canvas.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/layer_painter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'editor_harness.dart';

/// X's Draw and Blur modes, on the 80 x 60 test photo (400 x 300 in the
/// canvas, centred).
void main() {
  Future<EditorHarness> openBrush(WidgetTester tester, String tool) async {
    final h = await openEditor(tester);
    await tapAndSettle(tester, tool);
    expect(find.byType(BrushMode), findsOneWidget);
    return h;
  }

  /// The photo's centre: the canvas centres it and it is not cropped.
  Offset photoCentre(WidgetTester tester) =>
      tester.getCenter(find.byType(EditorCanvas));

  Future<void> stroke(WidgetTester tester, {Offset? from}) async {
    await tester.dragFrom(from ?? photoCentre(tester), const Offset(60, 20));
    await tester.pumpAndSettle();
  }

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

  testWidgets('a stroke becomes a red StrokeLayer of X\'s default width', (
    tester,
  ) async {
    final h = await openBrush(tester, 'Draw');
    expect(find.text('Draw'), findsOneWidget);
    // X has no ✕ in Draw.
    expect(find.byIcon(Icons.close), findsNothing);
    await stroke(tester);
    final edit = await doneAndNext(tester, h);
    expect(edit.layers, hasLength(1));
    final layer = edit.layers.single as StrokeLayer;
    expect(layer.color, 0xffff3b30);
    expect(layer.width, 0.015);
    expect(layer.erase, isFalse);
    expect(layer.points.length, greaterThan(1));
    expect(layer.points.first.x, moreOrLessEquals(0.5, epsilon: 0.01));
    expect(layer.points.first.y, moreOrLessEquals(0.5, epsilon: 0.01));
    expect(edit.markup, isNotNull);
  });

  testWidgets('Undo shows after a stroke and is gone once it is undone', (
    tester,
  ) async {
    final h = await openBrush(tester, 'Draw');
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('Undo'), findsNothing);
    expect(find.bySemanticsLabel('Eraser'), findsOneWidget);
    await stroke(tester);
    expect(find.bySemanticsLabel('Undo'), findsOneWidget);
    await tapLabel(tester, 'Undo');
    expect(find.bySemanticsLabel('Undo'), findsNothing);
    expect((await doneAndNext(tester, h)).layers, isEmpty);
    semantics.dispose();
  });

  testWidgets('with Eraser on a stroke erases', (tester) async {
    final h = await openBrush(tester, 'Draw');
    final semantics = tester.ensureSemantics();
    await tapLabel(tester, 'Eraser');
    await stroke(tester);
    final edit = await doneAndNext(tester, h);
    expect((edit.layers.single as StrokeLayer).erase, isTrue);
    semantics.dispose();
  });

  testWidgets('Brush colour, then Blue, colours the stroke blue', (
    tester,
  ) async {
    final h = await openBrush(tester, 'Draw');
    final semantics = tester.ensureSemantics();
    await tapLabel(tester, 'Brush colour');
    for (final colour in kEditorPalette) {
      expect(find.bySemanticsLabel(colour.name), findsOneWidget);
    }
    await tapLabel(tester, 'Blue');
    await stroke(tester);
    // The rail stays open while drawing.
    expect(find.bySemanticsLabel('Blue'), findsOneWidget);
    final edit = await doneAndNext(tester, h);
    expect((edit.layers.single as StrokeLayer).color, 0xff007aff);
    semantics.dispose();
  });

  testWidgets('a tap draws a dot', (tester) async {
    final h = await openBrush(tester, 'Draw');
    await tester.tapAt(photoCentre(tester));
    await tester.pumpAndSettle();
    final edit = await doneAndNext(tester, h);
    expect((edit.layers.single as StrokeLayer).points, hasLength(1));
  });

  testWidgets('a stroke starting off the photo draws nothing', (tester) async {
    final h = await openBrush(tester, 'Draw');
    final canvas = tester.getRect(find.byType(EditorCanvas));
    // The 400 x 300 photo is centred; above it is black.
    await stroke(tester, from: Offset(canvas.center.dx, canvas.top + 10));
    expect((await doneAndNext(tester, h)).layers, isEmpty);
  });

  testWidgets('the stroke paints live, before the finger lifts', (
    tester,
  ) async {
    await openBrush(tester, 'Draw');
    final gesture = await tester.startGesture(photoCentre(tester));
    await gesture.moveBy(const Offset(30, 0));
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    final painter = tester
        .widgetList<CustomPaint>(
          find.descendant(
            of: find.byType(EditorCanvas),
            matching: find.byType(CustomPaint),
          ),
        )
        .map((p) => p.painter)
        .whereType<LayerPainter>()
        .single;
    final live = painter.edit.layers.single as StrokeLayer;
    expect(live.points, hasLength(3));
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('a Blur stroke becomes a PixelateStroke; no colour or eraser', (
    tester,
  ) async {
    final h = await openBrush(tester, 'Blur');
    final semantics = tester.ensureSemantics();
    expect(find.text('Blur'), findsOneWidget);
    expect(find.bySemanticsLabel('Brush colour'), findsNothing);
    expect(find.bySemanticsLabel('Eraser'), findsNothing);
    expect(find.bySemanticsLabel('Brush size'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.hint == 'Draw over areas to pixelate them',
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Undo'), findsNothing);
    await stroke(tester);
    expect(find.bySemanticsLabel('Undo'), findsOneWidget);
    final edit = await doneAndNext(tester, h);
    final layer = edit.layers.single as PixelateStroke;
    expect(layer.width, 0.06);
    semantics.dispose();
  });

  testWidgets('system back after two strokes discards them', (tester) async {
    final h = await openBrush(tester, 'Draw');
    await stroke(tester);
    await stroke(tester, from: photoCentre(tester) + const Offset(0, 40));
    await tester.binding.handlePopRoute();
    await settleEditor(tester);
    expect(h.closed, isFalse);
    expect(find.text('Edit image'), findsOneWidget);
    await tapAndSettle(tester, 'Next');
    expect(h.result!.edit.layers, isEmpty);
  });

  // Undo reaches the whole edit: blur strokes stay editable after Done, as
  // X's do. System back still restores the edit as it was on entry.
  testWidgets('a Blur stroke from an earlier visit can be undone; back '
      'restores it', (tester) async {
    final h = await openBrush(tester, 'Blur');
    final semantics = tester.ensureSemantics();
    await stroke(tester);
    await tapAndSettle(tester, 'Done');

    await tapAndSettle(tester, 'Blur');
    expect(find.bySemanticsLabel('Undo'), findsOneWidget);
    await tapLabel(tester, 'Undo');
    expect(find.bySemanticsLabel('Undo'), findsNothing);
    final live = tester.widget<EditorCanvas>(find.byType(EditorCanvas)).edit!;
    expect(live.layers, isEmpty);

    await tester.binding.handlePopRoute();
    await settleEditor(tester);
    expect(find.text('Edit image'), findsOneWidget);
    await tapAndSettle(tester, 'Next');
    expect(h.result!.edit.layers.single, isA<PixelateStroke>());
    semantics.dispose();
  });

  testWidgets('a Blur stroke from an earlier visit, undone, is gone on Done', (
    tester,
  ) async {
    final h = await openBrush(tester, 'Blur');
    await stroke(tester);
    await tapAndSettle(tester, 'Done');
    await tapAndSettle(tester, 'Blur');
    await tapLabel(tester, 'Undo');
    expect((await doneAndNext(tester, h)).layers, isEmpty);
  });

  testWidgets('Undo takes only the newest layer of its own brush', (
    tester,
  ) async {
    const blur = PixelateStroke(points: [(x: 0.2, y: 0.2)], width: 0.06);
    const older = StrokeLayer(
      points: [(x: 0.3, y: 0.3)],
      color: 0xff000000,
      width: 0.015,
    );
    const newer = StrokeLayer(
      points: [(x: 0.6, y: 0.6)],
      color: 0xffffffff,
      width: 0.015,
    );
    const text = TextLayer('Hi');
    final h = await openEditor(
      tester,
      initial: const PhotoEdit(layers: [blur, older, newer, text]),
    );
    final semantics = tester.ensureSemantics();
    await tapAndSettle(tester, 'Draw');
    await tapLabel(tester, 'Undo');
    expect(find.bySemanticsLabel('Undo'), findsOneWidget);
    await tapLabel(tester, 'Undo');
    // Only Blur's stroke and the text are left: no StrokeLayer to undo.
    expect(find.bySemanticsLabel('Undo'), findsNothing);
    await tapAndSettle(tester, 'Done');

    await tapAndSettle(tester, 'Blur');
    expect(find.bySemanticsLabel('Undo'), findsOneWidget);
    await tapLabel(tester, 'Undo');
    expect(find.bySemanticsLabel('Undo'), findsNothing);
    expect((await doneAndNext(tester, h)).layers, [text]);
    semantics.dispose();
  });
}
