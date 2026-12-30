import 'package:dzeroth/features/messages/groups/domain/group_chats.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/features/messages/groups/domain/groups_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_cubits.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_info_screen.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_people_list.dart';
import 'package:dzeroth/features/messages/groups/presentation/new_group_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../support/fakes/fake_people_source.dart';
import '../../../support/fakes/scheduled_flags.dart';
import 'fake_group_chats.dart';
import 'group_world.dart';

/// Groups with more devices than one commit takes, and how many people one
/// takes with and without `groups_large` (messages plan P3.4).
void main() {
  group('more devices than one commit welcomes', () {
    late FakeGroupServer server;
    late GroupWorld world;

    setUp(() async {
      server = FakeGroupServer();
      world = GroupWorld(server)..welcomeDevicesMax = 3;
      await world.addDevice('alice', 'a1');
      await world.addDevice('alice', 'a2');
      for (final (user, d) in [('bob', 'b'), ('carol', 'c'), ('dan', 'd')]) {
        for (var n = 1; n <= 3; n++) {
          await world.addDevice(user, '$d$n');
        }
      }
    });
    tearDown(() => world.close());

    Set<String> devices(String gid) => {
      for (final list in server.groups[gid]!.devices.values) ...list,
    };

    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 2000; i++) {
        if (done()) return;
        await Future<void>.delayed(Duration.zero);
      }
      fail('never happened');
    }

    test('a new group: everyone at once on one device, the others after; all '
        'of them read what is written then', () async {
      final a1 = world.crypto('a1');
      final group = await a1.createGroup(
        name: 'Trip',
        memberIds: ['bob', 'carol', 'dan'],
      );
      final gid = group.id;
      expect(
        {for (final m in group.members) m.user.userId: m.deviceIds.length},
        {'alice': 1, 'bob': 1, 'carol': 1, 'dan': 1},
      );
      await until(() => devices(gid).length == 11);
      await a1.sendText(gid, 'hello all');
      for (final d in ['a2', 'b1', 'b3', 'c2', 'd3']) {
        await world.crypto(d).sync(gid);
        expect(await world.texts(d, gid), ['hello all'], reason: d);
      }
    });

    test('people added later: the same', () async {
      final a1 = world.crypto('a1');
      final gid = (await a1.createGroup(name: 'Trip', memberIds: ['bob'])).id;
      await until(() => devices(gid).length == 5);
      await a1.addMembers(gid, ['carol', 'dan']);
      expect(server.groups[gid]!.members, hasLength(4));
      await until(() => devices(gid).length == 11);
    });

    test('the app stops before the rest: the group works, and each person '
        'brings their other devices', () async {
      final a1 = world.crypto('a1');
      server.refuseCommits = true;
      final gid = (await a1.createGroup(name: 'Trip', memberIds: ['bob'])).id;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final before = devices(gid).length;
      expect(before, 4, reason: 'a1 and three more');
      server.refuseCommits = false;
      final mine = [
        'b1',
        'b2',
        'b3',
      ].firstWhere((d) => devices(gid).contains(groupDev(d)));
      final bob = world.crypto(mine);
      final report = await bob.sync(gid);
      await bob.addOwnDevices(gid, report.group!);
      expect(
        devices(gid),
        containsAll([
          for (final d in ['b1', 'b2', 'b3']) groupDev(d),
        ]),
      );
    });

    test('a welcome that would be too large is halved until it fits', () async {
      world.welcomeDevicesMax = 8;
      final a1 = world.crypto('a1');
      final gid = (await a1.createGroup(name: 'Trip', memberIds: ['bob'])).id;
      await until(() => devices(gid).length == 5);
      final engine = world.engine('a1')..welcomePerMember = 20 * 1024;
      // Three fit 64 KiB; carol and dan bring six, and need two of them now.
      world.welcomeDevicesMax = 2;
      await a1.addMembers(gid, ['carol', 'dan']);
      world.welcomeDevicesMax = 8;
      await until(() => devices(gid).length == 11);
      expect(engine.welcomeSizes, contains(greaterThan(kGroupWireMax)));
      expect(server.groups[gid]!.members, hasLength(4));
    });
  });

  test(
    'a large group tells "read" over a while; one that is closed at once',
    () async {
      expect(groupReadSpread(32), Duration.zero);
      expect(groupReadSpread(64), const Duration(seconds: 8));
      final big = aGroup(unread: 3);
      for (var i = 0; i < 40; i++) {
        big.members.add(member('u-$i'));
      }
      final chats = FakeGroupChats()
        ..thread = GroupThread(group: big, items: const []);
      final cubit = GroupThreadCubit(chats, kGroupId);
      await cubit.load();
      expect(chats.calls, isNot(contains('read $kGroupId')));
      await cubit.close();
      expect(chats.calls, contains('read $kGroupId'));

      final small = FakeGroupChats()
        ..thread = GroupThread(group: aGroup(unread: 3), items: const []);
      final other = GroupThreadCubit(small, kGroupId);
      addTearDown(other.close);
      await other.load();
      expect(small.calls, contains('read $kGroupId'));
    },
  );

  group('how many people', () {
    Future<void> pump(WidgetTester tester, Set<String> flags, Widget child) {
      tester.view.physicalSize = const Size(800, 9000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      return tester.pumpWidget(
        MaterialApp(
          home: BlocProvider<OnboardingBloc>.value(
            value: onboardingWithFlags(flags),
            child: child,
          ),
        ),
      );
    }

    for (final (flags, room) in [
      (const <String>{}, 19),
      // Nothing more until larger groups fit the hybrid cipher suite.
      (const {kFeatureGroupsLarge}, 19),
    ]) {
      testWidgets('a new group takes $room others, flags $flags', (
        tester,
      ) async {
        await pump(
          tester,
          flags,
          NewGroupScreen(
            chats: FakeGroupChats(),
            people: FakePeopleSource(),
            onCreated: (_) {},
            onCancel: () {},
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('1 person so far'), findsOneWidget);
        expect(
          tester.widget<GroupPeopleList>(find.byType(GroupPeopleList)).max,
          room,
        );
      });
    }

    testWidgets('a member without the flag in a group of 40', (tester) async {
      final pb.Group g = aGroup();
      while (g.members.length < 40) {
        g.members.add(member('u-${g.members.length}'));
      }
      final chats = FakeGroupChats()
        ..thread = GroupThread(group: g, items: const []);
      final cubit = GroupThreadCubit(chats, kGroupId);
      addTearDown(cubit.close);
      await pump(
        tester,
        const {},
        BlocProvider.value(
          value: cubit..load(),
          child: GroupInfoScreen(
            ownUserId: kOwnId,
            onBack: () {},
            onLeft: () {},
            pickPeople: (context, {exclude = const {}, max = 0}) async => null,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('40 people'), findsOneWidget);
      expect(find.text('Add people'), findsNothing);
    });
  });
}
