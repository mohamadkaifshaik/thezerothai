import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/domain/message_search.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_copy.dart'
    show kNewGroupTitle;
import 'package:dzeroth/features/messages/groups/presentation/group_inbox_row.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_picture.dart';
import 'package:dzeroth/features/messages/presentation/widgets/inbox_chat_row.dart';
import 'package:dzeroth/features/messages/presentation/widgets/inbox_filters.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_search_panel.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/fixtures/messages_tablet_fixtures.dart';
import '../../../support/helpers/ui_tooltip_finder.dart';
import '../../../support/rigs/messaging_flow_rig.dart';
import '../groups/fake_group_chats.dart';

import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';

/// The inbox at every width: a search in the header (people and groups by
/// name, then the text of messages) and the filters. Search and filter narrow the group
/// rows as they narrow the conversations.
void main() {
  final trip = 'ab12' * 8;
  // Newer than every conversation: the group rows sort to the top.
  final recent = DateTime.now().add(const Duration(minutes: 1));
  final team = 'cd34' * 8;
  const sizes = <String, Size>{
    'phone': Size(390, 844),
    'tablet': Size(1024, 768),
    'desktop': Size(1440, 900),
  };

  Future<void> open(
    WidgetTester tester,
    Size size, {
    bool groups = true,
    bool messageSearch = false,
    bool directChats = true,
  }) async {
    final chats = FakeGroupChats()
      ..groups.addAll([
        aGroup(id: trip, name: 'Trip', unread: 2, lastAt: recent),
        aGroup(id: team, name: 'Team', lastAt: recent),
      ]);
    final rig = MessagingFlowRig(
      server: directChats ? tabletServer() : FakeMessagingServer(),
      flags: {
        ...kMessagesTabletFlags,
        if (groups) 'groups',
        if (messageSearch) kFeatureMessageSearch,
      },
    );
    await rig.pump(
      tester,
      location: AppRouter.messagesPath,
      size: size,
      hoisted: true,
      extraProviders: [RepositoryProvider<GroupChats>.value(value: chats)],
    );
    await tester.pumpAndSettle();
  }

  Future<_Flaky> openPaged(
    WidgetTester tester, {
    bool directChats = true,
    bool failFirst = false,
  }) async {
    final chats = _Flaky(failFirst: failFirst)
      ..pageSize = 1
      ..groups.addAll([
        aGroup(id: trip, name: 'Trip', lastAt: recent),
        aGroup(
          id: team,
          name: 'Team',
          lastAt: recent.subtract(const Duration(days: 300)),
        ),
      ]);
    final rig = MessagingFlowRig(
      server: directChats ? tabletServer() : FakeMessagingServer(),
      flags: {...kMessagesTabletFlags, 'groups'},
    );
    await rig.pump(
      tester,
      location: AppRouter.messagesPath,
      size: const Size(390, 844),
      hoisted: true,
      extraProviders: [RepositoryProvider<GroupChats>.value(value: chats)],
    );
    await tester.pumpAndSettle();
    return chats;
  }

  Future<void> done(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  Finder controls() => find.byType(InboxFilters);
  Finder field() => find.byType(TextField);
  Future<void> search(WidgetTester tester, String text) async {
    await tester.tap(find.byUiTooltip('Search people and groups'));
    await tester.pumpAndSettle();
    await tester.enterText(field(), text);
    await tester.pumpAndSettle();
  }

  Finder chip(String label) => find.descendant(
    of: controls(),
    matching: find.widgetWithText(AppFilterPill, label),
  );
  Finder groupRow(String name) => find.widgetWithText(GroupInboxRow, name);
  Finder peerRow(int n) => conversationRow(inboxId(n));

  Future<void> tapChip(WidgetTester tester, String label) async {
    await tester.tap(chip(label));
    await tester.pumpAndSettle();
  }

  testWidgets('a page of groups that failed can be tried again', (
    tester,
  ) async {
    final chats = await openPaged(tester);
    await tapChip(tester, 'Groups');
    // Whatever asked for the page: it is refused, and said.
    if (find.text('Load more conversations').evaluate().isNotEmpty) {
      await tester.tap(find.text('Load more conversations'));
      await tester.pumpAndSettle();
    }
    expect(groupRow('Trip'), findsOneWidget);
    expect(groupRow('Team'), findsNothing);
    chats.offline = false;
    await tester.tap(find.text("Couldn't load more. Retry"));
    await tester.pumpAndSettle();
    expect(groupRow('Team'), findsOneWidget);
    await done(tester);
  });

  testWidgets('groups that did not load are not an empty inbox', (
    tester,
  ) async {
    final chats = await openPaged(tester, directChats: false, failFirst: true);
    expect(find.text('Welcome to your inbox'), findsNothing);
    chats.offline = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(groupRow('Trip'), findsOneWidget);
    await done(tester);
  });

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    group('$name (${size.width.toInt()} dp)', () {
      testWidgets('the filters, with the search behind its button', (
        tester,
      ) async {
        await open(tester, size);
        expect(controls(), findsOneWidget);
        expect(field(), findsNothing);
        for (final label in ['All', 'Unread', 'Groups']) {
          expect(chip(label), findsOneWidget, reason: label);
        }
        expect(tester.takeException(), isNull);
        await done(tester);
      });

      testWidgets('Groups shows the groups and hides the conversations', (
        tester,
      ) async {
        await open(tester, size);
        expect(peerRow(0), findsOneWidget);
        await tapChip(tester, 'Groups');
        expect(groupRow('Trip'), findsOneWidget);
        expect(groupRow('Team'), findsOneWidget);
        expect(peerRow(0), findsNothing);
        // The groups are listed, so "no groups" would be untrue.
        expect(find.text('No group conversations'), findsNothing);
        await tapChip(tester, 'All');
        expect(peerRow(0), findsOneWidget);
        expect(groupRow('Trip'), findsOneWidget);
        await done(tester);
      });

      testWidgets('Unread keeps the groups with unread messages', (
        tester,
      ) async {
        await open(tester, size);
        await tapChip(tester, 'Unread');
        expect(groupRow('Trip'), findsOneWidget);
        expect(groupRow('Team'), findsNothing);
        expect(find.text('No unread conversations'), findsNothing);
        await done(tester);
      });

      testWidgets('the search narrows groups by name', (tester) async {
        await open(tester, size);
        await search(tester, 'tri');
        expect(groupRow('Trip'), findsOneWidget);
        expect(groupRow('Team'), findsNothing);
        expect(peerRow(0), findsNothing);
        expect(find.text('No conversations found'), findsNothing);

        await tester.enterText(field(), 'nobody at all');
        await tester.pumpAndSettle();
        expect(groupRow('Trip'), findsNothing);
        expect(find.text('No conversations found'), findsOneWidget);

        // Closing it brings every chat back.
        await tester.tap(find.byUiTooltip('Back'));
        await tester.pumpAndSettle();
        expect(field(), findsNothing);
        expect(find.text('Messages'), findsWidgets);
        expect(groupRow('Team'), findsOneWidget);
        await done(tester);
      });

      testWidgets('from a name to the text of messages', (tester) async {
        await open(tester, size, messageSearch: true);
        final row = find.bySemanticsLabel('Search messages for “Peer”');
        expect(row, findsNothing);
        await search(tester, 'Peer');
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(find.byType(MessageSearchPanel), findsOneWidget);
        expect(tester.widget<TextField>(field()).controller!.text, 'Peer');
        await done(tester);
      });

      // Unified inbox: with groups listed the inbox is not empty, and
      // there is no "direct messages" sub-state.
      testWidgets('groups but no direct chats: the groups are the inbox', (
        tester,
      ) async {
        await open(tester, size, directChats: false);
        expect(groupRow('Trip'), findsOneWidget);
        expect(groupRow('Team'), findsOneWidget);
        expect(find.text('Welcome to your inbox'), findsNothing);
        expect(find.text('No direct messages yet'), findsNothing);
        await done(tester);
      });

      testWidgets('one list: no Groups header, no inline New group, groups '
          'and chats share the row geometry', (tester) async {
        await open(tester, size);
        expect(find.text('Groups'), findsOneWidget); // the filter pill only
        expect(find.text(kNewGroupTitle), findsNothing);
        expect(findDz(DzIcons.lock), findsNothing);
        final group = tester.getRect(groupRow('Trip'));
        final peer = tester.getRect(
          find.descendant(of: peerRow(0), matching: find.byType(InboxChatRow)),
        );
        expect(group.height, peer.height);
        expect(group.height, greaterThanOrEqualTo(48));
        expect(group.width, peer.width);
        expect(group.left, peer.left);
        // The two faces of a group take the square of one photo.
        expect(
          tester
              .getRect(
                find.descendant(
                  of: groupRow('Trip'),
                  matching: find.byType(GroupPicture),
                ),
              )
              .size,
          tester
              .getRect(
                find.descendant(
                  of: peerRow(0),
                  matching: find.byType(CircleAvatar),
                ),
              )
              .size,
        );
        final groupTime = find.descendant(
          of: groupRow('Trip'),
          matching: find.byKey(InboxChatRow.timeKey),
        );
        final peerTime = find.descendant(
          of: peerRow(0),
          matching: find.byKey(InboxChatRow.timeKey),
        );
        if (groupTime.evaluate().isNotEmpty) {
          expect(
            tester.getRect(groupTime).right,
            moreOrLessEquals(tester.getRect(peerTime).right, epsilon: 0.5),
          );
        }
        expect(tester.takeException(), isNull);
        await done(tester);
      });

      testWidgets('no chats and no groups: "Welcome to your inbox"', (
        tester,
      ) async {
        await open(tester, size, groups: false, directChats: false);
        expect(find.text('Welcome to your inbox'), findsOneWidget);
        await done(tester);
      });

      testWidgets('groups off: no Groups filter', (tester) async {
        await open(tester, size, groups: false);
        expect(chip('All'), findsOneWidget);
        expect(chip('Unread'), findsOneWidget);
        expect(chip('Groups'), findsNothing);
        await done(tester);
      });
    });
  }
}

/// While [offline], every page but the first is refused; with [failFirst] the
/// first one too.
class _Flaky extends FakeGroupChats {
  _Flaky({required this.failFirst});

  final bool failFirst;
  bool offline = true;

  @override
  Future<pb.ListGroupsResponse> listGroups({
    String pageToken = '',
    bool archivedOnly = false,
  }) async {
    if (offline && (failFirst || pageToken.isNotEmpty)) {
      throw const AccountRestrictedException('no');
    }
    return super.listGroups(pageToken: pageToken, archivedOnly: archivedOnly);
  }
}
