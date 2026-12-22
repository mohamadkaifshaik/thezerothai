import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/thread/newest_button.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/fixtures/thread_test_support.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';

void main() {
  final t0 = DateTime.now().toUtc();
  DateTime at(int n) => t0.add(Duration(minutes: n));

  group('NewestCount', () {
    test('counts what came since the thread was last at its end', () {
      final count = NewestCount()..hold([at(1), at(2)]);
      expect(count.away, isFalse);
      var told = 0;
      count
        ..addListener(() => told++)
        ..scrolled(100);
      expect(told, 0);
      count
        ..scrolled(400)
        ..scrolled(500);
      expect((count.away, count.count, told), (true, 0, 1));
      count.hold([at(3), at(2), at(1)]);
      expect(count.count, 1);
      count.hold([at(5), at(4), at(3), at(2), at(1)]);
      expect(count.count, 3);
      // One of them was deleted for everyone and is gone.
      count.hold([at(5), at(3), at(2), at(1)]);
      expect(count.count, 2);

      count.scrolled(0);
      expect((count.away, count.count), (false, 0));
      count
        ..scrolled(400)
        ..hold([at(5), at(3)]);
      expect(count.count, 0);
    });

    test('an older page is not new; nor is anything at the end', () {
      final count = NewestCount()
        ..hold([at(10)])
        ..scrolled(400)
        ..hold([for (var i = 0; i <= 10; i++) at(i)]);
      expect(count.count, 0);
      count
        ..scrolled(0)
        ..hold([at(11)]);
      expect(count.count, 0);
    });
  });

  testWidgets('an encrypted one-to-one chat: scrolled up, new messages do not '
      'move the text; the button counts the other person\'s', (tester) async {
    final base = DateTime.now().toUtc().subtract(const Duration(days: 1));
    final ref = ThreadRef.conversation(kThreadId);
    EncryptedThread first(int n) => EncryptedThread(
      conversationId: kThreadId,
      security: const ConversationSecurity(
        state: ConversationEncryptionState.ready,
      ),
      entries: [
        for (var i = n - 1; i >= 0; i--)
          DecryptedMessage(
            id: i.toRadixString(16).padLeft(32, '0'),
            at: base.add(Duration(seconds: i)),
            mine: i == 41,
            text: 'message $i',
          ),
      ],
    );
    final port = FakeEncryptedMessaging();
    addTearDown(port.dispose);
    port.setThread(ref, first(40));
    final server = MessagingFlowRig.serverWithConversation();
    server.conversations[kThreadId]!.encryption =
        ConversationEncryption.CONVERSATION_ENCRYPTION_MLS;
    server.messages[kThreadId] = [];
    final rig = MessagingFlowRig(
      server: server,
      flags: {'messaging', 'graph', kFeatureE2eeDm},
    );
    await rig.pump(
      tester,
      location: AppRouter.messagePath(kThreadId),
      size: const Size(400, 800),
      encrypted: port,
      device: FakeEncryptionDevice(),
    );
    expect(find.byKey(NewestButton.buttonKey), findsNothing);
    tester
        .state<ScrollableState>(
          find.descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          ),
        )
        .position
        .jumpTo(500);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Jump to newest'), findsOneWidget);
    final read = find.text('message 25');
    final before = tester.getRect(read);

    port.setThread(ref, first(41));
    await tester.pumpAndSettle();
    expect(tester.getRect(read), before);
    expect(find.byTooltip('1 new message'), findsOneWidget);
    port.setThread(ref, first(43));
    await tester.pumpAndSettle();
    expect(tester.getRect(read), before);
    expect(find.byTooltip('2 new messages'), findsOneWidget);

    await tester.tap(find.byKey(NewestButton.buttonKey));
    await tester.pumpAndSettle();
    expect(find.text('message 42'), findsOneWidget);
    expect(find.byKey(NewestButton.buttonKey), findsNothing);
  });
}
