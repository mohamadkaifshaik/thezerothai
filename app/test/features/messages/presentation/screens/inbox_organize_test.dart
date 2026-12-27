import 'dart:async';

import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/domain/chat_settings.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_inbox_row.dart';
import 'package:dzeroth/features/messages/presentation/conversations_screen.dart';
import 'package:dzeroth/features/messages/presentation/widgets/chat_row_actions.dart';
import 'package:dzeroth/features/messages/presentation/widgets/inbox_chat_row.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.connect.spec.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../../support/fakes/fake_key_server.dart' show keyServerError;
import '../../../../support/fixtures/messages_tablet_fixtures.dart';
import '../../../../support/helpers/ui_tooltip_finder.dart';
import '../../../../support/rigs/messaging_flow_rig.dart';
import '../../groups/fake_group_chats.dart';

/// Pinned, archived and muted chats (messages plan P1.2, `inbox_organize`).
void main() {
  final trip = 'ab12' * 8;
  const update = '/${MessagingService.name}/UpdateChatSettings';
  const phone = Size(390, 844);
  const desktop = Size(1440, 900);

  Future<(MessagingFlowRig, FakeGroupChats)> open(
    WidgetTester tester, {
    Size size = phone,
    bool on = true,
    double textScale = 1,
    TextDirection textDirection = TextDirection.ltr,
    String location = AppRouter.messagesPath,
    void Function(FakeMessagingServer server, FakeGroupChats chats)? before,
  }) async {
    final chats = FakeGroupChats()
      ..groups.add(
        aGroup(
          id: trip,
          name: 'Trip',
          lastAt: DateTime.now().add(const Duration(minutes: 1)),
        ),
      );
    final server = tabletServer();
    before?.call(server, chats);
    final rig = MessagingFlowRig(
      server: server,
      flags: {...kMessagesTabletFlags, 'groups', if (on) kFeatureInboxOrganize},
    );
    await rig.pump(
      tester,
      location: location,
      size: size,
      hoisted: true,
      textScale: textScale,
      textDirection: textDirection,
      extraProviders: [RepositoryProvider<GroupChats>.value(value: chats)],
    );
    await tester.pumpAndSettle();
    return (rig, chats);
  }

  Future<void> done(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  Finder chat(int n) => conversationRow(inboxId(n));
  final group = find.widgetWithText(GroupInboxRow, 'Trip');
  final archived = find.widgetWithText(AppFilterPill, 'Archived');
  Future<void> choose(WidgetTester tester, String filter) async {
    final pill = find.widgetWithText(AppFilterPill, filter);
    await tester.ensureVisible(pill);
    await tester.pumpAndSettle();
    await tester.tap(pill);
    await tester.pumpAndSettle();
  }

  Finder marker(Finder row, Key key) =>
      find.descendant(of: row, matching: find.byKey(key));

  Future<void> pick(WidgetTester tester, Finder row, ChatAction action) async {
    await tester.longPress(row);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(action.key));
    await tester.pumpAndSettle();
  }

  List<String> order(WidgetTester tester) => [
    for (final e in find.byType(InboxChatRow).evaluate())
      (e.widget as InboxChatRow).title,
  ];

  testWidgets('off: rows have no menu, nothing is hidden and nothing is sent', (
    tester,
  ) async {
    final (rig, _) = await open(
      tester,
      on: false,
      before: (server, _) => server.conversations[inboxId(0)]!.settings =
          pb.ChatSettings(archived: true, pinned: true),
    );
    expect(chat(0), findsOneWidget);
    expect(marker(chat(0), InboxChatRow.pinnedMarkerKey), findsNothing);
    expect(archived, findsNothing);
    await tester.longPress(chat(0));
    await tester.pumpAndSettle();
    expect(find.byKey(ChatAction.archive.key), findsNothing);
    expect(find.byType(Dismissible), findsNothing);
    expect(rig.server.count(update), 0);
    await done(tester);
  });

  testWidgets('a swipe archives; the archive has it; Undo brings it back', (
    tester,
  ) async {
    final (rig, _) = await open(tester);
    await tester.drag(chat(0), const Offset(-250, 0));
    await tester.pumpAndSettle();
    expect(chat(0), findsNothing);
    expect(rig.server.settingChanges.single.archived, isTrue);
    expect(rig.server.settingChanges.single.hasPinned(), isFalse);
    expect(find.text('Chat archived'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(chat(0), findsOneWidget);
    expect(rig.server.settingChanges.last.archived, isFalse);
    await done(tester);
  });

  testWidgets('the archive holds chats and groups, and gives them back', (
    tester,
  ) async {
    final (rig, chats) = await open(tester);
    await pick(tester, chat(0), ChatAction.archive);
    await pick(tester, group, ChatAction.archive);
    expect(group, findsNothing);
    expect(chats.calls, contains('settings a'));
    await choose(tester, 'Archived');
    expect(rig.stack.last, AppRouter.messageArchivedPath);
    expect(find.text(kArchivedChatsNote), findsOneWidget);
    expect(chat(0), findsOneWidget);
    expect(group, findsOneWidget);
    expect(chat(1), findsNothing);

    // Nothing to pin in the archive.
    await tester.longPress(chat(0));
    await tester.pumpAndSettle();
    expect(find.byKey(ChatAction.pin.key), findsNothing);
    await tester.tap(find.byKey(ChatAction.unarchive.key));
    await tester.pumpAndSettle();
    expect(chat(0), findsNothing);
    await pick(tester, group, ChatAction.unarchive);
    expect(find.text('No archived chats'), findsOneWidget);
    // Another filter leaves the archive, and is the one chosen.
    await choose(tester, 'Groups');
    expect(rig.path, AppRouter.messagesPath);
    expect(chat(0), findsNothing);
    expect(group, findsOneWidget);
    await choose(tester, 'All');
    expect(chat(0), findsOneWidget);
    expect(group, findsOneWidget);
    await done(tester);
  });

  testWidgets('a search by name in the inbox finds an archived chat', (
    tester,
  ) async {
    final (rig, _) = await open(tester);
    final name = rig.server.conversations[inboxId(0)]!.peer;
    await pick(tester, chat(0), ChatAction.archive);
    await tester.tap(find.byUiTooltip('Search people and groups'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, name.handle);
    await tester.pumpAndSettle();
    expect(chat(0), findsOneWidget);
    await done(tester);
  });

  testWidgets('every chat archived: the inbox is empty, not broken', (
    tester,
  ) async {
    await open(
      tester,
      before: (server, chats) {
        for (final c in server.conversations.values) {
          c.settings = pb.ChatSettings(archived: true);
        }
        chats.groups.single.settings = pb.ChatSettings(archived: true);
      },
    );
    expect(find.text('Welcome to your inbox'), findsOneWidget);
    await choose(tester, 'Archived');
    expect(chat(0), findsOneWidget);
    await done(tester);
  });

  testWidgets('a pin goes first and is marked, for a chat and a group', (
    tester,
  ) async {
    await open(tester);
    final before = order(tester);
    await pick(tester, chat(1), ChatAction.pin);
    expect(order(tester).first, isNot(before.first));
    expect(marker(chat(1), InboxChatRow.pinnedMarkerKey), findsOneWidget);
    await pick(tester, group, ChatAction.pin);
    expect(marker(group, InboxChatRow.pinnedMarkerKey), findsOneWidget);
    expect(order(tester).first, 'Trip');
    await pick(tester, chat(1), ChatAction.unpin);
    expect(marker(chat(1), InboxChatRow.pinnedMarkerKey), findsNothing);
    await done(tester);
  });

  testWidgets('a refused pin is put back and says why', (tester) async {
    final (rig, chats) = await open(tester);
    connect.ConnectException limit() => keyServerError(
      connect.Code.failedPrecondition,
      common.ErrorReason.ERROR_REASON_LIMIT_REACHED,
      metadata: {'limit': 'pinned_chats'},
    );
    rig.server.failures[update] = limit();
    await pick(tester, chat(0), ChatAction.pin);
    expect(marker(chat(0), InboxChatRow.pinnedMarkerKey), findsNothing);
    expect(
      find.text('You can pin up to $kMaxPinnedChats chats.'),
      findsOneWidget,
    );
    chats.failNext = StateError('offline');
    await pick(tester, group, ChatAction.pin);
    expect(marker(group, InboxChatRow.pinnedMarkerKey), findsNothing);
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    await done(tester);
  });

  testWidgets('a mute asks for how long; closing the choice changes nothing', (
    tester,
  ) async {
    final (rig, _) = await open(tester);
    await pick(tester, chat(0), ChatAction.mute);
    for (final (_, label) in kChatMuteChoices) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(rig.server.count(update), 0);

    await pick(tester, chat(0), ChatAction.mute);
    await tester.tap(find.text('For 8 hours'));
    await tester.pumpAndSettle();
    expect(rig.server.settingChanges.single.mute, ChatMute.CHAT_MUTE_8_HOURS);
    expect(marker(chat(0), InboxChatRow.mutedMarkerKey), findsOneWidget);
    await pick(tester, chat(0), ChatAction.unmute);
    expect(marker(chat(0), InboxChatRow.mutedMarkerKey), findsNothing);
    await done(tester);
  });

  testWidgets('an open chat mutes and unmutes too', (tester) async {
    final (rig, _) = await open(tester);
    await tester.tap(chat(0));
    await tester.pumpAndSettle();
    Future<void> menu(ChatAction action) async {
      await tester.tap(find.byTooltip('Conversation info'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action.label));
      await tester.pumpAndSettle();
    }

    await menu(ChatAction.mute);
    await tester.tap(find.text('Until I turn it back on'));
    await tester.pumpAndSettle();
    expect(rig.server.settingChanges.single.mute, ChatMute.CHAT_MUTE_ALWAYS);
    expect(find.text('Chat muted'), findsOneWidget);
    await menu(ChatAction.unmute);
    expect(rig.server.settingChanges.last.mute, ChatMute.CHAT_MUTE_OFF);
    await done(tester);
  });

  testWidgets('a mouse: right click, and the button it brings up', (
    tester,
  ) async {
    await open(tester, size: desktop);
    expect(find.byType(Dismissible), findsNothing);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(tester.getCenter(chat(0)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(OrganizedChatRow.moreKey));
    await tester.pumpAndSettle();
    expect(find.byKey(ChatAction.pin.key), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    await tester.tapAt(
      tester.getCenter(chat(0)),
      buttons: kSecondaryButton,
      kind: PointerDeviceKind.mouse,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ChatAction.archive.key));
    await tester.pumpAndSettle();
    expect(chat(0), findsNothing);
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('the keyboard: Shift+F10 on a focused row', (tester) async {
    await open(tester, size: desktop);
    final row = find.descendant(of: chat(0), matching: find.byType(InkWell));
    Focus.of(
      tester.element(
        find.descendant(of: row, matching: find.byType(ConstrainedBox)).first,
      ),
    ).requestFocus();
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    await tester.pumpAndSettle();
    expect(find.byKey(ChatAction.pin.key), findsOneWidget);
    await done(tester);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  testWidgets('a screen reader has the actions on the row', (tester) async {
    final (rig, _) = await open(tester);
    final node = tester.getSemantics(
      find.descendant(of: chat(0), matching: find.byType(InboxChatRow)),
    );
    tester.binding.renderViews.first.owner!.semanticsOwner!.performAction(
      node.id,
      SemanticsAction.customAction,
      CustomSemanticsAction.getIdentifier(
        const CustomSemanticsAction(label: kChatArchiveLabel),
      ),
    );
    await tester.pumpAndSettle();
    expect(rig.server.settingChanges.single.archived, isTrue);
    await done(tester);
  });

  for (final direction in TextDirection.values) {
    testWidgets('320 dp at twice the text, ${direction.name}: it all fits', (
      tester,
    ) async {
      await open(
        tester,
        size: const Size(320, 640),
        textScale: 2,
        textDirection: direction,
        before: (server, _) => server.conversations[inboxId(0)]!.settings =
            pb.ChatSettings(archived: true),
      );
      expect(archived, findsOneWidget);
      await tester.longPress(group);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ChatAction.mute.key));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await done(tester);
    });
  }

  testWidgets('the archive opens beside the open chat on a tablet, and needs '
      'the flag', (tester) async {
    final (rig, _) = await open(
      tester,
      size: const Size(1024, 768),
      location: AppRouter.messageArchivedPath,
      before: (server, _) => server.conversations[inboxId(0)]!.settings =
          pb.ChatSettings(archived: true),
    );
    await tester.tap(chat(0));
    await tester.pumpAndSettle();
    expect(rig.path, AppRouter.messagePath(inboxId(0)));
    expect(find.text(kArchivedChatsNote), findsOneWidget);
    await done(tester);

    final (off, _) = await open(
      tester,
      on: false,
      location: AppRouter.messageArchivedPath,
    );
    expect(off.path, AppRouter.messagesPath);
    await done(tester);
  });

  test('a timed mute ends by itself; the shown change is the server\'s', () {
    final now = DateTime.now().toUtc();
    final until = Timestamp.fromDateTime(now);
    expect(
      chatMuted(pb.ChatSettings(muted: true, mutedUntil: until), now),
      isFalse,
    );
    expect(
      chatMuted(
        pb.ChatSettings(muted: true, mutedUntil: until),
        now.subtract(const Duration(seconds: 1)),
      ),
      isTrue,
    );
    expect(chatMuted(pb.ChatSettings(muted: true), now), isTrue);
    expect(chatMuted(pb.ChatSettings(), now), isFalse);

    final pinned = pb.ChatSettings(pinned: true);
    const archive = ChatSettingsChange(archived: true);
    expect(
      archive.applied(pinned),
      pb.ChatSettings(pinned: false, archived: true),
    );
    expect(
      const ChatSettingsChange(pinned: true).applied(archive.applied(pinned)),
      pb.ChatSettings(pinned: true, archived: false),
    );
  });

  testWidgets('Undo before the archive is answered still wins', (tester) async {
    final (rig, _) = await open(tester);
    final gate = rig.server.settingsGate = Completer<void>();
    await tester.drag(chat(0), const Offset(-250, 0));
    await tester.pumpAndSettle();
    expect(chat(0), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(chat(0), findsOneWidget, reason: 'back at once');
    expect(rig.server.settingChanges, hasLength(1), reason: 'one at a time');
    gate.complete();
    await tester.pumpAndSettle();
    expect(rig.server.settingChanges.map((c) => c.archived), [true, false]);
    expect(chat(0), findsOneWidget);
    await done(tester);
  });
}
