import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.connect.spec.dart'
    show MessagingService;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/fixtures/thread_test_support.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';

// A long encrypted thread without `shrinkWrap` (U7), and a thread drawn from
// the vault while the server has not answered (R6).

void main() {
  final base = DateTime.now().toUtc().subtract(const Duration(days: 1));
  final ref = ThreadRef.conversation(kThreadId);
  late FakeEncryptedMessaging port;
  late FakeMessagingServer server;

  setUp(() {
    port = FakeEncryptedMessaging();
    server = MessagingFlowRig.serverWithConversation();
    server.conversations[kThreadId]!.encryption =
        ConversationEncryption.CONVERSATION_ENCRYPTION_MLS;
  });
  tearDown(() => port.dispose());

  /// Messages [from] (newest) down to [to].
  EncryptedThread thread(int from, int to, {bool more = false}) =>
      EncryptedThread(
        conversationId: kThreadId,
        hasMore: more,
        entries: [
          for (var i = from; i >= to; i--)
            DecryptedMessage(
              id: 'e$i',
              at: base.add(Duration(minutes: i)),
              mine: i.isEven,
              text: 'message number $i',
            ),
        ],
        security: const ConversationSecurity(
          state: ConversationEncryptionState.ready,
        ),
      );

  Future<void> pump(WidgetTester tester, {bool settle = true}) async {
    final rig = MessagingFlowRig(
      server: server,
      flags: {'messaging', 'graph', 'reports', kFeatureE2eeDm},
    );
    await rig.pump(
      tester,
      location: AppRouter.messagePath(kThreadId),
      encrypted: port,
      device: FakeEncryptionDevice(),
      settle: settle,
    );
  }

  ScrollPosition position(WidgetTester tester) => tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .firstWhere((s) => s.widget.axisDirection == AxisDirection.up)
      .position;

  testWidgets('starts at the newest, builds only what is near, and scrolls to '
      'older pages without moving', (tester) async {
    port.setThread(ref, thread(200, 101, more: true));
    await pump(tester);
    expect(find.text('message number 200'), findsOneWidget);
    expect(find.byType(MessageBubble).evaluate().length, lessThan(40));

    while (find.text('message number 110').evaluate().isEmpty) {
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 400));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(port.calls, contains('loadOlder'));
    final at = position(tester).pixels;
    final row = tester.getTopLeft(find.text('message number 110'));
    port.setThread(ref, thread(200, 1));
    await tester.pumpAndSettle();
    expect(position(tester).pixels, at);
    expect(tester.getTopLeft(find.text('message number 110')), row);
  });

  testWidgets('sending from far up goes back to the newest message', (
    tester,
  ) async {
    port.setThread(ref, thread(200, 1));
    await pump(tester);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, 3000));
    await tester.pumpAndSettle();
    expect(position(tester).pixels, greaterThan(1000));
    await tester.enterText(find.byType(EditableText).last, 'back down');
    await tester.pump();
    await tester.tap(find.byTooltip('Send message'));
    await tester.pumpAndSettle();
    expect(position(tester).pixels, 0);
    expect(find.text('message number 200'), findsOneWidget);
  });

  testWidgets('drawn from the vault while the server has not answered, with '
      'nothing cached', (tester) async {
    port
      ..setThread(ref, thread(3, 1))
      ..local.add(kThreadId);
    server.listMessagesGate = Completer();
    await pump(tester, settle: false);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('message number 3'), findsOneWidget);
    server.listMessagesGate!.complete();
    server.listMessagesGate = null;
    await tester.pumpAndSettle();
    expect(find.text('message number 3'), findsOneWidget);
  });

  testWidgets('and when it cannot be reached', (tester) async {
    port
      ..setThread(ref, thread(3, 1))
      ..local.add(kThreadId);
    server.failures['/${MessagingService.name}/ListMessages'] =
        const NetworkException('offline');
    await pump(tester);
    expect(find.text('message number 3'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
  });
}
