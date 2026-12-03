import 'package:dzeroth/features/media/presentation/widgets/photo_editor/editor_chrome.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'editor_harness.dart';

/// The Alt text screen: X's copy, a rune counter against 1000, Done off over
/// the limit.
void main() {
  Future<void> open(WidgetTester tester) => openEditor(tester, isGif: true);

  bool doneEnabled(WidgetTester tester) =>
      tester.widget<EditorTopBar>(find.byType(EditorTopBar)).onAction != null;

  testWidgets('shows X\'s copy and counts runes', (tester) async {
    await open(tester);
    expect(find.text('Alt text'), findsOneWidget);
    expect(find.text('Add a description…'), findsOneWidget);
    expect(
      find.text(
        'Describe this photo for people who are blind or have low vision.',
      ),
      findsOneWidget,
    );
    expect(find.text('0 / 1000'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'cat');
    await tester.pump();
    expect(find.text('3 / 1000'), findsOneWidget);
    // An emoji is one rune.
    await tester.enterText(find.byType(TextField), '😀');
    await tester.pump();
    expect(find.text('1 / 1000'), findsOneWidget);
  });

  testWidgets('over 1000 characters turns Done off', (tester) async {
    final h = await openEditor(tester, isGif: true);
    expect(doneEnabled(tester), isTrue);
    await tester.enterText(find.byType(TextField), 'a' * 1001);
    await tester.pump();
    expect(find.text('1001 / 1000'), findsOneWidget);
    expect(doneEnabled(tester), isFalse);
    await tester.tap(find.text('Done'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(h.closed, isFalse);
  });

  testWidgets('system back after typing asks, then Discard drops the text', (
    tester,
  ) async {
    final h = await openEditor(tester, isGif: true);
    await tester.enterText(find.byType(TextField), 'ignored');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard edits?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(h.closed, isTrue);
    expect(h.result, isNull);
  });
}
