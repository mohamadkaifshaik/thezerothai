import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/crop_mode.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_controls.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/layer_painter.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter/semantics.dart'
    show CustomSemanticsAction, SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart' show CustomPaint;

import 'editor_harness.dart';

/// X's Crop screen on the 80 x 60 test photo: presets, Rotate, the handles,
/// the box's semantics actions, and Cancel / system back discarding.
void main() {
  Future<EditorHarness> openCrop(WidgetTester tester) async {
    final h = await openEditor(tester);
    await tapAndSettle(tester, 'Crop');
    expect(find.text('Crop'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    return h;
  }

  Finder button(String label) => find.byWidgetPredicate(
    (w) =>
        (w is EditorChoice && w.label == label) ||
        (w is AppPillButton && w.label == label),
  );

  Future<void> tapButton(WidgetTester tester, String label) async {
    await tester.tap(button(label));
    await settleEditor(tester);
  }

  Future<PhotoEdit> doneAndNext(WidgetTester tester, EditorHarness h) async {
    await tapAndSettle(tester, 'Done');
    expect(find.text('Edit image'), findsOneWidget);
    await tapAndSettle(tester, 'Next');
    expect(h.closed, isTrue);
    return h.result!.edit;
  }

  testWidgets('shows X\'s copy and buttons, Original selected', (tester) async {
    await openCrop(tester);
    for (final label in ['Cancel', 'Original', 'Wide', 'Square', 'Rotate']) {
      expect(button(label), findsOneWidget, reason: label);
    }
    bool selected(String label) =>
        tester.widget<EditorChoice>(button(label)).selected;
    expect(selected('Original'), isTrue);
    expect(selected('Square'), isFalse);
    await tapButton(tester, 'Square');
    expect(selected('Square'), isTrue);
    expect(selected('Original'), isFalse);
    // Rotate keeps the preset, as X does.
    await tapButton(tester, 'Rotate');
    expect(selected('Square'), isTrue);
    expect(selected('Original'), isFalse);
    expect(
      find.bySemanticsLabel('Crop region. Drag the corners to adjust.'),
      findsOneWidget,
    );
    // Only the region speaks: the handles and the photo add no labels.
    expect(
      find.bySemanticsLabel(RegExp('Crop corner|Crop edge')),
      findsNothing,
    );
    expect(find.bySemanticsLabel('Photo'), findsNothing);
  });

  testWidgets('Square gives a square pixel box', (tester) async {
    final h = await openCrop(tester);
    await tapButton(tester, 'Square');
    final e = await doneAndNext(tester, h);
    expect(
      (e.right - e.left) * 80,
      moreOrLessEquals((e.bottom - e.top) * 60, epsilon: 1),
    );
    expect(e.hasCrop, isTrue);
  });

  testWidgets('Wide gives a 16:9 pixel box', (tester) async {
    final h = await openCrop(tester);
    await tapButton(tester, 'Wide');
    final e = await doneAndNext(tester, h);
    final w = (e.right - e.left) * 80;
    final hgt = (e.bottom - e.top) * 60;
    expect(w * 9, moreOrLessEquals(hgt * 16, epsilon: 16));
    expect(e.hasCrop, isTrue);
  });

  testWidgets('Rotate is enabled without a collage', (tester) async {
    await openCrop(tester);
    expect(pillEnabled(tester, 'Rotate'), isTrue);
  });

  testWidgets('Rotate is disabled under a collage; the presets are not', (
    tester,
  ) async {
    final added = Uint8List.fromList(
      img.encodePng(img.Image(width: 40, height: 20)),
    );
    final h = await openEditor(
      tester,
      initial: PhotoEdit(
        layers: [
          const RedactBox(0.4, 0.4, 0.6, 0.6, cell: 0),
          CollageLayer(layout: CollageLayout.sideBySide, images: [added]),
        ],
      ),
    );
    await tapAndSettle(tester, 'Crop');
    expect(pillEnabled(tester, 'Rotate'), isFalse);
    for (final label in ['Original', 'Wide', 'Square']) {
      expect(
        tester.widget<EditorChoice>(button(label)).onTap,
        isNotNull,
        reason: label,
      );
    }
    await tester.tap(button('Rotate'));
    await settleEditor(tester);
    final e = await doneAndNext(tester, h);
    expect(e.quarterTurns, 0);
    expect(e.layers.first, const RedactBox(0.4, 0.4, 0.6, 0.6, cell: 0));
  });

  testWidgets('Rotate turns the photo left', (tester) async {
    final h = await openCrop(tester);
    await tapButton(tester, 'Rotate');
    final e = await doneAndNext(tester, h);
    expect(e.quarterTurns, 3);
  });

  // The mosaic is made for the session's turns, so a rotated preview cannot
  // use it: blur redactions show black there rather than unblurred.
  for (final (name, layer) in <(String, EditLayer)>[
    ('blur box', const RedactBox(0.25, 0.25, 0.75, 0.75)),
    (
      'blur stroke',
      const PixelateStroke(points: [(x: 0.5, y: 0.5)], width: 0.3),
    ),
  ]) {
    testWidgets('after Rotate the preview shows a $name black', (tester) async {
      final red = Uint8List.fromList(
        img.encodePng(
          img.fill(
            img.Image(width: 80, height: 60),
            color: img.ColorRgb8(255, 0, 0),
          ),
        ),
      );
      await openEditor(
        tester,
        source: red,
        initial: PhotoEdit(layers: [layer]),
      );
      await tapAndSettle(tester, 'Crop');
      await tapButton(tester, 'Rotate');
      final painter = tester
          .widgetList<CustomPaint>(
            find.descendant(
              of: find.byType(CropMode),
              matching: find.byType(CustomPaint),
            ),
          )
          .map((w) => w.painter)
          .whereType<LayerPainter>()
          .single;
      expect(painter.edit.quarterTurns, 3);
      final pixel = await tester.runAsync(() async {
        final size = painter.size;
        final recorder = ui.PictureRecorder();
        painter.paint(ui.Canvas(recorder), size);
        final picture = recorder.endRecording();
        final image = await picture.toImage(
          size.width.round(),
          size.height.round(),
        );
        picture.dispose();
        final data = (await image.toByteData())!;
        final at = (image.height ~/ 2 * image.width + image.width ~/ 2) * 4;
        image.dispose();
        return [for (var i = 0; i < 4; i++) data.getUint8(at + i)];
      });
      expect(pixel, [0, 0, 0, 255]);
    });
  }

  testWidgets('Square then Rotate keeps a square box on the rotated photo', (
    tester,
  ) async {
    final h = await openCrop(tester);
    await tapButton(tester, 'Square');
    await tapButton(tester, 'Rotate');
    final e = await doneAndNext(tester, h);
    expect(e.quarterTurns, 3);
    // The rotated photo is 60 x 80.
    expect(
      (e.right - e.left) * 60,
      moreOrLessEquals((e.bottom - e.top) * 80, epsilon: 1),
    );
    expect(e.hasCrop, isTrue);
  });

  testWidgets('Cancel discards the changed box', (tester) async {
    final h = await openCrop(tester);
    await tapButton(tester, 'Square');
    await tapButton(tester, 'Cancel');
    expect(find.text('Edit image'), findsOneWidget);
    await tapAndSettle(tester, 'Next');
    expect(h.result!.edit, PhotoEdit.none);
  });

  testWidgets('system back in crop mode discards like Cancel', (tester) async {
    final h = await openCrop(tester);
    await tapButton(tester, 'Square');
    await tester.binding.handlePopRoute();
    await settleEditor(tester);
    expect(h.closed, isFalse);
    expect(find.text('Edit image'), findsOneWidget);
    await tapAndSettle(tester, 'Next');
    expect(h.result!.edit, PhotoEdit.none);
  });

  testWidgets('dragging a corner shrinks the box about the opposite corner', (
    tester,
  ) async {
    final h = await openCrop(tester);
    await tester.drag(
      find.byKey(cropHandleKey(CropHandle.bottomRight)),
      const Offset(-20, -20),
    );
    await settleEditor(tester);
    final e = await doneAndNext(tester, h);
    expect(e.left, 0);
    expect(e.top, 0);
    expect(e.right, lessThan(1));
    expect(e.bottom, lessThan(1));
  });

  testWidgets('after a handle drag the view recentres; the box keeps its '
      'fractions', (tester) async {
    final h = await openCrop(tester);
    final region = find.byKey(kCropRegionKey);
    final before = tester.getRect(region);
    // The whole 4:3 photo fits the width less the handles' margin.
    final photoWidth = before.width;
    await tester.drag(
      find.byKey(cropHandleKey(CropHandle.bottomRight)),
      const Offset(-40, -30),
    );
    await tester.pump();
    final dragged = tester.getRect(region);
    expect(dragged.topLeft, before.topLeft);
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.getRect(region).center, isNot(dragged.center));
    await settleEditor(tester);
    final after = tester.getRect(region);
    expect(after.center.dx, moreOrLessEquals(before.center.dx, epsilon: 0.5));
    expect(after.center.dy, moreOrLessEquals(before.center.dy, epsilon: 0.5));
    expect(after.width, moreOrLessEquals(before.width, epsilon: 0.5));
    final e = await doneAndNext(tester, h);
    expect(e.right, moreOrLessEquals(1 - 40 / photoWidth, epsilon: 1e-9));
    expect(e.bottom, moreOrLessEquals(1 - 30 / before.height, epsilon: 1e-9));
  });

  testWidgets('dragging inside the box pans the photo under it', (
    tester,
  ) async {
    final h = await openCrop(tester);
    await tapButton(tester, 'Square');
    final region = find.byKey(kCropRegionKey);
    final before = tester.getRect(region);
    // The photo follows the finger right: the box moves left on it.
    await tester.drag(region, const Offset(80, 0));
    await settleEditor(tester);
    expect(tester.getRect(region), before);
    final e = await doneAndNext(tester, h);
    expect(e.left, lessThan(0.125));
    expect(e.top, 0);
    expect((e.right - e.left) * 80, moreOrLessEquals(60, epsilon: 1));
  });

  testWidgets('dragging the right edge changes only right', (tester) async {
    final h = await openCrop(tester);
    await tester.drag(
      find.byKey(cropEdgeKey(CropEdge.right)),
      const Offset(-40, 0),
    );
    await settleEditor(tester);
    final e = await doneAndNext(tester, h);
    expect(e.left, 0);
    expect(e.top, 0);
    expect(e.bottom, 1);
    expect(e.right, lessThan(1));
  });

  testWidgets('the Move crop left action moves the box left', (tester) async {
    final semantics = tester.ensureSemantics();
    final h = await openCrop(tester);
    await tapButton(tester, 'Square');
    final node = tester.getSemantics(find.byKey(kCropRegionKey));
    final ids = node.getSemanticsData().customSemanticsActionIds ?? const [];
    expect(
      [for (final id in ids) CustomSemanticsAction.getAction(id)!.label],
      containsAll([
        'Move crop left',
        'Move crop right',
        'Move crop up',
        'Move crop down',
        'Larger crop',
        'Smaller crop',
      ]),
    );
    final left = ids.singleWhere(
      (id) => CustomSemanticsAction.getAction(id)!.label == 'Move crop left',
    );
    tester.semantics.performAction(
      find.semantics.byPredicate((n) => n.id == node.id),
      SemanticsAction.customAction,
      args: left,
    );
    await settleEditor(tester);
    final e = await doneAndNext(tester, h);
    // Square on 80 x 60 starts at left 0.125.
    expect(e.left, lessThan(0.125));
    expect(
      (e.right - e.left) * 80,
      moreOrLessEquals((e.bottom - e.top) * 60, epsilon: 1),
    );
    semantics.dispose();
  });
}
