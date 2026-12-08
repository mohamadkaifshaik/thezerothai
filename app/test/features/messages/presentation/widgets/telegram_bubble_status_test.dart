import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final now = DateTime.utc(2026, 12, 8, 12, 0, 0);

  Widget wrap(Widget child) => MaterialApp(
    theme: appLightTheme,
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets(
    'MessageBubble.encrypted renders Telegram-style sent, delivered, seen ticks and TTL icon',
    (tester) async {
      // 1. Sent (single check) + disappearing timer icon
      await tester.pumpWidget(
        wrap(
          MessageBubble.encrypted(
            entry: DecryptedMessage(
              id: 'm1',
              at: now,
              mine: true,
              text: 'ephemeral hello',
              deliveryState: StoredMessageDeliveryState.sent,
              expiresAt: now.add(const Duration(minutes: 5)),
            ),
            peerName: 'Bob',
            now: now,
            firstOfGroup: true,
            lastOfGroup: true,
            onOpenLink: (_) {},
          ),
        ),
      );
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.byIcon(Icons.timer_outlined), findsOneWidget);

      // 2. Delivered (double check)
      await tester.pumpWidget(
        wrap(
          MessageBubble.encrypted(
            entry: DecryptedMessage(
              id: 'm2',
              at: now,
              mine: true,
              text: 'delivered msg',
              deliveryState: StoredMessageDeliveryState.delivered,
            ),
            peerName: 'Bob',
            now: now,
            firstOfGroup: true,
            lastOfGroup: true,
            onOpenLink: (_) {},
          ),
        ),
      );
      expect(find.byIcon(Icons.done_all), findsOneWidget);

      // 3. Seen (accent double check + Seen timestamp)
      await tester.pumpWidget(
        wrap(
          MessageBubble.encrypted(
            entry: DecryptedMessage(
              id: 'm3',
              at: now,
              mine: true,
              text: 'seen msg',
              deliveryState: StoredMessageDeliveryState.seen,
              seenAt: now.add(const Duration(seconds: 30)),
            ),
            peerName: 'Bob',
            now: now,
            firstOfGroup: true,
            lastOfGroup: true,
            onOpenLink: (_) {},
          ),
        ),
      );
      expect(find.byIcon(Icons.done_all), findsOneWidget);
      expect(find.textContaining('Seen '), findsOneWidget);
    },
  );
}
