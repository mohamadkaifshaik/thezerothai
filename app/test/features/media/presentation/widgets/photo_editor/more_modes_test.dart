import 'dart:async';

import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';
import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/domain/photo_look.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_canvas.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../support/helpers/app_fonts.dart';
import 'editor_harness.dart';

/// Every tool in view under the photo, and Enhance, Filters, Alt text and
/// Save.
void main() {
  const labels = [
    'Crop',
    'Text',
    'Draw',
    'Blur',
    'Redact',
    'Enhance',
    'Filters',
    'Alt text',
    'Add photo',
    'Collage',
    'Save',
  ];

  /// The edit the canvas shows (a mode's working edit, else the session's).
  PhotoEdit? previewed(WidgetTester tester) =>
      tester.widget<EditorCanvas>(find.byType(EditorCanvas)).edit;

  Future<PhotoEdit> doneAndNext(WidgetTester tester, EditorHarness h) async {
    await tapAndSettle(tester, 'Done');
    expect(find.text('Edit image'), findsOneWidget);
    await tapAndSettle(tester, 'Next');
    expect(h.closed, isTrue);
    return h.result!.edit;
  }

  Future<void> noSave(PhotoEdit _) async {}

  group('the tools', () {
    testWidgets('all 11 in view, six across, with no More', (tester) async {
      await openEditor(tester, onSaveToGallery: noSave);
      expect(find.text('More'), findsNothing);
      final boxes = [
        for (final label in labels)
          tester.getRect(find.widgetWithText(EditorToolButton, label)),
      ];
      for (final (i, box) in boxes.indexed) {
        expect(box.bottom, lessThanOrEqualTo(800), reason: labels[i]);
        expect(box.top, boxes[i < 6 ? 0 : 6].top, reason: labels[i]);
        if (i % 6 > 0) expect(box.left, greaterThan(boxes[i - 1].left));
      }
      expect(boxes[6].top, greaterThan(boxes[0].bottom));
      expect(tester.takeException(), isNull);
    });

    testWidgets('larger text: fewer across, every name whole', (tester) async {
      // The stand-in font draws every letter as a full square.
      await tester.runAsync(loadAppFonts);
      await openEditor(tester, width: 390, scale: 2, onSaveToGallery: noSave);
      final rows = <double>{};
      for (final label in labels) {
        final tool = find.widgetWithText(EditorToolButton, label);
        rows.add(tester.getTopLeft(tool).dy);
        final name = tester.renderObject<RenderBox>(find.text(label));
        final shown = MatrixUtils.transformRect(
          name.getTransformTo(null),
          Offset.zero & name.size,
        );
        expect(shown.width / name.size.width, greaterThan(0.95), reason: label);
      }
      expect(rows, hasLength(4));
    });

    testWidgets('no Save without a saver', (tester) async {
      await openEditor(tester);
      for (final label in labels.take(10)) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Save'), findsNothing);
    });

    testWidgets('two quick taps open one tool', (tester) async {
      final h = await openEditor(tester);
      final redact = tester.widget<EditorToolButton>(
        find.widgetWithText(EditorToolButton, 'Redact'),
      );
      redact.onPressed!();
      redact.onPressed!();
      await tester.pumpAndSettle();
      expect(find.text('Black box'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Edit image'), findsOneWidget);
      expect(h.closed, isFalse);
    });
  });

  group('Enhance', () {
    testWidgets('the switch previews live and Done applies it', (tester) async {
      final h = await openEditor(tester);
      await openTool(tester, 'Enhance');
      expect(find.text('Enhance'), findsOneWidget);
      expect(find.text('Auto-enhance'), findsOneWidget);
      expect(
        find.text('Automatically adjust brightness, contrast, and colour.'),
        findsOneWidget,
      );
      expect(find.text('Cancel'), findsOneWidget);
      expect(tester.widget<SettingsSwitch>(find.byType(SettingsSwitch)).value, isFalse);
      final semantics = tester.ensureSemantics();
      // One control: the switch, named by the card's text.
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^Auto-enhance'))),
        isSemantics(hasToggledState: true, isToggled: false),
      );
      semantics.dispose();
      await tester.tap(find.byType(SettingsSwitch));
      await tester.pumpAndSettle();
      expect(previewed(tester)?.enhance, isTrue);
      final edit = await doneAndNext(tester, h);
      expect(edit.enhance, isTrue);
    });

    testWidgets('system back drops the change', (tester) async {
      final h = await openEditor(tester);
      await openTool(tester, 'Enhance');
      await tester.tap(find.byType(SettingsSwitch));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Edit image'), findsOneWidget);
      await tapAndSettle(tester, 'Next');
      expect(h.result!.edit.enhance, isFalse);
    });
  });

  group('Filters', () {
    double intensity(WidgetTester tester) =>
        tester.widget<EditorSizeSlider>(find.byType(EditorSizeSlider)).value;

    Future<void> dragToMiddle(WidgetTester tester) async {
      final track = tester.getRect(find.byType(EditorSizeSlider));
      // From the thumb at 1 (the track's end) to the middle.
      await tester.dragFrom(
        Offset(track.right - 14, track.center.dy),
        Offset(-(track.width / 2 - 14), 0),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('lists the 15 filters; Warm at half, then Done', (
      tester,
    ) async {
      final h = await openEditor(tester);
      await openTool(tester, 'Filters');
      final semantics = tester.ensureSemantics();
      expect(find.text('Filters'), findsOneWidget);
      for (final filter in PhotoFilter.values) {
        expect(find.text(filter.label), findsOneWidget, reason: filter.label);
      }
      expect(find.text('Intensity'), findsNothing);
      expect(
        tester.getSemantics(find.bySemanticsLabel('None')),
        isSemantics(label: 'None', isSelected: true, isButton: true),
      );

      await tester.tap(find.text('Warm'));
      await tester.pumpAndSettle();
      expect(find.text('Intensity'), findsOneWidget);
      expect(intensity(tester), 1.0);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Warm')),
        isSemantics(label: 'Warm', isSelected: true),
      );
      expect(previewed(tester)?.filter, PhotoFilter.warm);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Intensity')),
        isSemantics(label: 'Intensity', isSlider: true),
      );

      await dragToMiddle(tester);
      expect(intensity(tester), inInclusiveRange(0.4, 0.6));
      expect(previewed(tester)?.filterIntensity, inInclusiveRange(0.4, 0.6));
      semantics.dispose();

      final edit = await doneAndNext(tester, h);
      expect(edit.filter, PhotoFilter.warm);
      expect(edit.filterIntensity, inInclusiveRange(0.4, 0.6));
    });

    testWidgets('a new filter resets the intensity; the same one keeps it', (
      tester,
    ) async {
      await openEditor(tester);
      await openTool(tester, 'Filters');
      await tester.tap(find.text('Warm'));
      await tester.pumpAndSettle();
      await dragToMiddle(tester);
      await tester.tap(find.text('Warm'));
      await tester.pumpAndSettle();
      expect(intensity(tester), inInclusiveRange(0.4, 0.6));
      await tester.tap(find.text('Cool'));
      await tester.pumpAndSettle();
      expect(intensity(tester), 1.0);
    });

    testWidgets('None hides Intensity', (tester) async {
      final h = await openEditor(tester);
      await openTool(tester, 'Filters');
      await tester.tap(find.text('Warm'));
      await tester.pumpAndSettle();
      expect(find.text('Intensity'), findsOneWidget);
      await tester.tap(find.text('None'));
      await tester.pumpAndSettle();
      expect(find.text('Intensity'), findsNothing);
      expect((await doneAndNext(tester, h)).filter, PhotoFilter.none);
    });

    testWidgets('system back drops the filter', (tester) async {
      final h = await openEditor(tester);
      await openTool(tester, 'Filters');
      await tester.tap(find.text('Warm'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Edit image'), findsOneWidget);
      await tapAndSettle(tester, 'Next');
      expect(h.result!.edit.filter, PhotoFilter.none);
    });
  });

  testWidgets('Alt text counts, and Done then Next returns it', (tester) async {
    final h = await openEditor(tester);
    await openTool(tester, 'Alt text');
    expect(find.text('Alt text'), findsOneWidget);
    expect(find.text('0 / 1000'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'cat');
    await tester.pump();
    expect(find.text('3 / 1000'), findsOneWidget);
    await tapAndSettle(tester, 'Done');
    expect(find.text('Edit image'), findsOneWidget);
    await tapAndSettle(tester, 'Next');
    expect(h.result!.altText, 'cat');
  });

  testWidgets('the tools and modes fit a 320 x 568 phone at 2x text', (
    tester,
  ) async {
    await openEditor(
      tester,
      width: 320,
      height: 568,
      scale: 2,
      onSaveToGallery: noSave,
    );
    expect(tester.takeException(), isNull);
    await openTool(tester, 'Enhance');
    expect(tester.takeException(), isNull);
    await tapAndSettle(tester, 'Done');
    await openTool(tester, 'Filters');
    await tester.tap(find.text('Warm'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('Save to gallery', () {
    testWidgets('saves the finished edit once and stays open', (tester) async {
      final saved = <PhotoEdit>[];
      final pending = Completer<void>();
      final h = await openEditor(
        tester,
        onSaveToGallery: (edit) {
          saved.add(edit);
          return pending.future;
        },
      );
      await openTool(tester, 'Enhance');
      await tester.tap(find.byType(SettingsSwitch));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'Done');

      await openTool(tester, 'Save');
      await settleEditor(tester);
      // Again while the first save runs.
      await openTool(tester, 'Save');
      await settleEditor(tester);
      expect(saved, hasLength(1));
      expect(saved.single.enhance, isTrue);

      pending.complete();
      await settleEditor(tester);
      expect(find.text('Saved to gallery.'), findsOneWidget);
      expect(h.closed, isFalse);
      expect(find.text('Edit image'), findsOneWidget);
    });

    testWidgets('a failure says so and stays open', (tester) async {
      final h = await openEditor(
        tester,
        onSaveToGallery: (_) async => throw Exception('no gallery'),
      );
      await openTool(tester, 'Save');
      await settleEditor(tester);
      expect(
        find.text('Could not save the photo to your gallery.'),
        findsOneWidget,
      );
      expect(h.closed, isFalse);
      expect(find.text('Edit image'), findsOneWidget);
    });
  });
}
