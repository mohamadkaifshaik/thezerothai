import '../../../../support/helpers/dz_finders.dart';

import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final now = DateTime.now().toUtc();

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
      expect(findDz(DzIcons.check), findsOneWidget);
      expect(findDz(DzIcons.clock), findsOneWidget);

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
      expect(findDz(DzIcons.checkTwice), findsOneWidget);

      // 3. Seen: in words, no ticks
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
      expect(findDz(DzIcons.checkTwice), findsNothing);
      expect(find.textContaining('Seen '), findsOneWidget);
    },
  );

  group('marks on a bubble that is not the last of its run', () {
    Widget entry({
      bool mine = true,
      bool edited = false,
      bool expires = false,
      SendProgress progress = SendProgress.delivered,
    }) => wrap(
      MessageBubble.encrypted(
        entry: DecryptedMessage(
          id: 'm1',
          at: now,
          mine: mine,
          text: 'hello',
          progress: progress,
          editedAt: edited ? now : null,
          expiresAt: expires ? now.add(const Duration(minutes: 5)) : null,
        ),
        peerName: 'Bob',
        now: now,
        firstOfGroup: true,
        lastOfGroup: false,
        onOpenLink: (_) {},
      ),
    );

    for (final mine in [true, false]) {
      testWidgets('edited and disappearing show, without the time or ticks '
          '(${mine ? 'own' : 'peer'})', (tester) async {
        await tester.pumpWidget(entry(mine: mine, edited: true, expires: true));
        expect(find.byKey(MessageBubble.editedKey), findsOneWidget);
        expect(findDz(DzIcons.clock), findsOneWidget);
        expect(find.byKey(MessageBubble.timeKey), findsNothing);
        expect(findDz(DzIcons.check), findsNothing);
        expect(findDz(DzIcons.checkTwice), findsNothing);
      });
    }

    testWidgets('each mark shows by itself', (tester) async {
      await tester.pumpWidget(entry(edited: true));
      expect(find.byKey(MessageBubble.editedKey), findsOneWidget);
      expect(findDz(DzIcons.clock), findsNothing);

      await tester.pumpWidget(entry(expires: true));
      expect(find.byKey(MessageBubble.editedKey), findsNothing);
      expect(findDz(DzIcons.clock), findsOneWidget);
    });

    testWidgets('a plain bubble adds no line', (tester) async {
      double height() => tester
          .getSize(
            find
                .ancestor(
                  of: find.byKey(const ValueKey('bubble-m1')),
                  matching: find.byType(Column),
                )
                .first,
          )
          .height;
      final bubble = find.byKey(const ValueKey('bubble-m1'));
      await tester.pumpWidget(entry());
      expect(height(), tester.getSize(bubble).height);
      await tester.pumpWidget(entry(edited: true));
      expect(height(), greaterThan(tester.getSize(bubble).height));
    });

    testWidgets('a group message shows "Edited" too', (tester) async {
      await tester.pumpWidget(
        wrap(
          MessageBubble.group(
            id: 'g1',
            own: false,
            text: 'hello',
            at: now,
            peerName: 'Bob',
            now: now,
            firstOfGroup: true,
            lastOfGroup: false,
            onOpenLink: (_) {},
            edited: true,
          ),
        ),
      );
      expect(find.byKey(MessageBubble.editedKey), findsOneWidget);
      expect(find.byKey(MessageBubble.timeKey), findsNothing);
    });
  });
}
