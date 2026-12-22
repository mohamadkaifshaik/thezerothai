import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/message_actions.dart';
import 'package:dzeroth/features/messages/domain/message_controls.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/presentation/thread/message_menu.dart';
import 'package:dzeroth/features/messages/presentation/thread/message_selection.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';
import '../../../../support/fixtures/messages_tablet_fixtures.dart';
import '../../../../support/fixtures/thread_test_support.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';
import '../../groups/fake_group_chats.dart';

/// Selecting messages, copying and deleting them, and the keys of an open chat
/// (messages plan P1.5), in an encrypted one-to-one chat and in a group.
void main() {
  final now = DateTime.now();
  DateTime ago(int minutes) => now.subtract(Duration(minutes: minutes));
  String id(int n) => n.toRadixString(16).padLeft(32, '0');

  late List<MethodCall> clipboard;
  late List<String> sensitive;
  var sensitiveChannel = true;

  void mockClipboards(WidgetTester tester) {
    clipboard = [];
    sensitive = [];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboard.add(call);
      return null;
    });
    const channel = MethodChannel('dzeroth/clipboard');
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (!sensitiveChannel) throw MissingPluginException();
      sensitive.add(call.arguments as String);
      return null;
    });
    addTearDown(() {
      messenger
        ..setMockMethodCallHandler(SystemChannels.platform, null)
        ..setMockMethodCallHandler(channel, null);
      sensitiveChannel = true;
    });
  }

  Future<FakeEncryptedMessaging> oneToOne(WidgetTester tester) async {
    mockClipboards(tester);
    final port = FakeEncryptedMessaging();
    addTearDown(port.dispose);
    port.setThread(
      ThreadRef.conversation(kThreadId),
      EncryptedThread(
        conversationId: kThreadId,
        security: const ConversationSecurity(
          state: ConversationEncryptionState.ready,
        ),
        entries: [
          DecryptedMessage(id: id(3), at: ago(1), mine: true, text: 'three'),
          DecryptedMessage(id: id(2), at: ago(2), mine: false, text: 'two'),
          DecryptedMessage(id: id(1), at: ago(3), mine: true, text: 'one'),
        ],
      ),
    );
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
    return port;
  }

  Future<FakeGroupChats> group(
    WidgetTester tester, {
    bool encrypted = false,
    List<GroupThreadItem>? items,
  }) async {
    mockClipboards(tester);
    final chats = FakeGroupChats()
      ..thread = GroupThread(
        group: aGroup(encrypted: encrypted),
        items:
            items ??
            [
              textItem(id(1), 'one', from: kOwnId, at: ago(3)),
              textItem(id(2), 'two', at: ago(2)),
              textItem(id(3), 'three', from: kOwnId, at: ago(1)),
            ],
      );
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildAppTheme(brightness: Brightness.light),
        home: BlocProvider.value(
          value: cubit..load(),
          child: GroupThreadScreen(
            ownUserId: kOwnId,
            onOpenInfo: () {},
            onBack: () {},
            now: DateTime.now,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return chats;
  }

  Future<void> menu(WidgetTester tester, String text, MessageAction a) async {
    await tester.longPress(find.text(text));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(messageActionKey(a)));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Key key) async {
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  const deleteForMe = ValueKey('delete-messages-deleteForMe');
  const deleteForEveryone = ValueKey('delete-messages-deleteForEveryone');

  void both(
    String name,
    Future<void> Function(WidgetTester) open, {
    required bool private,
  }) {
    testWidgets('$name: select two, copy them oldest first with their '
        'names', (tester) async {
      await open(tester);
      await menu(tester, 'three', MessageAction.select);
      expect(find.byKey(MessageSelectionBar.closeKey), findsOneWidget);
      await tester.tap(find.text('one'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);
      await tap(tester, MessageSelectionBar.copyKey);
      expect(find.text(kMessageTimerCopied), findsOneWidget);
      expect(find.byKey(MessageSelectionBar.closeKey), findsNothing);
      const text = 'You: one\nYou: three';
      if (private) {
        expect(sensitive, [text]);
        expect(clipboard, isEmpty);
      } else {
        expect(sensitive, isEmpty);
        expect(clipboard.single.arguments, {'text': text});
      }
    });

    testWidgets('$name: Escape and back leave the selection, not the chat', (
      tester,
    ) async {
      await open(tester);
      await menu(tester, 'two', MessageAction.select);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(MessageSelectionBar.closeKey), findsNothing);
      await menu(tester, 'two', MessageAction.select);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(MessageSelectionBar.closeKey), findsNothing);
      expect(find.text('two'), findsOneWidget);
      // The last one taken out ends it too.
      await menu(tester, 'two', MessageAction.select);
      await tester.tap(find.text('two'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.byKey(MessageSelectionBar.closeKey), findsNothing);
    });

    testWidgets("$name: for everyone only when all are the person's own", (
      tester,
    ) async {
      await open(tester);
      await menu(tester, 'one', MessageAction.select);
      await tester.tap(find.text('two'), warnIfMissed: false);
      await tester.pumpAndSettle();
      await tap(tester, MessageSelectionBar.deleteKey);
      expect(find.text('Delete 2 messages?'), findsOneWidget);
      expect(find.byKey(deleteForMe), findsOneWidget);
      expect(find.byKey(deleteForEveryone), findsNothing);
    });

    testWidgets('$name: the up arrow edits the newest own message; not with '
        'text in the field', (tester) async {
      await open(tester);
      final field = find.byType(TextField);
      await tester.tap(field);
      await tester.enterText(field, 'draft');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(find.text(kEditingMessageTitle), findsNothing);
      await tester.enterText(field, '');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(find.text(kEditingMessageTitle), findsOneWidget);
      expect(tester.widget<TextField>(field).controller!.text, 'three');
    });
  }

  both('an encrypted chat', oneToOne, private: true);
  both('a group', group, private: false);
  both(
    'an encrypted group',
    (tester) => group(tester, encrypted: true),
    private: true,
  );

  testWidgets('one message is copied as it is; without the Android side the '
      'plain clipboard is used', (tester) async {
    sensitiveChannel = false;
    await oneToOne(tester);
    await menu(tester, 'two', MessageAction.copy);
    expect(clipboard.single.arguments, {'text': 'two'});
  });

  testWidgets('an encrypted chat: delete for me and for everyone', (
    tester,
  ) async {
    final port = await oneToOne(tester);
    await menu(tester, 'one', MessageAction.select);
    await tester.tap(find.text('two'), warnIfMissed: false);
    await tester.pumpAndSettle();
    await tap(tester, MessageSelectionBar.deleteKey);
    await tap(tester, deleteForMe);
    expect(port.calls.where((c) => c == 'deleteForMe'), hasLength(2));

    await menu(tester, 'three', MessageAction.select);
    await tap(tester, MessageSelectionBar.deleteKey);
    await tap(tester, deleteForEveryone);
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(port.calls, contains('deleteForEveryone'));
  });

  testWidgets('a group: delete for me takes it from the screen, and a reply '
      'to it says it is gone', (tester) async {
    final chats = await group(
      tester,
      encrypted: true,
      items: [
        textItem(id(1), 'one', at: ago(3)),
        textItem(id(2), 'two', at: ago(2)),
        GroupThreadItem(
          message: textItem(id(3), 'three', at: ago(1)).message,
          kind: GroupItemKind.text,
          text: 'three',
          replyToMessageId: id(1),
        ),
      ],
    );
    expect(find.text('one'), findsNWidgets(2)); // the message and the quote
    await tester.longPress(find.text('one').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(messageActionKey(MessageAction.deleteForMe)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(chats.calls, contains('deleteForMe ${id(1)}'));
    expect(find.text('one'), findsNothing);
    expect(find.text('two'), findsOneWidget);

    // A new visit still leaves it out.
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    await cubit.load();
    expect(cubit.state.hidden, {id(1)});
  });

  testWidgets('a group: what cannot be deleted says why and stays', (
    tester,
  ) async {
    final chats = await group(tester);
    await menu(tester, 'one', MessageAction.select);
    await tester.tap(find.text('three'), warnIfMissed: false);
    await tester.pumpAndSettle();
    chats.failNext = StateError('no');
    await tap(tester, MessageSelectionBar.deleteKey);
    await tap(tester, deleteForMe);
    expect(find.text('one'), findsOneWidget);
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    // It stopped there.
    expect(chats.calls.where((c) => c.startsWith('deleteForMe')), hasLength(1));
  });

  testWidgets('Alt+Down and Alt+Up open the next and the previous chat', (
    tester,
  ) async {
    final rig = MessagingFlowRig(
      server: tabletServer(),
      flags: kMessagesTabletFlags,
    );
    await rig.pump(
      tester,
      location: AppRouter.messagePath(inboxId(1)),
      size: const Size(1024, 768),
      hoisted: true,
    );
    await tester.pumpAndSettle();
    Future<void> alt(LogicalKeyboardKey key) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(key);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
    }

    await alt(LogicalKeyboardKey.arrowDown);
    expect(rig.path, AppRouter.messagePath(inboxId(2)));
    await alt(LogicalKeyboardKey.arrowUp);
    await alt(LogicalKeyboardKey.arrowUp);
    expect(rig.path, AppRouter.messagePath(inboxId(0)));
    // The first one: nothing before it.
    await alt(LogicalKeyboardKey.arrowUp);
    expect(rig.path, AppRouter.messagePath(inboxId(0)));
    // Not without Alt.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(rig.path, AppRouter.messagePath(inboxId(0)));
    await tester.pumpWidget(const SizedBox());
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
