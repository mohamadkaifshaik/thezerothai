import 'package:dzeroth/features/media/presentation/widgets/alt_text_editor.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/rigs/theme_harness.dart';

/// Leaving the description of a photo: a page on a phone, a dialog on a
/// tablet.
void main() {
  Future<void> open(WidgetTester tester, Size size) async {
    await pumpThemed(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showAltTextEditor(context, initial: 'A boat'),
          child: const Text('below'),
        ),
      ),
      size: size,
    );
    await tester.tap(find.text('below'));
    await tester.pumpAndSettle();
  }

  testWidgets('Close leaves at once', (tester) async {
    await open(tester, const Size(360, 800));
    await tester.enterText(find.byType(TextField), 'A boat on a lake');
    await tester.pump();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(AltTextEditorView), findsNothing);
  });

  for (final (how, size) in const [
    ('Back on a phone', Size(360, 800)),
    ('a tap beside the dialog', Size(1024, 900)),
  ]) {
    testWidgets('$how asks before dropping the text', (tester) async {
      await open(tester, size);
      await tester.enterText(find.byType(TextField), 'A boat on a lake');
      await tester.pump();
      if (size.width < 600) {
        await tester.binding.handlePopRoute();
      } else {
        await tester.tapAt(const Offset(8, 8));
      }
      await tester.pumpAndSettle();
      expect(find.text('Discard your changes?'), findsOneWidget);

      await tester.tap(find.widgetWithText(AppPillButton, 'Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(AltTextEditorView), findsNothing);
    });
  }
}
