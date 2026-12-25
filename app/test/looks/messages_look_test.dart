import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/media/data/image/image_picker_service.dart';
import 'package:dzeroth/features/media/data/upload/media_repository.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/media_feature_flag.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../features/messages/groups/fake_group_chats.dart';
import '../support/fakes/fake_beacons_server.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/fixtures/media_fixtures.dart';
import '../support/fixtures/messages_tablet_fixtures.dart';
import '../support/fixtures/messaging_fixtures.dart' show msg;
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/helpers/ui_tooltip_finder.dart';
import '../support/rigs/messaging_flow_rig.dart';

// How people who write to you for the first time look, and your first message.

graph.CommonGround _inReaders(String userId) => graph.CommonGround(
  userId: userId,
  community: graph.CommonCommunity(communityId: '1', name: 'Quiet Readers'),
);

class _Uploads extends Mock implements MediaRepository {}

class _Processor extends Mock implements ImageProcessor {}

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
  // A plan shared in a chat, on both sides.
  pictureScreen('chat_plan', (tester, look) async {
    final day = DateTime.utc(2024, 3, 5, 9);
    final server = tabletServer(now: day);
    final chat = server.conversations[inboxId(0)]!
      ..peer = common.AuthorSnapshot(
        userId: 'u-priya',
        handle: 'priya',
        displayName: 'Priya Suresh',
      );
    const link = 'https://dzeroth.com/plans/$kBeaconIdA';
    server.messages[chat.id] = [
      for (final (i, (text, own)) in const [
        ('One spot left, telling Tara now', false),
        (link, true),
        ('Yes! See you at the court at 7', true),
        ('Are we still on for this? $link', false),
      ].indexed)
        msg(i + 1, conversationId: chat.id, text: text, fromSelf: own)
          ..createdAt = Timestamp.fromDateTime(
            day.subtract(Duration(minutes: 20 * i)),
          ),
    ];
    final rig = MessagingFlowRig(
      server: server,
      flags: {...kMessagesTabletFlags, 'beacons'},
    );
    await rig.pump(
      tester,
      location: AppRouter.messagePath(chat.id),
      hoisted: true,
      size: Size(look.width, look.height),
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
      extraProviders: [
        RepositoryProvider<BeaconsRepository>.value(
          value: FakeBeaconsServer()
            ..public.add(
              beaconView(
                title: 'Doubles, all levels',
                activity: BeaconActivity.BEACON_ACTIVITY_SPORTS,
                startAt: DateTime(2099, 12, 26, 7),
                accepted: 2,
              ),
            ),
        ),
      ],
    );
    await tester.pumpAndSettle();
  }, looks: [...kScreenLooks, kPhoneLargeText]);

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
    expect(find.text('Say hello to Ananya'), findsOneWidget);
    expect(find.text('How do you like Quiet Readers?'), findsOneWidget);
  });

  // Who a new message can go to, and a group as it forms.
  Future<MessagingFlowRig> picker(
    WidgetTester tester,
    ScreenLook look,
    String location,
  ) async {
    common.AuthorSnapshot person(String name) => common.AuthorSnapshot(
      userId: 'u-$name',
      handle: name.split(' ').first.toLowerCase(),
      displayName: name,
    );
    final server = tabletServer(now: DateTime.utc(2024, 3, 5, 12));
    server.following
      ..clear()
      ..addAll([
        for (final name in const [
          'Rahul Nair',
          'Vikram Shetty',
          'Arjun Das',
          'Ananya Rao',
          'Venkatanarasimharajuvaripeta Subramaniam',
          'Dev Shah',
        ])
          person(name),
      ]);
    for (var n = 0; n < kTabletInboxCount; n++) {
      if (n > 1) {
        server.conversations.remove(inboxId(n));
      } else {
        server.conversations[inboxId(n)]!.peer = person(
          const ['Priya Suresh', 'Tara Iyer'][n],
        );
      }
    }
    final rig = MessagingFlowRig(
      server: server,
      flags: {
        ...kMessagesTabletFlags,
        'groups',
        'beacons',
        kFeatureDmPostShare,
        kFeatureMedia,
      },
    );
    await rig.pump(
      tester,
      hoisted: true,
      size: Size(look.width, look.height),
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
      extraProviders: [
        RepositoryProvider<GroupChats>.value(
          value: FakeGroupChats()..encrypts = true,
        ),
        // A group can have a photo.
        RepositoryProvider<ImagePickerService>.value(value: FakeImagePicker()),
        RepositoryProvider<ImageProcessor>.value(value: _Processor()),
        RepositoryProvider<MediaRepository>.value(value: _Uploads()),
      ],
    );
    rig.appRouter.router.push(location).ignore();
    await tester.pumpAndSettle();
    return rig;
  }

  pictureScreen(
    'new_message',
    (tester, look) => picker(tester, look, AppRouter.messageNewPath),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen('new_group', (tester, look) async {
    await picker(tester, look, AppRouter.groupNewPath);
    await tester.enterText(find.byType(TextField).first, 'Ulsoor riders');
    for (final name in const ['Rahul Nair', 'Vikram Shetty', 'Arjun Das']) {
      final row = find.text(name);
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
    }
    await tester.drag(find.text('Rahul Nair'), const Offset(0, 900));
    await tester.pumpAndSettle();
  }, looks: [...kScreenLooks, kPhoneLargeText]);
}
