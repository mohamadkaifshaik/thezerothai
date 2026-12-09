import 'dart:typed_data';

import 'package:dzeroth/features/media/domain/photo_edit.dart';
import 'package:dzeroth/features/media/presentation/widgets/photo_editor.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../../../../support/rigs/tablet_modal_harness.dart';

/// On the tablet and desktop layouts the editor is a dialog (the app's sheet
/// mapping), not a bottom sheet.
void main() {
  final photo = Uint8List.fromList(
    img.encodePng(img.Image(width: 80, height: 60)),
  );
  PhotoEditResult? result;
  var closed = false;

  Future<void> open(
    WidgetTester tester, {
    required double width,
    required double height,
    double textScale = 1,
  }) async {
    result = null;
    closed = false;
    await pumpTabletModalHost(
      tester,
      width: width,
      height: height,
      textScale: textScale,
      trigger: (context) => TextButton(
        onPressed: () async {
          result = await showPhotoEditor(
            context,
            source: photo,
            preview: photo,
          );
          closed = true;
        },
        child: const Text('open'),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
  }

  for (final (w, h, scale) in [
    (834.0, 1194.0, 1.0),
    (834.0, 1194.0, 2.0),
    (600.0, 800.0, 2.0),
    (1440.0, 900.0, 1.0),
    (1440.0, 900.0, 2.0),
  ]) {
    testWidgets('dialog at ${w.toInt()} x ${h.toInt()}, ${scale}x text', (
      tester,
    ) async {
      await open(tester, width: w, height: h, textScale: scale);
      expect(tester.takeException(), isNull);
      // A dialog over the page, not a bottom sheet.
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(PhotoEditorView), findsOneWidget);
      expect(find.text('Edit image'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
      final dialog = tester.getRect(find.byType(PhotoEditorView));
      expect(dialog.bottom, lessThanOrEqualTo(h));
      expect(dialog.right, lessThanOrEqualTo(w));

      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(closed, isTrue);
      expect(result!.edit, PhotoEdit.none);
    });
  }

  testWidgets('More opens as a dialog and its items work', (tester) async {
    await open(tester, width: 834, height: 1194);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(BottomSheet), findsNothing);
    for (final label in [
      'Redact',
      'Enhance Image',
      'Show all filters',
      'Write alt text',
      'Add photo',
      'Collage',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.tap(find.text('Enhance Image'));
    await tester.pumpAndSettle();
    expect(find.text('Auto-enhance'), findsOneWidget);
    expect(find.byType(PhotoEditorView), findsOneWidget);
  });
}
