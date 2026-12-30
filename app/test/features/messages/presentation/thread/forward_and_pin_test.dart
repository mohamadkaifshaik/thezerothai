import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/message_actions.dart';
import 'package:dzeroth/features/messages/domain/message_pins.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/domain/groups_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/thread/forward_messages.dart';
import 'package:dzeroth/features/messages/presentation/thread/message_menu.dart';
import 'package:dzeroth/features/messages/presentation/thread/message_selection.dart';
import 'package:dzeroth/features/messages/presentation/thread/pinned_bar.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_bubble.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/fixtures/thread_test_support.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';
import '../../groups/fake_group_chats.dart';

/// Forwarding and pinning in the open chat (messages plan P2.5): a one-to-one
/// chat and a group.
void main() {
  final now = DateTime.now();
  DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));
  String id(int n) => n.toRadixString(16).padLeft(32, '0');

  late FakeEncryptedMessaging port;
  late FakeGroupChats groups;
  late EncryptedThread thread;

  Future<void> open(
    WidgetTester tester, {
    bool inGroup = false,
    bool encrypted = true,
    bool infoAdminsOnly = false,
    bool admin = true,
    Set<String> flags = const {kFeatureMessageForward, kFeatureMessagePin},
    List<PinnedMessage> pinned = const [],
  }) async {
    port = FakeEncryptedMessaging();
    addTearDown(port.dispose);
    thread = EncryptedThread(
      conversationId: kThreadId,
      pinned: inGroup ? const [] : pinned,
      security: const ConversationSecurity(
        state: ConversationEncryptionState.ready,
      ),
      entries: [
        DecryptedMessage(id: id(3), at: ago(1), mine: true, text: 'three'),
        DecryptedMessage(
          id: id(2),
          at: ago(2),
          mine: false,
          text: 'two',
          forwarded: true,
        ),
        DecryptedMessage(id: id(1), at: ago(3), mine: true, text: 'one'),
      ],
    );
    port.setThread(ThreadRef.conversation(kThreadId), thread);
    groups = FakeGroupChats()
      ..pins = inGroup ? pinned : const []
      ..stored = [aGroup(encrypted: true)]
      ..thread = GroupThread(
        group: aGroup(encrypted: encrypted, admin: admin)
          ..infoAdminsOnly = infoAdminsOnly,
        items: [
          textItem(id(1), 'one', from: kOwnId, at: ago(3)),
          GroupThreadItem(
            message: textItem(id(2), 'two', at: ago(2)).message,
            kind: GroupItemKind.text,
            text: 'two',
            forwarded: true,
          ),
          textItem(id(3), 'three', from: kOwnId, at: ago(1)),
        ],
        queue: GroupQueue(
          messages: [
            GroupOutgoing(
              localId: 'l1',
              text: 'four',
              forwarded: true,
              at: ago(0),
              progress: SendProgress.waiting,
            ),
          ],
        ),
      );
    final server = MessagingFlowRig.serverWithConversation();
    server.conversations[kThreadId]!
      ..encryption = encrypted
          ? ConversationEncryption.CONVERSATION_ENCRYPTION_MLS
          : ConversationEncryption.CONVERSATION_ENCRYPTION_NONE
      ..state = ConversationState.CONVERSATION_STATE_ACCEPTED;
    server.messages[kThreadId] = [];
    final rig = MessagingFlowRig(
      server: server,
      flags: {'messaging', 'graph', kFeatureE2eeDm, kFeatureGroups, ...flags},
    );
    await rig.pump(
      tester,
      location: inGroup
          ? AppRouter.groupPath(kGroupId)
          : AppRouter.messagePath(kThreadId),
      size: const Size(1200, 900),
      encrypted: port,
      device: FakeEncryptionDevice(),
      extraProviders: [RepositoryProvider<GroupChats>.value(value: groups)],
    );
  }

  /// The bubble's text, not the same words in a bar over it.
  Finder bubble(String text) => find
      .descendant(of: find.byType(MessageBubble), matching: find.text(text))
      .last;

  Future<void> openMenu(WidgetTester tester, String text) async {
    await tester.longPress(bubble(text));
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, MessageAction action) async {
    await tester.tap(find.byKey(messageActionKey(action)));
    await tester.pumpAndSettle();
  }

  for (final inGroup in [false, true]) {
    final chat = inGroup ? 'group' : 'one-to-one';

    testWidgets('$chat: forward to a chat and a group', (tester) async {
      await open(tester, inGroup: inGroup);
      await openMenu(tester, 'two');
      await choose(tester, MessageAction.forward);
      expect(
        tester
            .widget<AppPillButton>(find.byKey(ForwardPicker.sendKey))
            .onPressed,
        isNull,
        reason: 'nothing chosen',
      );
      await tester.tap(find.byKey(ValueKey('forward-$kThreadId')));
      await tester.tap(find.byKey(ValueKey('forward-$kGroupId')));
      await tester.pump();
      await tester.tap(find.byKey(ForwardPicker.sendKey));
      await tester.pumpAndSettle();
      expect(port.sent.single.text, 'two');
      expect(port.sentForwarded, {port.sent.single.localId});
      expect(groups.calls, contains('forward $kGroupId two'));
      expect(find.text('Forwarded'), findsWidgets);
    });

    testWidgets('$chat: selected messages are forwarded oldest first', (
      tester,
    ) async {
      await open(tester, inGroup: inGroup);
      await openMenu(tester, 'three');
      await choose(tester, MessageAction.select);
      await tester.tap(bubble('one'), warnIfMissed: false);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(MessageSelectionBar.forwardKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('forward-$kThreadId')));
      await tester.pump();
      await tester.tap(find.byKey(ForwardPicker.sendKey));
      await tester.pumpAndSettle();
      expect([for (final s in port.sent) s.text], ['one', 'three']);
      expect(find.byKey(MessageSelectionBar.closeKey), findsNothing);
    });

    testWidgets('$chat: pin, and unpin what is pinned', (tester) async {
      await open(
        tester,
        inGroup: inGroup,
        pinned: [PinnedMessage(messageId: id(1), line: 'the plan')],
      );
      await openMenu(tester, 'two');
      expect(find.byKey(messageActionKey(MessageAction.unpin)), findsNothing);
      await choose(tester, MessageAction.pin);
      await openMenu(tester, 'one');
      expect(find.byKey(messageActionKey(MessageAction.pin)), findsNothing);
      await choose(tester, MessageAction.unpin);
      if (inGroup) {
        expect(
          groups.calls,
          containsAllInOrder(['pin ${id(2)}', 'unpin ${id(1)}']),
        );
      } else {
        expect(port.pins, [
          (kThreadId, id(2), true),
          (kThreadId, id(1), false),
        ]);
      }
    });

    testWidgets('$chat: without the flags neither is offered; pins of others '
        'show all the same', (tester) async {
      await open(
        tester,
        inGroup: inGroup,
        flags: const {},
        pinned: [PinnedMessage(messageId: id(1), line: 'the plan')],
      );
      expect(find.text('the plan'), findsOneWidget);
      await openMenu(tester, 'two');
      expect(find.byKey(messageActionKey(MessageAction.copy)), findsOneWidget);
      expect(find.byKey(messageActionKey(MessageAction.forward)), findsNothing);
      expect(find.byKey(messageActionKey(MessageAction.pin)), findsNothing);
    });
  }

  testWidgets('one-to-one: a pin that comes while the chat is open shows', (
    tester,
  ) async {
    await open(tester);
    expect(find.byKey(PinnedBar.barKey), findsNothing);
    port.setThread(
      ThreadRef.conversation(kThreadId),
      EncryptedThread(
        conversationId: kThreadId,
        security: thread.security,
        entries: thread.entries,
        pinned: [PinnedMessage(messageId: id(1), line: 'the plan')],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('the plan'), findsOneWidget);
  });

  testWidgets('a group that is not encrypted has neither', (tester) async {
    await open(tester, inGroup: true, encrypted: false);
    await openMenu(tester, 'two');
    expect(find.byKey(messageActionKey(MessageAction.copy)), findsOneWidget);
    expect(find.byKey(messageActionKey(MessageAction.forward)), findsNothing);
    expect(find.byKey(messageActionKey(MessageAction.pin)), findsNothing);
  });

  testWidgets('a group whose info only admins change: only they pin', (
    tester,
  ) async {
    await open(tester, inGroup: true, infoAdminsOnly: true, admin: false);
    await openMenu(tester, 'two');
    expect(find.byKey(messageActionKey(MessageAction.forward)), findsOneWidget);
    expect(find.byKey(messageActionKey(MessageAction.pin)), findsNothing);
  });

  for (final inGroup in [false, true]) {
    testWidgets('a forwarded message says so, to a screen reader too '
        '(group: $inGroup)', (tester) async {
      await open(tester, inGroup: inGroup);
      // The group has one more, still on its way.
      final n = inGroup ? 2 : 1;
      expect(find.text(kMessageForwardedLabel), findsNWidgets(n));
      expect(find.bySemanticsLabel(RegExp('two.*, forwarded')), findsOneWidget);
    });
  }

  testWidgets('no more than five chats at once', (tester) async {
    List<ForwardTarget>? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            child: const Text('open'),
            onPressed: () async => chosen = await showDialog(
              context: context,
              builder: (_) => Dialog(
                child: ForwardPicker(
                  targets: [
                    for (var i = 0; i < 7; i++)
                      ForwardTarget(
                        scope: ChatScope.conversation('c$i'),
                        name: 'Chat $i',
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 6; i++) {
      await tester.tap(find.byKey(ValueKey('forward-c$i')));
      await tester.pump();
    }
    expect(find.text('Up to 5 chats at once'), findsOneWidget);
    await tester.tap(find.byKey(ForwardPicker.sendKey));
    await tester.pumpAndSettle();
    expect([for (final t in chosen!) t.id], ['c0', 'c1', 'c2', 'c3', 'c4']);
  });

  testWidgets('the bar goes from one pinned message to the next, and starts '
      'again with a new one', (tester) async {
    final opened = <String>[];
    Future<void> show(List<String> ids) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PinnedBar(
            pinned: [
              for (final i in ids) PinnedMessage(messageId: i, line: 'line $i'),
            ],
            onOpen: opened.add,
          ),
        ),
      ),
    );
    await show(['a', 'b']);
    expect(find.text('Pinned message 1 of 2'), findsOneWidget);
    expect(
      tester.getSize(find.byKey(PinnedBar.barKey)).height,
      greaterThanOrEqualTo(48),
    );
    await tester.tap(find.byKey(PinnedBar.barKey));
    await tester.pump();
    expect(find.text('line b'), findsOneWidget);
    await show(['c', 'a', 'b']);
    expect(find.text('line c'), findsOneWidget);
    await show(['c']);
    expect(find.text('Pinned message'), findsOneWidget);
    await tester.tap(find.byKey(PinnedBar.barKey));
    expect(opened, ['a', 'c']);
    await show([]);
    expect(find.byKey(PinnedBar.barKey), findsNothing);
  });
}
