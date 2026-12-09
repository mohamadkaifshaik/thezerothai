import 'dart:async';
import 'dart:typed_data';

import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/domain/edit_layer.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/collage_geometry.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/collage_mode.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/crop_mode.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_canvas.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

import 'editor_harness.dart';

/// A 2000 x 1000 photo to add.
final Uint8List _wide = Uint8List.fromList(
  img.encodePng(img.Image(width: 2000, height: 1000)),
);

final Uint8List _notAnImage = Uint8List.fromList([1, 2, 3, 4]);

/// Returns [_wide] on every pick; or nothing ([empty]), bytes that are not an
/// image ([broken]), or a throw ([error]). With [gate] set, a pick waits for
/// it.
class _Picker implements ImagePickerService {
  bool empty = false;
  bool broken = false;
  Object? error;
  Completer<void>? gate;
  int calls = 0;

  @override
  Future<List<Uint8List>> pickImages({required int limit}) async {
    calls++;
    expect(limit, 1);
    await gate?.future;
    if (error != null) throw error!;
    if (empty) return const [];
    return [broken ? _notAnImage : _wide];
  }

  @override
  Future<Uint8List?> pickAvatar() async => null;
}

/// X's Redact, Add photo and Collage, on the 80 x 60 test photo.
void main() {
  Future<void> more(WidgetTester tester, String item) async {
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(item));
    await tester.pumpAndSettle();
  }

  /// Lets the pick's shrink (an isolate) and the decodes finish.
  Future<void> settlePick(WidgetTester tester) =>
      settleEditor(tester, rounds: 40);

  Future<PhotoEdit> doneAndNext(WidgetTester tester, EditorHarness h) async {
    await tapAndSettle(tester, 'Done');
    expect(find.text('Edit image'), findsOneWidget);
    await tapAndSettle(tester, 'Next');
    expect(h.closed, isTrue);
    return h.result!.edit;
  }

  /// The whole (uncropped, 4:3) photo in the canvas.
  Rect photoRect(WidgetTester tester) {
    final canvas = tester.getRect(find.byType(EditorCanvas));
    final fitted = applyBoxFit(
      BoxFit.contain,
      const Size(4, 3),
      canvas.size,
    ).destination;
    return Alignment.center.inscribe(fitted, canvas);
  }

  PhotoEdit? previewed(WidgetTester tester) =>
      tester.widget<EditorCanvas>(find.byType(EditorCanvas)).edit;

  testWidgets('Redact and Collage fit a 320 x 568 phone at 2x text', (
    tester,
  ) async {
    await openEditor(tester, width: 320, height: 568, scale: 2);
    await more(tester, 'Redact');
    await tester.tap(find.text('Black box'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tapAndSettle(tester, 'Done');
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    // The sheet scrolls at this size.
    await tester.ensureVisible(find.text('Collage'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Collage'));
    await tester.pumpAndSettle();
    expect(find.text('Edit image'), findsNothing);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('Redact', () {
    Future<Rect> openRedact(WidgetTester tester) async {
      await more(tester, 'Redact');
      expect(find.text('Redact'), findsOneWidget);
      // X has no ✕ in Redact.
      expect(find.byIcon(Icons.close), findsNothing);
      return photoRect(tester);
    }

    Future<void> drag(WidgetTester tester, Rect photo) async {
      await tester.dragFrom(
        photo.topLeft + const Offset(100, 100),
        const Offset(100, 60),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a drag makes one blurred RedactBox', (tester) async {
      final h = await openEditor(tester);
      final photo = await openRedact(tester);
      await drag(tester, photo);
      final edit = await doneAndNext(tester, h);
      final box = edit.layers.single as RedactBox;
      expect(box.left, moreOrLessEquals(100 / photo.width, epsilon: 0.01));
      expect(box.top, moreOrLessEquals(100 / photo.height, epsilon: 0.01));
      expect(box.right, moreOrLessEquals(200 / photo.width, epsilon: 0.01));
      expect(box.bottom, moreOrLessEquals(160 / photo.height, epsilon: 0.01));
      expect(edit.redactStyle, RedactStyle.blur);
      expect(edit.markup, isNotNull);
    });

    testWidgets('the box previews live while dragging', (tester) async {
      await openEditor(tester);
      final photo = await openRedact(tester);
      final gesture = await tester.startGesture(photo.center);
      await gesture.moveBy(const Offset(30, 0));
      await gesture.moveBy(const Offset(30, 30));
      await tester.pump();
      expect(previewed(tester)!.layers.single, isA<RedactBox>());
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('Black box makes the style box', (tester) async {
      final h = await openEditor(tester);
      final photo = await openRedact(tester);
      await drag(tester, photo);
      final semantics = tester.ensureSemantics();
      expect(
        tester.getSemantics(find.bySemanticsLabel('Blur')),
        isSemantics(isSelected: true, hasSelectedState: true, isButton: true),
      );
      await tester.tap(find.bySemanticsLabel('Black box'));
      await tester.pumpAndSettle();
      expect(previewed(tester)!.redactStyle, RedactStyle.box);
      semantics.dispose();
      final edit = await doneAndNext(tester, h);
      expect(edit.redactStyle, RedactStyle.box);
      expect(edit.layers.single, isA<RedactBox>());
    });

    testWidgets('a tap on the box removes it', (tester) async {
      final h = await openEditor(tester);
      final photo = await openRedact(tester);
      await drag(tester, photo);
      await tester.tapAt(photo.topLeft + const Offset(150, 130));
      await tester.pumpAndSettle();
      expect((await doneAndNext(tester, h)).layers, isEmpty);
    });

    testWidgets('a tap on bare photo or a drag off it makes nothing', (
      tester,
    ) async {
      final h = await openEditor(tester);
      final photo = await openRedact(tester);
      await tester.tapAt(photo.center);
      await tester.pumpAndSettle();
      // Above the photo is black.
      await tester.dragFrom(
        Offset(photo.center.dx, photo.top - 20),
        const Offset(40, 60),
      );
      await tester.pumpAndSettle();
      expect((await doneAndNext(tester, h)).layers, isEmpty);
    });

    testWidgets('a tiny drag grows to the 0.02 minimum', (tester) async {
      final h = await openEditor(tester);
      final photo = await openRedact(tester);
      await tester.dragFrom(
        photo.topLeft + const Offset(1, 100),
        const Offset(120, 2),
      );
      await tester.pumpAndSettle();
      final box = (await doneAndNext(tester, h)).layers.single as RedactBox;
      expect(box.bottom - box.top, moreOrLessEquals(0.02));
      expect(box.right - box.left, greaterThan(0.02));
      expect(box.left, greaterThanOrEqualTo(0));
    });

    testWidgets('system back drops the boxes', (tester) async {
      final h = await openEditor(tester);
      final photo = await openRedact(tester);
      await drag(tester, photo);
      await tester.binding.handlePopRoute();
      await settleEditor(tester);
      expect(h.closed, isFalse);
      expect(find.text('Edit image'), findsOneWidget);
      await tapAndSettle(tester, 'Next');
      expect(h.result!.edit.layers, isEmpty);
    });
  });

  group('Add photo', () {
    testWidgets('adds a shrunk PhotoLayer in the middle', (tester) async {
      final h = await openEditor(tester, picker: _Picker());
      await more(tester, 'Add photo');
      await settlePick(tester);
      expect(find.text('Edit image'), findsOneWidget);
      final semantics = tester.ensureSemantics();
      expect(find.bySemanticsLabel('Photo overlay'), findsOneWidget);
      semantics.dispose();
      await tapAndSettle(tester, 'Next');
      final layer = h.result!.edit.layers.single as PhotoLayer;
      expect((layer.x, layer.y, layer.size), (0.5, 0.5, 0.4));
      final decoded = img.decodeImage(layer.bytes)!;
      expect((decoded.width, decoded.height), (1024, 512));
    });

    testWidgets('a dragged photo forgets its collage cell', (tester) async {
      final h = await openEditor(
        tester,
        initial: PhotoEdit(layers: [PhotoLayer(_wide, cell: 0)]),
      );
      await settlePick(tester);
      final photo = photoRect(tester);
      final gesture = await tester.startGesture(photo.center);
      await gesture.moveBy(const Offset(0, -20));
      await tester.pump();
      await gesture.moveBy(Offset(photo.width / 4, 0));
      await tester.pump();
      await gesture.up();
      await settleEditor(tester);
      await tapAndSettle(tester, 'Next');
      final layer = h.result!.edit.layers.single as PhotoLayer;
      expect(layer.x, greaterThan(0.6));
      expect(layer.cell, isNull);
    });

    testWidgets('goes in the middle of the crop', (tester) async {
      final h = await openEditor(
        tester,
        picker: _Picker(),
        initial: const PhotoEdit(left: 0.5, top: 0.2, right: 1, bottom: 0.6),
      );
      await more(tester, 'Add photo');
      await settlePick(tester);
      await tapAndSettle(tester, 'Next');
      final layer = h.result!.edit.layers.single as PhotoLayer;
      expect(layer.x, moreOrLessEquals(0.75));
      expect(layer.y, moreOrLessEquals(0.4));
    });

    testWidgets('while the pick runs the tools are off; the photo lands', (
      tester,
    ) async {
      final picker = _Picker()..gate = Completer<void>();
      final h = await openEditor(tester, picker: picker);
      await more(tester, 'Add photo');
      expect(picker.calls, 1);
      for (final button in tester.widgetList<EditorToolButton>(
        find.byType(EditorToolButton),
      )) {
        expect(button.onPressed, isNull, reason: button.label);
      }
      await tester.tap(find.text('Crop'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byType(CropMode), findsNothing);
      expect(find.text('Edit image'), findsOneWidget);

      picker.gate!.complete();
      await settlePick(tester);
      expect(find.text('Edit image'), findsOneWidget);
      for (final button in tester.widgetList<EditorToolButton>(
        find.byType(EditorToolButton),
      )) {
        expect(button.onPressed, isNotNull, reason: button.label);
      }
      await tapAndSettle(tester, 'Next');
      expect(h.result!.edit.layers.single, isA<PhotoLayer>());
    });

    testWidgets('a cancelled pick does nothing', (tester) async {
      final h = await openEditor(tester, picker: _Picker()..empty = true);
      await more(tester, 'Add photo');
      await settlePick(tester);
      expect(find.byType(SnackBar), findsNothing);
      await tapAndSettle(tester, 'Next');
      expect(h.result!.edit.layers, isEmpty);
    });

    testWidgets("a photo that does not decode says Can't use that photo.", (
      tester,
    ) async {
      final h = await openEditor(tester, picker: _Picker()..broken = true);
      await more(tester, 'Add photo');
      await settlePick(tester);
      expect(find.text("Can't use that photo."), findsOneWidget);
      await tapAndSettle(tester, 'Next');
      expect(h.result!.edit.layers, isEmpty);
    });

    testWidgets('a picker failure says the same', (tester) async {
      await openEditor(tester, picker: _Picker()..error = Exception('denied'));
      await more(tester, 'Add photo');
      await settlePick(tester);
      expect(find.text("Can't use that photo."), findsOneWidget);
      expect(find.text('Edit image'), findsOneWidget);
    });
  });

  group('Collage', () {
    Future<void> tapLabel(WidgetTester tester, String label) async {
      await tester.tap(find.bySemanticsLabel(label).first);
      await tester.pumpAndSettle();
    }

    Future<void> fillCell(WidgetTester tester) async {
      await tester.tap(find.bySemanticsLabel('Add photo').first);
      await settlePick(tester);
    }

    Matcher done({required bool enabled}) =>
        isSemantics(isButton: true, hasEnabledState: true, isEnabled: enabled);

    testWidgets('a full grid, then Done and Next: a CollageLayer, uncropped', (
      tester,
    ) async {
      final h = await openEditor(
        tester,
        picker: _Picker(),
        initial: const PhotoEdit(left: 0.1, top: 0.1, right: 0.9, bottom: 0.9),
      );
      await more(tester, 'Collage');
      expect(find.text('Collage'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
      final semantics = tester.ensureSemantics();
      for (final layout in CollageLayout.values) {
        expect(find.bySemanticsLabel(layout.label), findsOneWidget);
      }
      expect(
        tester.getSemantics(
          find.bySemanticsLabel(CollageLayout.sideBySide.label),
        ),
        isSemantics(isSelected: true, hasSelectedState: true, isButton: true),
      );
      expect(find.bySemanticsLabel('Divider colour'), findsOneWidget);
      await tapLabel(tester, 'Grid of four photos');
      expect(find.bySemanticsLabel('Add photo'), findsNWidgets(3));
      expect(
        tester.getSemantics(find.bySemanticsLabel('Done')),
        done(enabled: false),
      );
      for (var i = 0; i < 3; i++) {
        await fillCell(tester);
      }
      expect(find.bySemanticsLabel('Add photo'), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Done')),
        done(enabled: true),
      );
      semantics.dispose();
      final edit = await doneAndNext(tester, h);
      final collage = edit.layers.single as CollageLayer;
      expect(collage.layout, CollageLayout.grid);
      expect(collage.images, hasLength(3));
      expect(collage.dividerColor, 0xffffffff);
      expect(edit.box, kFullCrop);
    });

    testWidgets('a smaller layout keeps the first photos; Divider colour', (
      tester,
    ) async {
      final h = await openEditor(tester, picker: _Picker());
      await more(tester, 'Collage');
      final semantics = tester.ensureSemantics();
      await tapLabel(tester, 'Grid of four photos');
      await fillCell(tester);
      await fillCell(tester);
      await tapLabel(tester, 'Two photos stacked');
      expect(find.bySemanticsLabel('Add photo'), findsNothing);
      await tapLabel(tester, 'Divider colour');
      await tapLabel(tester, 'Blue');
      semantics.dispose();
      final edit = await doneAndNext(tester, h);
      final collage = edit.layers.single as CollageLayer;
      expect(collage.layout, CollageLayout.stacked);
      expect(collage.images, hasLength(1));
      expect(collage.dividerColor, 0xff007aff);
    });

    testWidgets('opens on the collage made before; Done replaces it', (
      tester,
    ) async {
      final h = await openEditor(tester, picker: _Picker());
      await more(tester, 'Collage');
      final semantics = tester.ensureSemantics();
      await tapLabel(tester, 'Two photos stacked');
      await fillCell(tester);
      await tapLabel(tester, 'Done');
      await settleEditor(tester);
      await more(tester, 'Collage');
      expect(
        tester.getSemantics(find.bySemanticsLabel('Two photos stacked')),
        isSemantics(isSelected: true, hasSelectedState: true, isButton: true),
      );
      expect(find.bySemanticsLabel('Add photo'), findsNothing);
      await tapLabel(tester, 'Three photos side by side');
      expect(find.bySemanticsLabel('Add photo'), findsOneWidget);
      await fillCell(tester);
      semantics.dispose();
      final edit = await doneAndNext(tester, h);
      final collage = edit.layers.single as CollageLayer;
      expect(collage.layout, CollageLayout.threeColumns);
      expect(collage.images, hasLength(2));
    });

    testWidgets('the ✕ and system back drop the collage', (tester) async {
      final h = await openEditor(tester, picker: _Picker());
      final semantics = tester.ensureSemantics();
      await more(tester, 'Collage');
      await fillCell(tester);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('Edit image'), findsOneWidget);
      await more(tester, 'Collage');
      await fillCell(tester);
      await tester.binding.handlePopRoute();
      await settleEditor(tester);
      expect(h.closed, isFalse);
      semantics.dispose();
      await tapAndSettle(tester, 'Next');
      expect(h.result!.edit.layers, isEmpty);
    });

    testWidgets('a second tap while a pick runs is ignored', (tester) async {
      final picker = _Picker()..gate = Completer<void>();
      await openEditor(tester, picker: picker);
      final semantics = tester.ensureSemantics();
      await more(tester, 'Collage');
      await tester.tap(find.bySemanticsLabel('Add photo'));
      await tester.pump();
      await tester.tap(find.bySemanticsLabel('Add photo'));
      await tester.pump();
      expect(picker.calls, 1);
      picker.gate!.complete();
      await settlePick(tester);
      expect(find.bySemanticsLabel('Add photo'), findsNothing);
      semantics.dispose();
    });

    testWidgets("a photo that does not decode says Can't use that photo.", (
      tester,
    ) async {
      await openEditor(tester, picker: _Picker()..broken = true);
      final semantics = tester.ensureSemantics();
      await more(tester, 'Collage');
      await fillCell(tester);
      expect(find.text("Can't use that photo."), findsOneWidget);
      expect(find.bySemanticsLabel('Add photo'), findsOneWidget);
      semantics.dispose();
    });

    group('keeps the layers on the photo', () {
      const size = Size(80, 60);
      const centre = RedactBox(0.45, 0.42, 0.55, 0.58);
      // On the left edge that side by side cuts away.
      const cutAway = RedactBox(0.02, 0.4, 0.1, 0.6);

      void expectBox(EditLayer actual, RedactBox expected) {
        final box = actual as RedactBox;
        expect(box.left, moreOrLessEquals(expected.left, epsilon: 1e-6));
        expect(box.top, moreOrLessEquals(expected.top, epsilon: 1e-6));
        expect(box.right, moreOrLessEquals(expected.right, epsilon: 1e-6));
        expect(box.bottom, moreOrLessEquals(expected.bottom, epsilon: 1e-6));
      }

      /// [box] (photo fractions) where cell 1 of [layout] draws it, whole.
      RedactBox pinned(RedactBox box, CollageLayout layout) {
        final fit = CollageFit.of(layout, size);
        final a = fit.toCanvas((x: box.left, y: box.top));
        final b = fit.toCanvas((x: box.right, y: box.bottom));
        return RedactBox(a.x, a.y, b.x, b.y);
      }

      void expectBoxes(List<EditLayer> layers, CollageLayout layout) {
        final boxes = layers.whereType<RedactBox>().toList();
        expect(boxes, hasLength(2));
        expectBox(boxes[0], pinned(centre, layout));
        expectBox(boxes[1], pinned(cutAway, layout));
      }

      testWidgets('boxes follow the photo into cell 1, the hidden one too', (
        tester,
      ) async {
        final h = await openEditor(
          tester,
          picker: _Picker(),
          initial: const PhotoEdit(layers: [centre, cutAway]),
        );
        final semantics = tester.ensureSemantics();
        await more(tester, 'Collage');
        // The preview already shows them moved.
        expectBoxes(previewed(tester)!.layers, CollageLayout.sideBySide);
        await fillCell(tester);
        semantics.dispose();
        final edit = await doneAndNext(tester, h);
        expect(edit.layers, hasLength(3));
        expectBoxes(edit.layers, CollageLayout.sideBySide);
        final box = edit.layers.whereType<RedactBox>().first;
        final cell = CollageFit.of(CollageLayout.sideBySide, size).cell;
        expect(
          cell.contains(
            Offset((box.left + box.right) / 2, (box.top + box.bottom) / 2),
          ),
          isTrue,
        );
        // Never trimmed: the hidden box lies outside cell 1, whole.
        expect(edit.layers.whereType<RedactBox>().last.left, lessThan(0));
        expect(edit.layers.whereType<CollageLayer>(), hasLength(1));
      });

      testWidgets('layout A to B and back to A returns A, no drift', (
        tester,
      ) async {
        final h = await openEditor(
          tester,
          picker: _Picker(),
          initial: const PhotoEdit(layers: [centre, cutAway]),
        );
        final semantics = tester.ensureSemantics();
        await more(tester, 'Collage');
        await fillCell(tester);
        await tapLabel(tester, 'Done');
        await settleEditor(tester);

        await more(tester, 'Collage');
        await tapLabel(tester, 'Two photos stacked');
        expectBoxes(previewed(tester)!.layers, CollageLayout.stacked);
        await tapLabel(tester, 'Grid of four photos');
        await tapLabel(tester, 'Two photos side by side');
        expectBoxes(previewed(tester)!.layers, CollageLayout.sideBySide);
        await tapLabel(tester, 'Two photos stacked');
        semantics.dispose();
        final edit = await doneAndNext(tester, h);
        expectBoxes(edit.layers, CollageLayout.stacked);
      });

      testWidgets('a later layout showing more still finds the box whole', (
        tester,
      ) async {
        // Its left part is outside what side by side shows of the photo.
        const partly = RedactBox(0.2, 0.4, 0.3, 0.6);
        final side = CollageFit.of(CollageLayout.sideBySide, size);
        expect(side.toCanvas((x: partly.left, y: 0)).x, lessThan(0));
        final h = await openEditor(
          tester,
          picker: _Picker(),
          initial: const PhotoEdit(layers: [partly]),
        );
        final semantics = tester.ensureSemantics();
        await more(tester, 'Collage');
        await fillCell(tester);
        await tapLabel(tester, 'Done');
        await settleEditor(tester);
        // Stacked shows the photo's full width.
        await more(tester, 'Collage');
        await tapLabel(tester, 'Two photos stacked');
        semantics.dispose();
        final edit = await doneAndNext(tester, h);
        final box = edit.layers.whereType<RedactBox>().single;
        final fit = CollageFit.of(CollageLayout.stacked, size);
        final a = fit.toImage((x: box.left, y: box.top));
        final b = fit.toImage((x: box.right, y: box.bottom));
        expect(a.x, lessThanOrEqualTo(partly.left + 1e-6));
        expect(a.y, lessThanOrEqualTo(partly.top + 1e-6));
        expect(b.x, greaterThanOrEqualTo(partly.right - 1e-6));
        expect(b.y, greaterThanOrEqualTo(partly.bottom - 1e-6));
      });

      testWidgets("a photo box in cell 1's cut-away part stays on it", (
        tester,
      ) async {
        // Side by side draws it at the canvas centre, inside cell 2's rect.
        const hidden = RedactBox(0.8, 0.4, 0.95, 0.6);
        final drawn = pinned(hidden, CollageLayout.sideBySide);
        expect(
          collageCells(CollageLayout.sideBySide, size)[1].left,
          lessThan((drawn.left + drawn.right) / 2 * size.width),
        );
        final h = await openEditor(
          tester,
          picker: _Picker(),
          initial: const PhotoEdit(layers: [hidden]),
        );
        final semantics = tester.ensureSemantics();
        await more(tester, 'Collage');
        await fillCell(tester);
        await tapLabel(tester, 'Done');
        await settleEditor(tester);
        // Stacked shows the photo's full width: the box must still hide
        // photo x 0.8..0.95, y 0.4..0.6, not move over the added image.
        await more(tester, 'Collage');
        await tapLabel(tester, 'Two photos stacked');
        expectBox(
          previewed(tester)!.layers.whereType<RedactBox>().single,
          pinned(hidden, CollageLayout.stacked),
        );
        semantics.dispose();
        final edit = await doneAndNext(tester, h);
        final box = edit.layers.whereType<RedactBox>().single;
        expectBox(box, pinned(hidden, CollageLayout.stacked));
        expect(box.cell, 0);
      });

      /// [box] moved from the picture [from] draws to the one [to] draws.
      RedactBox remap(RedactBox box, CollageFit from, CollageFit to) {
        final a = to.toCanvas(from.toImage((x: box.left, y: box.top)));
        final b = to.toCanvas(from.toImage((x: box.right, y: box.bottom)));
        return RedactBox(a.x, a.y, b.x, b.y);
      }

      testWidgets('a box on an added image follows it into its new cell', (
        tester,
      ) async {
        // The picker's 2000 x 1000 photo, shrunk to 1024 x 512.
        const added = Size(1024, 512);
        CollageFit cell2(CollageLayout layout) =>
            CollageFit.cover(collageCells(layout, size)[1], added, size);
        final h = await openEditor(tester, picker: _Picker());
        final semantics = tester.ensureSemantics();
        await more(tester, 'Collage');
        await fillCell(tester);
        await tapLabel(tester, 'Done');
        await settleEditor(tester);

        // Redact the middle of the added image, in cell 2 of side by side.
        await more(tester, 'Redact');
        final photo = photoRect(tester);
        final middle = cell2(CollageLayout.sideBySide)
            .toCanvas((x: 0.5, y: 0.5));
        await tester.dragFrom(
          Offset(
            photo.left + middle.x * photo.width - 20,
            photo.top + middle.y * photo.height - 20,
          ),
          const Offset(40, 40),
        );
        await tester.pumpAndSettle();
        final box = previewed(tester)!.layers.whereType<RedactBox>().single;
        await tapLabel(tester, 'Done');
        await settleEditor(tester);

        await more(tester, 'Collage');
        await tapLabel(tester, 'Two photos stacked');
        final moved = remap(
          box,
          cell2(CollageLayout.sideBySide),
          cell2(CollageLayout.stacked),
        );
        expectBox(
          previewed(tester)!.layers.whereType<RedactBox>().single,
          moved,
        );
        // Back to side by side: where it was.
        await tapLabel(tester, 'Two photos side by side');
        expectBox(previewed(tester)!.layers.whereType<RedactBox>().single, box);
        await tapLabel(tester, 'Two photos stacked');
        semantics.dispose();
        final edit = await doneAndNext(tester, h);
        expectBox(edit.layers.whereType<RedactBox>().single, moved);
      });

      testWidgets('on a photo turned a quarter, a centre box stays on it', (
        tester,
      ) async {
        const box = RedactBox(0.4, 0.45, 0.6, 0.55);
        // Turned left once, the 80 x 60 photo is 60 x 80.
        const turned = Size(60, 80);
        final h = await openEditor(
          tester,
          picker: _Picker(),
          initial: const PhotoEdit(quarterTurns: 3, layers: [box]),
        );
        await more(tester, 'Collage');
        final semantics = tester.ensureSemantics();
        await fillCell(tester);
        semantics.dispose();
        final edit = await doneAndNext(tester, h);
        final stored = edit.layers.whereType<RedactBox>().single;
        final fit = CollageFit.of(CollageLayout.sideBySide, turned);
        final a = fit.toCanvas((x: box.left, y: box.top));
        final b = fit.toCanvas((x: box.right, y: box.bottom));
        expectBox(stored, RedactBox(a.x, a.y, b.x, b.y));
        expect(
          fit.cell.contains(
            Offset(
              (stored.left + stored.right) / 2,
              (stored.top + stored.bottom) / 2,
            ),
          ),
          isTrue,
        );
        // The same photo region: back on the photo it is the original box.
        final p = fit.toImage((x: stored.left, y: stored.top));
        final q = fit.toImage((x: stored.right, y: stored.bottom));
        expectBox(RedactBox(p.x, p.y, q.x, q.y), box);
      });
    });

    testWidgets('a picked photo that cannot be shown empties its cell', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final session = EditorSession(
        initialEdit: PhotoEdit.none,
        initialAlt: '',
      );
      addTearDown(session.dispose);
      await tester.runAsync(() => session.load(editorTestPhoto));
      var failed = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CollageMode(
              session: session,
              // Passes the shrink in this fake, but no codec reads it.
              pickImage: () async => _notAnImage,
              onImageFailed: () => failed++,
              onDone: (_) => fail('Done must stay disabled'),
              onCancel: () {},
            ),
          ),
        ),
      );
      final semantics = tester.ensureSemantics();
      await tester.tap(find.bySemanticsLabel('Add photo'));
      await settlePick(tester);
      expect(failed, 1);
      expect(find.bySemanticsLabel('Add photo'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Done')),
        done(enabled: false),
      );
      semantics.dispose();
    });
  });
}
