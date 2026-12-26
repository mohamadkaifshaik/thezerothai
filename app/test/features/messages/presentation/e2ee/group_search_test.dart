import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_info_screen.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_thread_screen.dart';
import 'package:dzeroth/features/messages/presentation/widgets/message_search_panel.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../groups/group_menu.dart';
import '../../../../support/fixtures/messaging_fixtures.dart';
import '../../../../support/rigs/encrypted_search_rig.dart';
import '../../groups/fake_group_chats.dart';

/// The search of group messages (messages plan P2.4).
void main() {
  GroupSearchHit hit(String id, String text, {bool mine = false}) =>
      GroupSearchHit(
        group: aGroup(encrypted: true, name: 'Friday dinner'),
        messageId: id,
        at: kMsgBase,
        mine: mine,
        text: text,
      );
  Finder row(String text) =>
      find.byWidgetPredicate((w) => w is HighlightedMatch && w.text == text);

  testWidgets('messages of groups are found beside those of chats, under the '
      "group's name, and open there", (tester) async {
    final rig = EncryptedSearchRig(conversations: [conv('c1')])
      ..groups = (FakeGroupChats()
        ..found = {
          'river': [hit('m1', 'by the river'), hit('m2', 'River!', mine: true)],
        });
    await rig.pump(tester);
    await rig.type(tester, 'river');
    expect(find.text('Friday dinner'), findsOneWidget);
    expect(find.textContaining('A member'), findsOneWidget);
    expect(find.textContaining('You'), findsOneWidget);
    await tester.tap(row('by the river'));
    await tester.tap(find.text('Friday dinner'));
    expect(rig.openedGroups, [(kGroupId, 'm1'), (kGroupId, null)]);
    expect(rig.opened, isEmpty);
    // A new query drops the old answer at once.
    await rig.type(tester, 'mountain');
    expect(row('by the river'), findsNothing);
  });

  testWidgets('one group alone: no chat is searched, no header is shown', (
    tester,
  ) async {
    final groups = FakeGroupChats()
      ..found = {
        'river': [hit('m1', 'by the river')],
      };
    final rig = EncryptedSearchRig(conversations: [conv('c1')])
      ..groups = groups;
    await rig.pump(tester, groupId: kGroupId);
    expect(find.text('Search this conversation'), findsOneWidget);
    await rig.type(tester, 'river');
    expect(row('by the river'), findsOneWidget);
    expect(find.text('Friday dinner'), findsNothing);
    expect(rig.port.searchQueries, isEmpty);
    expect(groups.calls, contains('search river $kGroupId'));
  });

  testWidgets("a group's info offers the search only for an encrypted group", (
    tester,
  ) async {
    for (final encrypted in [true, false]) {
      final chats = FakeGroupChats()
        ..thread = GroupThread(
          group: aGroup(encrypted: encrypted),
          items: const [],
        );
      final cubit = GroupThreadCubit(chats, kGroupId);
      addTearDown(cubit.close);
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(encrypted),
          home: BlocProvider.value(
            value: cubit..load(),
            child: GroupInfoScreen(
              ownUserId: kOwnId,
              onBack: () {},
              onLeft: () {},
              pickPeople: (_, {exclude = const {}, max = 31}) async => null,
              onFound: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await openGroupMenu(tester);
      expect(
        find.byKey(GroupInfoScreen.searchMessagesKey),
        encrypted ? findsOneWidget : findsNothing,
      );
    }
  });

  testWidgets('a thread opened at a message goes there and tints it; so does '
      'one found later', (tester) async {
    final chats = FakeGroupChats()
      ..thread = GroupThread(
        group: aGroup(encrypted: true),
        items: [
          for (var i = 0; i < 60; i++)
            textItem('m$i', 'message $i', at: DateTime.now()),
        ],
      );
    final cubit = GroupThreadCubit(chats, kGroupId);
    addTearDown(cubit.close);
    final goTo = ValueNotifier<String?>('m3');
    addTearDown(goTo.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: BlocProvider.value(
          value: cubit..load(),
          child: GroupThreadScreen(
            ownUserId: kOwnId,
            onOpenInfo: () {},
            onBack: () {},
            goTo: goTo,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('message 3'), findsOneWidget);
    expect(find.text('message 59'), findsNothing);
    expect(goTo.value, isNull);
    goTo.value = 'm40';
    await tester.pumpAndSettle();
    expect(find.text('message 40'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });
}
