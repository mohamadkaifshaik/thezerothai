import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/domain/message_search.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/presentation/messages_list_detail.dart' show kNewMessageLabel;
import 'package:dzeroth/features/messages/presentation/widgets/inbox_controls.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_search_panel.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fixtures/messages_tablet_fixtures.dart';
import '../../../support/rigs/messaging_flow_rig.dart';
import '../groups/fake_group_chats.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';

/// Roadmap P1-6 (W3): the inbox has one control set at every width: the
/// search field (people and groups by name, a button to search message text)
/// and the All / Unread / Groups filter. Search and filter narrow the group
/// rows as they narrow the conversations.
void main() {
  final trip = 'ab12' * 8;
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
    bool search = false,
    bool directChats = true,
  }) async {
    final chats = FakeGroupChats()
      ..groups.addAll([
        aGroup(id: trip, name: 'Trip', unread: 2),
        aGroup(id: team, name: 'Team'),
      ]);
    final rig = MessagingFlowRig(
      server: directChats ? tabletServer() : FakeMessagingServer(),
      flags: {
        ...kMessagesTabletFlags,
        if (groups) 'groups',
        if (search) kFeatureMessageSearch,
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

  Future<void> done(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  Finder controls() => find.byType(InboxControls);
  Finder field() =>
      find.descendant(of: controls(), matching: find.byType(TextField));
  Finder chip(String label) => find.descendant(
    of: controls(),
    matching: find.widgetWithText(AppFilterPill, label),
  );
  Finder groupRow(String name) => find.widgetWithText(ListTile, name);
  Finder peerRow(int n) => conversationRow(inboxId(n));

  Future<void> tapChip(WidgetTester tester, String label) async {
    await tester.tap(chip(label));
    await tester.pumpAndSettle();
  }

  for (final MapEntry(key: name, value: size) in sizes.entries) {
    group('$name (${size.width.toInt()} dp)', () {
      testWidgets('the search field and all three filters', (tester) async {
        await open(tester, size);
        expect(controls(), findsOneWidget);
        expect(field(), findsOneWidget);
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
        await tester.enterText(field(), 'tri');
        await tester.pumpAndSettle();
        expect(groupRow('Trip'), findsOneWidget);
        expect(groupRow('Team'), findsNothing);
        expect(peerRow(0), findsNothing);
        expect(find.text('No conversations found'), findsNothing);

        await tester.enterText(field(), 'nobody at all');
        await tester.pumpAndSettle();
        expect(groupRow('Trip'), findsNothing);
        expect(find.text('No conversations found'), findsOneWidget);
        await done(tester);
      });

      testWidgets('with a query, the field offers message search', (
        tester,
      ) async {
        await open(tester, size, search: true);
        final searchMessages = find.descendant(
          of: controls(),
          matching: find.byTooltip(kMessageSearchHint),
        );
        expect(searchMessages, findsNothing);
        await tester.enterText(field(), 'Peer');
        await tester.pumpAndSettle();
        expect(searchMessages, findsOneWidget);
        await done(tester);
      });

      // Roadmap P2-1 (W7): with groups listed, the inbox is not empty; and
      // the New message button follows the empty view's alignment.
      testWidgets('groups but no direct chats: "No direct messages yet"', (
        tester,
      ) async {
        await open(tester, size, directChats: false);
        expect(groupRow('Trip'), findsOneWidget);
        expect(find.text('Welcome to your inbox'), findsNothing);
        final title = find.text('No direct messages yet');
        expect(title, findsOneWidget);
        final button = find.widgetWithText(AppPillButton, kNewMessageLabel);
        expect(button, findsOneWidget);
        if (name == 'phone') {
          expect(
            tester.getCenter(button).dx,
            moreOrLessEquals(tester.getCenter(title).dx, epsilon: 1),
          );
        } else {
          expect(
            tester.getTopLeft(button).dx,
            moreOrLessEquals(tester.getTopLeft(title).dx, epsilon: 1),
          );
        }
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
