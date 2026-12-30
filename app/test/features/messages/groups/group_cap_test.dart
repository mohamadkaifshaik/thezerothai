import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/features/messages/groups/domain/groups_feature_flag.dart';
import 'package:dzeroth/features/messages/groups/presentation/group_copy.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import 'fake_group_chats.dart';
import 'group_world.dart';

/// The most people and devices a group holds: with the hybrid cipher suite a
/// larger one has a welcome no device can process.
void main() {
  test('20 people and 20 devices, as on the server; groups_large adds '
      'nothing', () {
    expect(kMaxGroupMembers, 20);
    expect(kMaxLargeGroupMembers, kMaxGroupMembers);
    expect(kMaxGroupDevices, 20);
    expect(kGroupWelcomeDevicesMax, kMaxGroupDevices - 1);
  });

  late FakeGroupServer server;
  late GroupWorld world;

  setUp(() async {
    server = FakeGroupServer();
    world = GroupWorld(server);
    addTearDown(world.close);
    for (final (user, d, n) in [
      ('alice', 'a', 2),
      ('bob', 'b', 3),
      ('carol', 'c', 3),
      ('dan', 'd', 1),
    ]) {
      for (var i = 1; i <= n; i++) {
        await world.addDevice(user, '$d$i');
      }
    }
  });

  // Whatever a test does: nothing too large was ever sent.
  tearDown(() {
    expect(server.mostDevices, lessThanOrEqualTo(world.maxDevices));
    expect(server.largestWire, lessThanOrEqualTo(kGroupWireMax));
  });

  Map<String, int> devices(String gid) => {
    for (final MapEntry(:key, :value) in server.groups[gid]!.devices.entries)
      key: value.length,
  };
  int total(String gid) => devices(gid).values.fold(0, (a, b) => a + b);

  Future<void> settle() async {
    for (var i = 0; i < 200; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  final full = throwsA(
    isA<GroupCryptoException>().having(
      (e) => e.failure,
      'failure',
      GroupCryptoFailure.groupFull,
    ),
  );

  group('create', () {
    test('a device of each person first, then others while there is '
        'room', () async {
      world.maxDevices = 6;
      final a1 = world.crypto('a1');
      final gid = (await a1.createGroup(
        name: 'Trip',
        memberIds: ['bob', 'carol', 'dan'],
      )).id;
      await settle();
      expect(devices(gid).keys, {'alice', 'bob', 'carol', 'dan'});
      expect(total(gid), 6);
      await a1.sendText(gid, 'hello');
      for (final d in ['b1', 'c1', 'd1']) {
        await world.crypto(d).sync(gid);
        expect(await world.texts(d, gid), ['hello'], reason: d);
      }
    });

    test('a first commit that takes fewer devices: the rest stops at the '
        'cap', () async {
      world
        ..maxDevices = 6
        ..welcomeDevicesMax = 3;
      final gid =
          (await world
                  .crypto('a1')
                  .createGroup(
                    name: 'Trip',
                    memberIds: ['bob', 'carol', 'dan'],
                  ))
              .id;
      await settle();
      expect(devices(gid).keys, {'alice', 'bob', 'carol', 'dan'});
      expect(total(gid), 6);
    });

    test('more people than fit: refused, and costs no one a package', () async {
      world.maxDevices = 3;
      await expectLater(
        world
            .crypto('a1')
            .createGroup(name: 'Trip', memberIds: ['bob', 'carol', 'dan']),
        full,
      );
      expect(world.keys.claims, isEmpty);
      expect(server.groups, isEmpty);
    });

    test('a welcome over 64 KiB: fewer devices, never fewer people', () async {
      world.engine('a1').welcomePerMember = 20 * 1024; // three fit
      final gid =
          (await world
                  .crypto('a1')
                  .createGroup(
                    name: 'Trip',
                    memberIds: ['bob', 'carol', 'dan'],
                  ))
              .id;
      expect(
        {for (final m in server.groups[gid]!.members) m},
        {'alice', 'bob', 'carol', 'dan'},
      );
      expect(server.groups[gid]!.commits, isNotEmpty);
    });

    test('a welcome over 64 KiB for the people alone: nothing is '
        'sent', () async {
      world.engine('a1').welcomePerMember = 30 * 1024; // two fit
      await expectLater(
        world
            .crypto('a1')
            .createGroup(name: 'Trip', memberIds: ['bob', 'carol', 'dan']),
        full,
      );
      expect(server.groups, isEmpty);
      expect(await world.store('a1').pendingCreate(), isNull);
    });
  });

  group('add', () {
    test('a person takes the last place, with one device', () async {
      world.maxDevices = 5;
      final a1 = world.crypto('a1');
      final gid = (await a1.createGroup(name: 'Trip', memberIds: ['dan'])).id;
      await settle();
      expect(total(gid), 3); // a1, a2, d1
      await a1.addMembers(gid, ['bob']);
      await settle();
      expect(devices(gid), {'alice': 2, 'dan': 1, 'bob': 2});
    });

    test('no room: refused before anything is claimed or sent', () async {
      world.maxDevices = 3;
      final a1 = world.crypto('a1');
      final gid = (await a1.createGroup(name: 'Trip', memberIds: ['dan'])).id;
      await settle();
      world.keys.claims.clear();
      final commits = server.groups[gid]!.commits.length;
      await expectLater(a1.addMembers(gid, ['bob']), full);
      expect(world.keys.claims, isEmpty);
      expect(server.groups[gid]!.commits, hasLength(commits));
      expect(server.groups[gid]!.members, {'alice', 'dan'});
      // The group goes on, and there is room once someone left.
      await a1.sendText(gid, 'still here');
      await a1.removeMember(gid, 'dan');
      await a1.addMembers(gid, ['bob']);
      expect(devices(gid), {'alice': 2, 'bob': 1});
    });

    test('room for one of two people: neither', () async {
      world.maxDevices = 4;
      final a1 = world.crypto('a1');
      final gid = (await a1.createGroup(name: 'Trip', memberIds: ['dan'])).id;
      await settle();
      await expectLater(a1.addMembers(gid, ['bob', 'carol']), full);
      expect(server.groups[gid]!.members, {'alice', 'dan'});
    });

    test('a welcome over 64 KiB: nothing is sent', () async {
      final a1 = world.crypto('a1');
      final gid = (await a1.createGroup(name: 'Trip', memberIds: ['dan'])).id;
      await settle();
      final commits = server.groups[gid]!.commits.length;
      world.engine('a1').welcomePerMember = kGroupWireMax + 1;
      await expectLater(a1.addMembers(gid, ['bob']), full);
      expect(server.groups[gid]!.commits, hasLength(commits));
      // No commit of its own is left waiting.
      world.engine('a1').welcomePerMember = 0;
      await a1.sendText(gid, 'still here');
    });
  });

  group('own devices', () {
    Future<String> made(int max) async {
      world.maxDevices = max;
      final gid =
          (await world
                  .crypto('a1')
                  .createGroup(name: 'Trip', memberIds: ['dan']))
              .id;
      await settle();
      return gid;
    }

    test('no room: refused, and no package is claimed for it', () async {
      final gid = await made(3);
      await world.addDevice('alice', 'a3');
      world.keys.claims.clear();
      for (var i = 0; i < 2; i++) {
        await expectLater(
          world.crypto('a1').addOwnDevices(gid, server.groupFor(gid, 'alice')),
          full,
        );
      }
      expect(world.keys.claims, isEmpty);
      expect(total(gid), 3);
    });

    test('room for one of two: one', () async {
      final gid = await made(4);
      await world.addDevice('alice', 'a3');
      await world.addDevice('alice', 'a4');
      expect(
        await world
            .crypto('a1')
            .addOwnDevices(gid, server.groupFor(gid, 'alice')),
        1,
      );
      expect(total(gid), 4);
    });

    test('a welcome over 64 KiB: nothing is sent', () async {
      final gid = await made(20);
      await world.addDevice('alice', 'a3');
      world.engine('a1').welcomePerMember = kGroupWireMax + 1;
      await expectLater(
        world.crypto('a1').addOwnDevices(gid, server.groupFor(gid, 'alice')),
        full,
      );
      expect(total(gid), 3);
    });
  });

  group('rejoin', () {
    test('no room: nothing is claimed', () async {
      world.maxDevices = 3;
      final a1 = world.crypto('a1');
      final gid = (await a1.createGroup(name: 'Trip', memberIds: ['dan'])).id;
      await settle();
      server.groups[gid]!.rejoin['dan'] = [groupDev('d9')];
      world.keys.claims.clear();
      expect(await a1.addRejoinDevices(gid, server.groupFor(gid, 'alice')), 0);
      expect(world.keys.claims, isEmpty);
    });

    test('a device that cannot be added now costs its owner no '
        'package', () async {
      final a1 = world.crypto('a1');
      final gid = (await a1.createGroup(name: 'Trip', memberIds: ['bob'])).id;
      await settle();
      final b1 = world.crypto('b1');
      await b1.sync(gid);
      await world.store('b1').write(() => world.store('b1').deleteGroup(gid));
      await b1.sync(gid);
      expect(server.groups[gid]!.rejoin['bob'], [groupDev('b1')]);
      world.keyDevice('b1').inactive = true;
      world.keys.claims.clear();
      expect(await a1.addRejoinDevices(gid, server.groupFor(gid, 'alice')), 0);
      expect(world.keys.claims, isEmpty);
      world.keyDevice('b1').inactive = false;
      expect(await a1.addRejoinDevices(gid, server.groupFor(gid, 'alice')), 1);
    });
  });

  group('reset', () {
    test('a device of each person first, up to the cap; the rest wait without '
        'costing packages', () async {
      final a1 = world.crypto('a1');
      final gid = (await a1.createGroup(
        name: 'Trip',
        memberIds: ['bob', 'carol', 'dan'],
      )).id;
      await settle();
      expect(total(gid), 9);
      world
        ..maxDevices = 5
        ..restart('a1');
      server.mostDevices = 0; // the group was larger before the cap
      final again = world.crypto('a1');
      await again.resetEncryption(gid, generation: 1);
      expect(devices(gid).keys, {'alice', 'bob', 'carol', 'dan'});
      expect(total(gid), 5);
      world.keys.claims.clear();
      expect(
        await again.addRejoinDevices(gid, server.groupFor(gid, 'alice')),
        0,
      );
      expect(world.keys.claims, isEmpty);
    });

    test('a welcome over 64 KiB: nothing is sent', () async {
      final a1 = world.crypto('a1');
      final gid = (await a1.createGroup(name: 'Trip', memberIds: ['dan'])).id;
      await settle();
      world.engine('a1').welcomePerMember = kGroupWireMax + 1;
      await expectLater(a1.resetEncryption(gid, generation: 1), full);
      expect(server.resetCalls, 0);
      expect(await world.store('a1').pendingReset(gid), isNull);
    });
  });

  test('a commit over 64 KiB is never sent, whatever it is for', () async {
    final a1 = world.crypto('a1');
    final gid = (await a1.createGroup(
      name: 'Trip',
      memberIds: ['bob', 'dan'],
    )).id;
    await settle();
    final commits = server.groups[gid]!.commits.length;
    world.engine('a1').commitSize = kGroupWireMax + 1;
    await expectLater(a1.removeMember(gid, 'dan'), full);
    await a1.selfUpdateIfDue(gid); // the first call only starts its clock
    world.clock = world.clock.add(kGroupSelfUpdateEvery);
    await expectLater(a1.selfUpdateIfDue(gid), full);
    expect(server.groups[gid]!.commits, hasLength(commits));
    world.engine('a1').commitSize = 0;
    await a1.sendText(gid, 'still here');
  });

  test('what a person reads', () {
    const devicesText =
        'This group is full. A group can have up to 20 devices in total.';
    expect(
      groupErrorMessage(
        const GroupCryptoException(GroupCryptoFailure.groupFull),
      ),
      devicesText,
    );
    expect(
      groupErrorMessage(
        const LimitReachedException('limit reached', quota: 'group_devices'),
      ),
      devicesText,
    );
    expect(
      groupErrorMessage(
        const LimitReachedException('limit reached', quota: 'group_members'),
      ),
      'This group is full. A group can have up to 20 people.',
    );

    // A device outside a group: waiting for a member's app, or for room.
    pb.Group withDevices(int n) => aGroup()
      ..members.first.deviceIds.clear()
      ..members.first.deviceIds.addAll([for (var i = 0; i < n; i++) 'dev-$i']);
    expect(groupNotJoinedText(withDevices(19)), kGroupWaitingForWelcome);
    expect(groupNotJoinedText(withDevices(20)), kGroupNoRoomForDevice);
  });
}
