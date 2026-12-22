import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/message_controls.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_timer_sheet.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/fixtures/thread_test_support.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';

/// More disappearing-message timers (messages plan P3.3).
void main() {
  test(
    'the timers offered: more with the flag, always the one that is set',
    () {
      expect(messageTimerChoices(current: 0), kMessageTimerChoices);
      expect(messageTimerChoices(current: 0, more: true), [
        0,
        3600,
        28800,
        86400,
        604800,
        2592000,
        7776000,
      ]);
      expect(messageTimerChoices(current: 3600), [
        0,
        3600,
        86400,
        604800,
        7776000,
      ]);
      // One of an app to come.
      expect(messageTimerChoices(current: 300, more: true)[1], 300);
    },
  );

  test('each has its own name', () {
    expect(
      [
        for (final t in messageTimerChoices(current: 300, more: true))
          messageTimerLabel(t),
      ],
      [
        'Off',
        '5 minutes',
        '1 hour',
        '8 hours',
        '24 hours',
        '7 days',
        '30 days',
        '90 days',
      ],
    );
    expect(messageTimerLabel(60), '1 minute');
  });

  Future<FakeEncryptedMessaging> open(
    WidgetTester tester, {
    bool encrypted = true,
    Set<String> flags = const {kFeatureTimerChoices},
    int current = 0,
  }) async {
    final port = FakeEncryptedMessaging()..timers[kThreadId] = current;
    addTearDown(port.dispose);
    port.setThread(
      ThreadRef.conversation(kThreadId),
      EncryptedThread(
        conversationId: kThreadId,
        security: const ConversationSecurity(
          state: ConversationEncryptionState.ready,
        ),
        entries: [
          DecryptedMessage(
            id: '1' * 32,
            at: DateTime.now(),
            mine: true,
            text: 'one',
          ),
        ],
      ),
    );
    final server = MessagingFlowRig.serverWithConversation();
    if (encrypted) {
      server.conversations[kThreadId]!.encryption =
          ConversationEncryption.CONVERSATION_ENCRYPTION_MLS;
      server.messages[kThreadId] = [];
    }
    await MessagingFlowRig(
      server: server,
      flags: {'messaging', 'graph', if (encrypted) kFeatureE2eeDm, ...flags},
    ).pump(
      tester,
      location: AppRouter.messagePath(kThreadId),
      size: const Size(400, 640),
      encrypted: encrypted ? port : null,
      device: encrypted ? FakeEncryptionDevice() : null,
    );
    await tester.tap(find.byTooltip('Conversation info'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(kMessageTimerTitle));
    await tester.pumpAndSettle();
    expect(find.byType(MessageTimerSheet), findsOneWidget);
    return port;
  }

  Finder choice(int ttl) => find.byKey(ValueKey('message-timer-$ttl'));

  testWidgets('an encrypted chat is given one hour, on a small screen', (
    tester,
  ) async {
    final port = await open(tester);
    expect(find.textContaining(kMessageTimerStarts), findsOneWidget);
    await tester.tap(choice(3600));
    await tester.pumpAndSettle();
    expect(port.controlCalls.single, ('timer', kThreadId, '3600', ''));
    expect(find.text('New messages disappear after 1 hour'), findsOneWidget);
  });

  testWidgets('one that was refused is not said to be set', (tester) async {
    final port = await open(tester);
    port.controlResult = MessageControlResult.unavailable;
    await tester.tap(choice(3600));
    await tester.pumpAndSettle();
    expect(find.textContaining('New messages disappear'), findsNothing);
    expect(find.textContaining("Couldn't do that right now"), findsOneWidget);
  });

  testWidgets('without the flag the four, and the one the other side set', (
    tester,
  ) async {
    await open(tester, flags: const {}, current: 28800);
    expect(choice(3600), findsNothing);
    expect(tester.widget<ListTile>(choice(28800)).selected, isTrue);
    expect(find.textContaining(kMessageTimerStarts), findsNothing);
  });

  testWidgets('a chat that is not encrypted keeps the four', (tester) async {
    await open(tester, encrypted: false);
    expect(choice(86400), findsOneWidget);
    expect(choice(3600), findsNothing);
  });
}
