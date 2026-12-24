import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../features/messages/groups/fake_group_chats.dart';
import '../support/fixtures/messages_tablet_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/helpers/ui_tooltip_finder.dart';
import '../support/rigs/messaging_flow_rig.dart';

// How people who write to you for the first time look, and your first message.

graph.CommonGround _inReaders(String userId) => graph.CommonGround(
  userId: userId,
  community: graph.CommonCommunity(communityId: '1', name: 'Quiet Readers'),
);

void main() {
  setUpAll(loadScreenFonts);

  Future<MessagingFlowRig> open(
    WidgetTester tester,
    ScreenLook look, {
    String location = AppRouter.messageRequestsPath,
  }) async {
    // Years ago, so the rows show a date and read the same on any day.
    final server = tabletServer(now: DateTime.utc(2024, 3, 5, 12))
      ..commonGround.addAll([
        _inReaders('u-rex'),
        graph.CommonGround(
          userId: 'u-ria',
          plan: graph.CommonPlan(
            beaconId: '1',
            title: 'Study hour',
            asked: true,
          ),
        ),
        _inReaders('u-ananya'),
      ]);
    server.conversations[kRequestId]!.lastMessage = pb.MessagePreview(
      snippet:
          'Hi! Are you hosting the sketch meetup again? '
          'I would love to bring a friend.',
      createdAt: server.conversations[kRequestId]!.updatedAt,
    );
    final rig = MessagingFlowRig(server: server, flags: kMessagesTabletFlags);
    await rig.pump(
      tester,
      location: location,
      hoisted: true,
      size: Size(look.width, look.height),
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
    );
    await tester.pumpAndSettle();
    return rig;
  }

  // The inbox as people have it: a pinned group with news, a muted one, a
  // photo-less chat with news, and the way to the requests.
  Future<void> inbox(
    WidgetTester tester,
    ScreenLook look, {
    String location = AppRouter.messagesPath,
  }) async {
    final now = DateTime.utc(2024, 3, 5, 12);
    common.AuthorSnapshot person(String name) => common.AuthorSnapshot(
      userId: 'u-$name',
      handle: name.split(' ').first.toLowerCase(),
      displayName: name,
    );
    final server = tabletServer(now: now);
    const people = [
      ('Priya Suresh', 'See you at the court at 7'),
      ('Rahul Nair', 'Sent the photos from Sunday'),
      ('Venkatanarasimharajuvaripeta Subramaniam', 'Thanks for the beans'),
      ('Dev Shah', 'Eight thirty, first stop'),
    ];
    final archive = location == AppRouter.messageArchivedPath;
    for (var n = 0; n < kTabletInboxCount; n++) {
      final chat = server.conversations[inboxId(n)]!;
      if (n >= people.length) {
        server.conversations.remove(inboxId(n));
        continue;
      }
      chat
        ..peer = person(people[n].$1)
        ..lastMessage.snippet = people[n].$2
        ..settings = pb.ChatSettings(archived: archive);
      if (n == 0) chat.unreadCount = Int64(1);
    }
    final chats = FakeGroupChats()
      ..groups.addAll([
        aGroup(
            id: 'ab12' * 8,
            name: 'Doubles, Saturday',
            unread: 4,
            snippet: 'Court 3 is ours at seven',
            lastAt: now.subtract(const Duration(hours: 3)),
          )
          ..settings = pb.ChatSettings(pinned: !archive, archived: archive)
          ..faces.addAll([person('Vikram Shetty'), person('Dev Shah')]),
        aGroup(
            id: 'cd34' * 8,
            name: 'Sunday Sketchers',
            snippet: 'Same place next week?',
            lastAt: now.subtract(const Duration(hours: 5)),
          )
          ..settings = pb.ChatSettings(muted: true, archived: archive)
          ..faces.add(person('Meera Joshi')),
      ]);
    final rig = MessagingFlowRig(
      server: server,
      flags: {...kMessagesTabletFlags, 'groups', kFeatureInboxOrganize},
    );
    await rig.pump(
      tester,
      location: location,
      hoisted: true,
      size: Size(look.width, look.height),
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
      extraProviders: [RepositoryProvider<GroupChats>.value(value: chats)],
    );
    await tester.pumpAndSettle();
  }

  pictureScreen('inbox', inbox, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen(
    'inbox_archived',
    (tester, look) =>
        inbox(tester, look, location: AppRouter.messageArchivedPath),
    looks: const [kPhoneLight, kDesktopDark],
  );
  pictureScreen('inbox_search', (tester, look) async {
    await inbox(tester, look);
    await tester.tap(find.byUiTooltip('Search people and groups'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'sh');
    await tester.pumpAndSettle();
  }, looks: const [kPhoneLight, kTabletLight]);
  pictureScreen(
    'message_requests',
    open,
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('first_message', (tester, look) async {
    final rig = await open(tester, look, location: AppRouter.messagesPath);
    rig.appRouter.router.push(
      AppRouter.messageDraftPath,
      extra: common.AuthorSnapshot(
        userId: 'u-ananya',
        handle: 'ananya',
        displayName: 'Ananya Rao',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Say hello to Ananya Rao'), findsOneWidget);
  });
}
