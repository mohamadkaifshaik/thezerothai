import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:dzeroth/features/messages/presentation/widgets/foreground_message_banner.dart';

void main() {
  testWidgets(
    'shows sender name, opens conversation on tap, and auto-dismisses',
    (tester) async {
      final alert = ValueNotifier<ForegroundMessageAlert?>(null);
      addTearDown(alert.dispose);
      final opened = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Stack(
              fit: StackFit.expand,
              children: [
                const SizedBox.expand(),
                ForegroundMessageBanner(
                  alert: alert,
                  autoDismissAfter: const Duration(seconds: 3),
                  onOpen: opened.add,
                  onDismiss: () => alert.value = null,
                ),
              ],
            ),
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('foreground-message-banner')),
        findsNothing,
      );

      alert.value = const ForegroundMessageAlert(
        conversationId: '0123456789abcdef0123456789abcdef',
        id: 1,
        senderName: 'Alice',
      );
      await tester.pump();

      expect(find.text('Alice'), findsOneWidget);
      expect(find.text('New message'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('foreground-message-banner')));
      await tester.pump();

      expect(opened, ['0123456789abcdef0123456789abcdef']);
      expect(alert.value, isNull);

      // Show again and verify auto-dismiss after 3 s.
      alert.value = const ForegroundMessageAlert(
        conversationId: 'fedcba9876543210fedcba9876543210',
        id: 2,
      );
      await tester.pump();
      expect(find.text('New message'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(alert.value, isNull);
    },
  );
}
