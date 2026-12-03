import 'dart:async';

import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/domain/photo_look.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_canvas.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'editor_harness.dart';

/// X's More sheet and what it opens: Enhance, Filters, Write alt text and
/// Save to gallery.
void main() {
  const labels = [
    'Redact',
    'Enhance Image',
    'Show all filters',
    'Write alt text',
    'Add photo',
    'Collage',
    'Save to gallery',
  ];

  Future<void> more(WidgetTester tester, String item) async {
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(item));
    await tester.pumpAndSettle();
  }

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

  group('More sheet', () {
    testWidgets('lists X\'s seven items in order', (tester) async {
      await openEditor(tester, onSaveToGallery: noSave);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      final tops = [
        for (final label in labels) tester.getTopLeft(find.text(label)).dy,
      ];
      for (var i = 1; i < tops.length; i++) {
        expect(tops[i], greaterThan(tops[i - 1]), reason: labels[i]);
      }
      expect(find.text('Content settings'), findsNothing);
      expect(find.text('Grok'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('has no Save to gallery without a saver', (tester) async {
      await openEditor(tester);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      for (final label in labels.take(6)) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      expect(find.text('Save to gallery'), findsNothing);
    });

    testWidgets('a quick second tap does not close the editor', (
      tester,
    ) async {
      final h = await openEditor(tester);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      final row = tester.getCenter(find.text('Redact'));
      await tester.tapAt(row);
      // Again a frame later, while the sheet slides away.
      await tester.pump(const Duration(milliseconds: 16));
      await tester.tapAt(row);
      await tester.pumpAndSettle();
      expect(h.closed, isFalse);
      // Redact opened once; the second tap landed in it.
      expect(find.text('Redact'), findsOneWidget);
      expect(find.text('Edit image'), findsNothing);
    });

    testWidgets('two quick taps on More open one sheet', (tester) async {
      final h = await openEditor(tester);
      // Straight to the handler: a second pointer tap in the same frame is
      // absorbed by the Navigator, but a tablet host or assistive input can
      // still deliver one.
      final more = tester.widget<EditorToolButton>(
        find.widgetWithText(EditorToolButton, 'More'),
      );
      more.onPressed!();
      more.onPressed!();
      await tester.pumpAndSettle();
      expect(find.text('Collage'), findsOneWidget);
      // One dismissal leaves the main screen, not a second sheet.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Collage'), findsNothing);
      expect(find.text('Edit image'), findsOneWidget);
      expect(h.closed, isFalse);
    });
  });

  group('Enhance', () {
    testWidgets('the switch previews live and Done applies it', (
      tester,
    ) async {
      final h = await openEditor(tester);
      await more(tester, 'Enhance Image');
      expect(find.text('Enhance'), findsOneWidget);
      expect(find.text('Auto-enhance'), findsOneWidget);
      expect(
        find.text('Automatically adjust brightness, contrast, and colour.'),
        findsOneWidget,
      );
      // X has no ✕ here.
      expect(find.byIcon(Icons.close), findsNothing);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      final semantics = tester.ensureSemantics();
      // One control: the switch, named by the card's text.
      expect(
        tester.getSemantics(find.bySemanticsLabel(RegExp('^Auto-enhance'))),
        isSemantics(hasToggledState: true, isToggled: false),
      );
      semantics.dispose();
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(previewed(tester)?.enhance, isTrue);
      final edit = await doneAndNext(tester, h);
      expect(edit.enhance, isTrue);
    });

    testWidgets('system back drops the change', (tester) async {
      final h = await openEditor(tester);
      await more(tester, 'Enhance Image');
      await tester.tap(find.byType(Switch));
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
        tester.widget<Slider>(find.byType(Slider)).value;

    Future<void> dragToMiddle(WidgetTester tester) async {
      final track = tester.getRect(find.byType(Slider));
      // From the thumb at 1 (the track's end) to the middle.
      await tester.dragFrom(
        Offset(track.right - 24, track.center.dy),
        Offset(-(track.width / 2 - 24), 0),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('lists the 15 filters; Warm at half, then Done', (
      tester,
    ) async {
      final h = await openEditor(tester);
      await more(tester, 'Show all filters');
      final semantics = tester.ensureSemantics();
      expect(find.text('Filters'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsNothing);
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
      await more(tester, 'Show all filters');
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
      await more(tester, 'Show all filters');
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
      await more(tester, 'Show all filters');
      await tester.tap(find.text('Warm'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Edit image'), findsOneWidget);
      await tapAndSettle(tester, 'Next');
      expect(h.result!.edit.filter, PhotoFilter.none);
    });
  });

  testWidgets('Write alt text counts, and Done then Next returns it', (
    tester,
  ) async {
    final h = await openEditor(tester);
    await more(tester, 'Write alt text');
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

  testWidgets('the sheet and modes fit a 320 x 568 phone at 2x text', (
    tester,
  ) async {
    await openEditor(
      tester,
      width: 320,
      height: 568,
      scale: 2,
      onSaveToGallery: noSave,
    );
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Enhance Image'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tapAndSettle(tester, 'Done');
    await more(tester, 'Show all filters');
    await tester.tap(find.text('Warm'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('Save to gallery', () {
    testWidgets('saves the finished edit once and stays open', (
      tester,
    ) async {
      final saved = <PhotoEdit>[];
      final pending = Completer<void>();
      final h = await openEditor(
        tester,
        onSaveToGallery: (edit) {
          saved.add(edit);
          return pending.future;
        },
      );
      await more(tester, 'Enhance Image');
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tapAndSettle(tester, 'Done');

      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save to gallery'));
      await tester.tap(find.text('Save to gallery'), warnIfMissed: false);
      await settleEditor(tester);
      // Again while the first save runs.
      await more(tester, 'Save to gallery');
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
      await more(tester, 'Save to gallery');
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
