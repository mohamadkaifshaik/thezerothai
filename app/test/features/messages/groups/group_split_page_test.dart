import 'dart:async';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/router/main_shell.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_rail.dart';
import 'package:dzeroth/core/widgets/shell/shell_geometry.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_copy.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_inbox_row.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_side_boxes.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/groups/presentation/new_group_screen.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_input_bar.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fixtures/messages_tablet_fixtures.dart';
import '../../../support/rigs/messaging_flow_rig.dart';
import 'fake_group_chats.dart';

/// Roadmap P1-3 (B2, B3): the group pages are pages of the Messages split,
/// as a one-to-one thread is. Phones keep a full-screen page; from 840 dp the
/// rail and the inbox list stay beside the group, with its row selected; from
/// 1200 dp the group is inside the desktop shell. The group composer is the
/// shared [MessageInputBar].
void main() {
  final trip = 'ab12' * 8;
  // Newer than every conversation: the group rows sort to the top.
  final recent = DateTime.now().add(const Duration(minutes: 1));
  final team = 'cd34' * 8;
  const flags = {...kMessagesTabletFlags, 'groups'};

  Future<(MessagingFlowRig, FakeGroupChats)> open(
    WidgetTester tester, {
    required String location,
    double width = 1024,
  }) async {
    final chats = FakeGroupChats()
      ..groups.addAll([
        aGroup(id: trip, name: 'Trip', lastAt: recent),
        aGroup(id: team, name: 'Team', lastAt: recent),
      ])
      ..thread = GroupThread(
        group: aGroup(id: trip),
        items: const [],
      );
    final rig = MessagingFlowRig(server: tabletServer(), flags: flags);
    await rig.pump(
      tester,
      location: location,
      size: Size(width, 900),
      hoisted: true,
      extraProviders: [RepositoryProvider<GroupChats>.value(value: chats)],
    );
    return (rig, chats);
  }

  Future<void> done(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  Finder groupRow(String name) =>
      inMessagesPane(find.widgetWithText(GroupInboxRow, name));

  Finder shellAround(Type page) =>
      find.ancestor(of: find.byType(page), matching: find.byType(MainShell));

  testWidgets('1024: the group beside the rail and the inbox, its row '
      'selected', (tester) async {
    await open(tester, location: AppRouter.groupPath(trip));

    expect(find.byType(GroupThreadScreen), findsOneWidget);
    expect(shellAround(GroupThreadScreen), findsOneWidget);
    expect(find.byType(AppNavRail), findsOneWidget);
    expect(findMessagesPane(), findsOneWidget);
    expect(tester.widget<GroupInboxRow>(groupRow('Trip')).selected, isTrue);
    expect(tester.widget<GroupInboxRow>(groupRow('Team')).selected, isFalse);
    // The group is the detail: after the rail and the list.
    final list = ShellGeometry.listPaneWidthFor(1024 - 80);
    expect(tester.getRect(find.byType(GroupThreadScreen)).left, 80 + list + 1);
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  testWidgets('1024: another group replaces the open one; the open row does '
      'nothing', (tester) async {
    final (rig, _) = await open(tester, location: AppRouter.messagesPath);
    await tester.tap(groupRow('Trip'));
    await tester.pumpAndSettle();
    expect(rig.stack, [AppRouter.messagesPath, AppRouter.groupPath(trip)]);

    await tester.tap(groupRow('Team'));
    await tester.pumpAndSettle();
    expect(rig.stack, [AppRouter.messagesPath, AppRouter.groupPath(team)]);
    expect(tester.widget<GroupInboxRow>(groupRow('Team')).selected, isTrue);

    await tester.tap(groupRow('Team'));
    await tester.pumpAndSettle();
    expect(rig.stack, [AppRouter.messagesPath, AppRouter.groupPath(team)]);
    await done(tester);
  });

  testWidgets('1024: New group is a dialog over the inbox', (tester) async {
    final (rig, _) = await open(tester, location: AppRouter.messagesPath);
    // No inline New group in the inbox any more.
    expect(inMessagesPane(find.text(kNewGroupTitle)), findsNothing);
    unawaited(rig.appRouter.router.push(AppRouter.groupNewPath));
    await tester.pumpAndSettle();

    expect(rig.stack, [AppRouter.messagesPath, AppRouter.groupNewPath]);
    expect(shellAround(NewGroupScreen), findsNothing);
    expect(find.byType(Dialog), findsOneWidget);
    expect(findMessagesPane(), findsOneWidget);
    await done(tester);
  });

  testWidgets('New message, Make a group, Create: the new group is open', (
    tester,
  ) async {
    final (rig, chats) = await open(tester, location: AppRouter.messagesPath);
    unawaited(rig.appRouter.router.push(AppRouter.messageNewPath));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Make a group'));
    await tester.pumpAndSettle();
    expect(rig.stack, [AppRouter.messagesPath, AppRouter.groupNewPath]);
    await tester.enterText(find.byType(TextField).first, 'Riders');
    await tester.tap(find.text('Sam Rivera'));
    await tester.pump();
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(chats.calls, contains('create Riders u-sam'));
    expect(rig.stack, [AppRouter.messagesPath, AppRouter.groupPath(kGroupId)]);
    await done(tester);
  });

  testWidgets('390: the group is a full-screen page with no shell', (
    tester,
  ) async {
    await open(tester, location: AppRouter.groupPath(trip), width: 390);

    expect(find.byType(GroupThreadScreen), findsOneWidget);
    expect(shellAround(GroupThreadScreen), findsNothing);
    expect(find.byType(AppNavRail), findsNothing);
    await done(tester);
  });

  testWidgets('1440: the group is inside the desktop shell beside the list, '
      'as a one-to-one thread is', (tester) async {
    await open(tester, location: AppRouter.groupPath(trip), width: 1440);

    expect(shellAround(GroupThreadScreen), findsOneWidget);
    expect(findMessagesPane(), findsOneWidget);
    expect(tester.widget<GroupInboxRow>(groupRow('Trip')).selected, isTrue);
    expect(tester.takeException(), isNull);
    await done(tester);
  });

  // Roadmap P1-8 (W4): a group lends its boxes to the side column, as a
  // one-to-one chat lends its peer's card, where the column sits beside the
  // list (from 1,580 dp).
  testWidgets('1600: the side column shows the group and its members', (
    tester,
  ) async {
    final (rig, _) = await open(
      tester,
      location: AppRouter.groupPath(trip),
      width: 1600,
    );

    final boxes = find.byType(GroupSideBoxes);
    expect(boxes, findsOneWidget);
    Finder inBoxes(String text) =>
        find.descendant(of: boxes, matching: find.text(text));
    expect(inBoxes('3 members'), findsOneWidget);
    expect(inBoxes('You'), findsOneWidget);
    expect(inBoxes('Ada'), findsOneWidget);
    expect(inBoxes('Sam'), findsOneWidget);
    expect(inBoxes('Admin'), findsOneWidget);
    // Right of the conversation.
    expect(
      tester.getRect(boxes).left,
      greaterThan(tester.getRect(find.byType(GroupThreadScreen)).right),
    );
    expect(tester.takeException(), isNull);

    await tester.tap(inBoxes(kGroupInfoTitle));
    await tester.pumpAndSettle();
    expect(rig.stack.last, AppRouter.groupInfoPath(trip));
    await done(tester);
  });

  testWidgets('1440: no side column beside the list, so no group boxes', (
    tester,
  ) async {
    await open(tester, location: AppRouter.groupPath(trip), width: 1440);
    expect(find.byType(GroupSideBoxes), findsNothing);
    await done(tester);
  });

  testWidgets('the group composer is the shared message bar', (tester) async {
    await open(tester, location: AppRouter.groupPath(trip));

    expect(
      find.descendant(
        of: find.byType(GroupThreadScreen),
        matching: find.byType(MessageInputBar),
      ),
      findsOneWidget,
    );
    expect(find.byKey(MessageInputBar.fieldKey), findsOneWidget);
    await done(tester);
  });
}
