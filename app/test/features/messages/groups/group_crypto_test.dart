import 'dart:convert';
import 'dart:typed_data';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart'
    show groupReactionsOf;
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto_ports.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as cpb;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as tpb;
import 'package:dzeroth/gen/dzeroth/keys/v1/keys.pb.dart' as kpb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fakes/fake_crypto_engine.dart';

// GroupCrypto end to end over the fake engine and an in-memory server that
// keeps the server's group rules (epoch order, pending removals, welcomes,
// replays).

final _engine = FakeCryptoEngine();

String _dev(String name) => 'device-$name-0000000000';

void main() {
  late _Server server;
  late _World world;

  setUp(() async {
    server = _Server();
    world = _World(server);
    await world.addDevice('alice', 'a1');
    await world.addDevice('alice', 'a2');
    await world.addDevice('bob', 'b1');
    await world.addDevice('carol', 'c1');
    await world.addDevice('dan', 'd1');
  });

  test(
    'a durable join syncs despite bounded acknowledgement failures',
    () async {
      final alice = world.crypto('a1');
      final group = await alice.createGroup(name: 'Trip', memberIds: ['bob']);
      await alice.sendText(group.id, 'welcome');
      server.ackError = const NetworkException('offline');
      final bob = world.crypto('b1');
      expect((await bob.sync(group.id)).joined, isTrue);
      await Future<void>.delayed(Duration.zero);
      expect(await world.texts('b1', group.id), ['welcome']);
      expect(server.ackKeys, hasLength(3));
      expect(server.ackKeys.toSet(), hasLength(1));
      expect(server.delays, [
        const Duration(seconds: 1),
        const Duration(seconds: 2),
      ]);
      server.ackError = null;
      expect(await bob.joinFromWelcomes(), isEmpty);
      await Future<void>.delayed(Duration.zero);
      expect(server.welcomes[_dev('b1')], isEmpty);
    },
  );

  test('duplicate welcome and concurrent replay commit once', () async {
    final group = await world
        .crypto('a1')
        .createGroup(name: 'Trip', memberIds: ['bob']);
    final pending = server.welcomes[_dev('b1')]!;
    pending.add(pending.single);
    final bob = world.crypto('b1');
    final passes = await Future.wait([
      bob.joinFromWelcomes(),
      bob.joinFromWelcomes(),
    ]);
    expect(passes.expand((ids) => ids), [group.id]);
    expect(world.store('b1').groupWrites, 1);
    expect(server.ackKeys, hasLength(1));
  });

  test('temporary acknowledgement failures respect server delays', () async {
    await world.crypto('a1').createGroup(name: 'Trip', memberIds: ['bob']);
    const wait = Duration(seconds: 9);
    server.ackError = const RateLimitedException('busy', retryAfter: wait);
    await world.crypto('b1').joinFromWelcomes();
    await Future<void>.delayed(Duration.zero);
    expect(server.delays, [wait, wait]);
    expect(server.ackKeys, hasLength(3));
  });

  test(
    'permanent acknowledgement refusal does not repeat the join or ack',
    () async {
      final group = await world
          .crypto('a1')
          .createGroup(name: 'Trip', memberIds: ['bob']);
      server.ackError = const ValidationException('invalid');
      final bob = world.crypto('b1');
      expect(await bob.joinFromWelcomes(), [group.id]);
      await Future<void>.delayed(Duration.zero);
      expect(await bob.joinFromWelcomes(), isEmpty);
      expect(server.ackKeys, hasLength(1));
      expect(server.delays, isEmpty);
    },
  );

  test('create, join from welcomes, send and read both ways', () async {
    final a1 = world.crypto('a1');
    final group = await a1.createGroup(
      name: 'Trip',
      memberIds: ['bob', 'carol'],
    );
    expect(group.mlsEpoch.toInt(), 1);
    // Bob, Carol and Alice's other device are welcomed.
    expect(
      server.welcomes.keys,
      containsAll([_dev('b1'), _dev('c1'), _dev('a2')]),
    );

    await a1.sendText(group.id, 'hello all');
    final b1 = world.crypto('b1');
    final report = await b1.sync(group.id);
    expect(report.joined, isTrue);
    expect(await world.texts('b1', group.id), ['hello all']);
    expect((await world.store('b1').messages(group.id)).single.check, 'ok');

    await b1.sendText(group.id, 'hi alice');
    await a1.sync(group.id);
    expect(await world.texts('a1', group.id), ['hi alice', 'hello all']);
    await world.crypto('a2').sync(group.id);
    expect(await world.texts('a2', group.id), ['hi alice', 'hello all']);
  });

  test(
    'an added member reads what follows; others apply the add first',
    () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
      await a1.sendText(g.id, 'before dan');
      final added = await a1.addMembers(g.id, ['dan']);
      expect(added.mlsEpoch.toInt(), 2);
      await a1.sendText(g.id, 'welcome dan');

      await world.crypto('d1').sync(g.id);
      expect(await world.texts('d1', g.id), ['welcome dan']);
      // Bob was offline for all of it: the epoch-1 message opens before the add moves him on.
      await world.crypto('b1').sync(g.id);
      expect(await world.texts('b1', g.id), ['welcome dan', 'before dan']);
    },
  );

  test(
    'a leave blocks sends until a member removes the leaver\'s devices',
    () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob', 'carol']);
      await world.crypto('b1').sync(g.id);
      await world.crypto('c1').leave(g.id);
      expect(server.groups[g.id]!.pending, [_dev('c1')]);

      await world.crypto('b1').sendText(g.id, 'carol left');
      expect(server.groups[g.id]!.pending, isEmpty);
      expect(server.groups[g.id]!.epoch, 2);
      await a1.sync(g.id);
      expect(await world.texts('a1', g.id), ['carol left']);
      // Carol's device is out of the tree.
      final trust = await a1.verify(server.groupFor(g.id, 'alice'));
      expect(trust.trusted, isTrue);
    },
  );

  test('an admin removal takes the member\'s devices out', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob', 'carol']);
    await world.crypto('b1').sync(g.id);
    await world.crypto('c1').sync(g.id);
    await a1.removeMember(g.id, 'carol');
    await a1.sendText(g.id, 'without carol');
    final c = await world.crypto('c1').sync(g.id);
    expect(c.removed, isTrue);
    expect(await world.store('c1').group(g.id), isNull);
    await world.crypto('b1').sync(g.id);
    expect(await world.texts('b1', g.id), ['without carol']);
  });

  test(
    'nothing is sent to a tree with a device that belongs to no member',
    () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
      server.hideDevice = _dev('b1');
      await expectLater(
        a1.sendText(g.id, 'secret'),
        throwsA(
          isA<GroupCryptoException>().having(
            (e) => e.failure,
            'failure',
            GroupCryptoFailure.untrusted,
          ),
        ),
      );
      expect(server.groups[g.id]!.messages, isEmpty);
    },
  );

  test('a stale send catches up and is built again', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob', 'dan']);
    final b1 = world.crypto('b1');
    await b1.sync(g.id);
    // Alice moves the group on behind Bob's back.
    await a1.removeMember(g.id, 'dan');
    await b1.sendText(g.id, 'still here');
    await a1.sync(g.id);
    expect(await world.texts('a1', g.id), ['still here']);
  });

  test('a lost answer to an add is replayed and confirmed once', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
    server.loseNextAnswer = true;
    final added = await a1.addMembers(g.id, ['dan']);
    expect(added.mlsEpoch.toInt(), 2);
    expect(server.groups[g.id]!.commits.length, 2);
    expect((await world.store('a1').group(g.id))!.epoch, 2);
    await a1.sendText(g.id, 'ok');
    await world.crypto('d1').sync(g.id);
    expect(await world.texts('d1', g.id), ['ok']);
  });

  group('edge cases', () {
    test(
      'two devices commit at the same epoch: the later catches up and lands',
      () async {
        final a1 = world.crypto('a1');
        final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
        final a2 = world.crypto('a2');
        await a2.sync(g.id);
        // Alice's second device moves the group on; the first still holds epoch 1.
        await a2.addMembers(g.id, ['dan']);
        final added = await a1.addMembers(g.id, ['carol']);
        expect(added.mlsEpoch.toInt(), 3);
        expect(server.groups[g.id]!.epoch, 3);
        await a1.sendText(g.id, 'all four');
        for (final d in ['a2', 'b1', 'c1', 'd1']) {
          await world.crypto(d).sync(g.id);
          expect(await world.texts(d, g.id), contains('all four'), reason: d);
        }
      },
    );

    test('a device offline for three epochs reads every message', () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
      final b1 = world.crypto('b1');
      await b1.sync(g.id);
      await a1.sendText(g.id, 'one');
      await a1.addMembers(g.id, ['dan']);
      await a1.sendText(g.id, 'two');
      await a1.addMembers(g.id, ['carol']);
      await a1.sendText(g.id, 'three');
      await a1.removeMember(g.id, 'dan');
      await a1.sendText(g.id, 'four');
      expect(server.groups[g.id]!.epoch, 4);

      final r = await b1.sync(g.id);
      expect(r.joined, isTrue);
      expect(await world.texts('b1', g.id), ['four', 'three', 'two', 'one']);
      expect((await world.store('b1').group(g.id))!.epoch, 4);
    });

    test('an app restart after a lost commit answer replays it once', () async {
      final g = await world
          .crypto('a1')
          .createGroup(name: 'Trip', memberIds: ['bob']);
      server.loseNextAnswer = true;
      await world.crypto('a1').addMembers(g.id, ['dan']);
      // The process dies; a new instance over the same local state carries on.
      world.restart('a1');
      final a1 = world.crypto('a1');
      await a1.sync(g.id);
      expect(server.groups[g.id]!.commits.length, 2);
      expect((await world.store('a1').group(g.id))!.epoch, 2);
      await a1.sendText(g.id, 'after restart');
      await world.crypto('d1').sync(g.id);
      expect(await world.texts('d1', g.id), ['after restart']);
    });
  });

  test('an edit replaces the text on every device', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
    final sent = await a1.sendText(g.id, 'typo');
    final b1 = world.crypto('b1');
    await b1.sync(g.id);
    await a1.sendEdit(g.id, sent.id, 'fixed');
    expect(await world.texts('a1', g.id), ['fixed']);
    await b1.sync(g.id);
    expect(await world.texts('b1', g.id), ['fixed']);
    expect(
      (await world.store('b1').message(g.id, sent.id))!.editedAtMicros,
      isNotNull,
    );
  });

  // Audit PR 3.7: a photo's key travels inside the encryption; an edit of
  // its caption keeps the photo.
  test('a photo reaches every member, and an edit keeps it', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
    final media = pb.MessageMedia(
      objectId: 'g/${g.id}/abc123',
      mediaKey: Uint8List(32)..[3] = 9,
      mimeType: 'image/jpeg',
      sizeBytes: Int64(5028),
      blurhash: 'LEHV6nWB2yk8pyo0adR*.7kCMdnj',
      width: 640,
      height: 480,
    );
    final sent = await a1.sendText(g.id, 'look', media: media);
    final b1 = world.crypto('b1');
    await b1.sync(g.id);
    for (final d in ['a1', 'b1']) {
      final row = (await world.store(d).message(g.id, sent.id))!;
      final decoded = decodeMessageContentLenient(row.content!);
      expect(decoded.media, media, reason: d);
      expect(decoded.text, 'look');
    }
    await a1.sendEdit(g.id, sent.id, 'look at this');
    await b1.sync(g.id);
    for (final d in ['a1', 'b1']) {
      final row = (await world.store(d).message(g.id, sent.id))!;
      final decoded = decodeMessageContentLenient(row.content!);
      expect(decoded.media, media, reason: d);
      expect(decoded.text, 'look at this');
    }
  });

  // Audit PR 3.4: the timer travels inside the encryption; members apply
  // it to the messages sent after it, from the server's send time.
  test('a timer change reaches every member; later messages expire', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
    final before = await a1.sendText(g.id, 'stays');
    final b1 = world.crypto('b1');
    await b1.sync(g.id);
    await b1.setDisappearingTimer(g.id, 604800);
    expect(await b1.disappearingTimer(g.id), 604800);
    await a1.sync(g.id);
    expect(await a1.disappearingTimer(g.id), 604800);
    final after = await a1.sendText(g.id, 'goes');
    await b1.sync(g.id);
    for (final d in ['a1', 'b1']) {
      final store = world.store(d);
      expect((await store.message(g.id, before.id))!.expiresAtMicros, isNull);
      final row = (await store.message(g.id, after.id))!;
      expect(
        row.expiresAtMicros,
        row.createdAtMicros + 604800 * 1000000,
        reason: d,
      );
    }
    // The timer line is a stored control row, kept out of the texts.
    expect(await world.texts('a1', g.id), ['goes', 'stays']);
    expect(() => a1.setDisappearingTimer(g.id, 5), throwsArgumentError);
  });

  test('timer helpers clamp and ignore other content', () {
    final key = Uint8List(32);
    expect(
      groupTimerChangeOf(
        encodeMessageContent(
          text: '',
          reportKey: key,
          ttlUpdate: pb.MessageTtlUpdate(ttlSeconds: Int64(999999999)),
        ),
      ),
      kGroupMaxTimerSeconds,
    );
    expect(
      groupTimerChangeOf(encodeMessageContent(text: 'hi', reportKey: key)),
      isNull,
    );
    expect(
      groupExpiresAtMicros(
        encodeMessageContent(text: 'hi', reportKey: key, ttlSeconds: 86400),
        10,
      ),
      10 + 86400 * 1000000,
    );
  });

  // Audit PR 3.6: each device renews its leaf every 30 days, counted from
  // when it first saw the group; the group keeps working after.
  test(
    'a leaf renewal is due 30 days after the group was first seen',
    () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
      final b1 = world.crypto('b1');
      await b1.sync(g.id);
      expect(await a1.selfUpdateIfDue(g.id), isFalse, reason: 'first seen');
      final epoch = (await world.store('a1').group(g.id))!.epoch;
      world.clock = world.clock.add(const Duration(days: 29));
      expect(await a1.selfUpdateIfDue(g.id), isFalse);
      world.clock = world.clock.add(const Duration(days: 2));
      expect(await a1.selfUpdateIfDue(g.id), isTrue);
      expect((await world.store('a1').group(g.id))!.epoch, epoch + 1);
      expect(await a1.selfUpdateIfDue(g.id), isFalse, reason: 'just renewed');
      // The other member follows the commit and reads what comes next.
      await a1.sendText(g.id, 'after renewal');
      await b1.sync(g.id);
      expect(await world.texts('b1', g.id), ['after renewal']);
    },
  );

  // Audit PR 3.2: reactions are encrypted controls every member stores.
  test('a reaction reaches every device; a remove takes it back', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
    final sent = await a1.sendText(g.id, 'dinner?');
    final b1 = world.crypto('b1');
    await b1.sync(g.id);
    await b1.sendReaction(g.id, sent.id, '👍');
    await a1.sendReaction(g.id, sent.id, '👍');
    await a1.sync(g.id);
    await b1.sync(g.id);
    for (final d in ['a1', 'b1']) {
      final r = groupReactionsOf(await world.crypto(d).reactions(g.id), g);
      expect(r[sent.id]!.single.count, 2, reason: d);
      expect(r[sent.id]!.single.mine, isTrue, reason: d);
    }
    // The feed itself is unchanged.
    expect(await world.texts('a1', g.id), ['dinner?']);
    await b1.sendReaction(g.id, sent.id, '', remove: true);
    await a1.sync(g.id);
    final r = groupReactionsOf(await a1.reactions(g.id), g);
    expect(r[sent.id]!.single.count, 1);
  });

  // Audit P0-4 (PR 1.5): a device that lost its group state (a reinstall)
  // asks to rejoin; a co-member's device adds it back.
  test('a device that lost its state rejoins through a co-member', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
    final b1 = world.crypto('b1');
    await b1.sync(g.id);
    await world.store('b1').write(() => world.store('b1').deleteGroup(g.id));

    final lost = await b1.sync(g.id);
    expect(lost.joined, isFalse);
    expect(lost.rejoining, isTrue);
    expect(server.groups[g.id]!.pending, [_dev('b1')]);
    expect(server.groups[g.id]!.rejoin['bob'], [_dev('b1')]);
    // Asking again while listed makes no call.
    await b1.sync(g.id);
    expect(server.rejoinCalls, 1);

    // Alice: the stale leaf goes, then the device is welcomed again.
    final added = await a1.addRejoinDevices(
      g.id,
      server.groupFor(g.id, 'alice'),
    );
    expect(added, 1);
    expect(server.groups[g.id]!.pending, isEmpty);
    expect(server.groups[g.id]!.rejoin['bob'], isEmpty);
    expect(server.groups[g.id]!.devices['bob'], contains(_dev('b1')));

    await a1.sendText(g.id, 'welcome back');
    final back = await b1.sync(g.id);
    expect(back.joined, isTrue);
    expect(await world.texts('b1', g.id), contains('welcome back'));
    // Nobody waits any more: nothing to add.
    expect(await a1.addRejoinDevices(g.id, server.groupFor(g.id, 'alice')), 0);
  });

  test('a gap past commit retention drops the state and rejoins', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
    final b1 = world.crypto('b1');
    await b1.sync(g.id);
    await a1.sendText(g.id, 'before');
    await b1.sync(g.id);
    // Bob is offline while the group moves on two epochs, and the commit his
    // state needs expires.
    await a1.addMembers(g.id, ['dan']);
    await a1.removeMember(g.id, 'dan');
    server.expireCommits(g.id, 1);

    final gap = await b1.sync(g.id);
    expect(gap.joined, isFalse);
    expect(gap.rejoining, isTrue);
    expect(await world.store('b1').group(g.id), isNull);
    // What was already read stays.
    expect(await world.texts('b1', g.id), contains('before'));

    expect(await a1.addRejoinDevices(g.id, server.groupFor(g.id, 'alice')), 1);
    await a1.sendText(g.id, 'after');
    await b1.sync(g.id);
    expect(await world.texts('b1', g.id), containsAll(['before', 'after']));
  });

  test(
    'a device removed from the tree while its owner stays asks to rejoin',
    () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
      final b1 = world.crypto('b1');
      await b1.sync(g.id);
      // A commit takes Bob's only device out (as a stolen-device removal would)
      // while Bob stays a member.
      server.groups[g.id]!.pending.add(_dev('b1'));
      await a1.sendText(g.id, 'removal first');
      final r = await b1.sync(g.id);
      expect(r.removed, isTrue);
      expect(r.rejoining, isTrue);
      expect(server.groups[g.id]!.rejoin['bob'], [_dev('b1')]);
    },
  );

  test('a plaintext or left group asks nothing', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob', 'carol']);
    await world.crypto('c1').sync(g.id);
    await a1.removeMember(g.id, 'carol');
    final r = await world.crypto('c1').sync(g.id);
    expect(r.removed, isTrue);
    expect(r.rejoining, isFalse);
    expect(server.rejoinCalls, 0);
  });

  // Audit P0 (PR 1.4): a device added to the account after the group was
  // made is brought in by one of the user's devices already there.
  test('a new device of a member joins the group through upkeep', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
    final b1 = world.crypto('b1');
    await b1.sync(g.id);
    await world.addDevice('bob', 'b2'); // Bob signs in on a new phone

    final group = server.groupFor(g.id, 'bob');
    expect(await b1.addOwnDevices(g.id, group), 1);
    expect(server.groups[g.id]!.devices['bob'], contains(_dev('b2')));
    // Nothing more to add: no claim, no commit, and the device list is cached.
    final commits = server.groups[g.id]!.commits.length;
    expect(await b1.addOwnDevices(g.id, server.groupFor(g.id, 'bob')), 0);
    expect(server.groups[g.id]!.commits.length, commits);
    expect(world.listCalls, 1);

    await a1.sendText(g.id, 'hi both phones');
    final b2 = world.crypto('b2');
    expect((await b2.sync(g.id)).joined, isTrue);
    expect(await world.texts('b2', g.id), ['hi both phones']);
    // Everyone still trusts the tree.
    expect((await a1.verify(server.groupFor(g.id, 'alice'))).trusted, isTrue);
  });

  test('upkeep never touches another member\'s devices', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
    await world.addDevice('bob', 'b2');
    // Alice's upkeep looks at Alice's devices only.
    expect(await a1.addOwnDevices(g.id, server.groupFor(g.id, 'alice')), 0);
    expect(server.groups[g.id]!.devices['bob'], isNot(contains(_dev('b2'))));
  });

  // Audit P0 (PR 1.1): the server cannot read an encrypted edit, so each
  // device checks who wrote the target and when.
  group('an edit is checked on every device', () {
    test('another member cannot edit someone else\'s message', () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob', 'carol']);
      final sent = await a1.sendText(g.id, 'meet at 6');
      final b1 = world.crypto('b1');
      final c1 = world.crypto('c1');
      await b1.sync(g.id);
      await c1.sync(g.id);

      // Bob's client is changed to edit Alice's message.
      await b1.sendEdit(g.id, sent.id, 'meet at 9');
      await c1.sync(g.id);
      await a1.sync(g.id);
      await world.crypto('a2').sync(g.id);

      for (final d in ['b1', 'c1', 'a1', 'a2']) {
        expect(await world.texts(d, g.id), ['meet at 6'], reason: d);
        expect(
          (await world.store(d).message(g.id, sent.id))?.editedAtMicros,
          isNull,
          reason: d,
        );
      }
    });

    test('the author\'s other device may edit', () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
      final sent = await a1.sendText(g.id, 'typo');
      final a2 = world.crypto('a2');
      await a2.sync(g.id);
      await world.crypto('b1').sync(g.id);
      await a2.sendEdit(g.id, sent.id, 'fixed');
      await world.crypto('b1').sync(g.id);
      await a1.sync(g.id);
      expect(await world.texts('b1', g.id), ['fixed']);
      expect(await world.texts('a1', g.id), ['fixed']);
      expect(await world.texts('a2', g.id), ['fixed']);
    });

    test('an edit past the window is not applied', () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
      final sent = await a1.sendText(g.id, 'old');
      final b1 = world.crypto('b1');
      await b1.sync(g.id);
      server.advance(const Duration(minutes: 21));
      await a1.sendEdit(g.id, sent.id, 'too late');
      await b1.sync(g.id);
      expect(await world.texts('b1', g.id), ['old']);
      expect(await world.texts('a1', g.id), ['old']);
    });

    test('a sixth edit is refused before it is sent', () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
      final sent = await a1.sendText(g.id, 'v0');
      for (var i = 1; i <= 5; i++) {
        server.advance(const Duration(seconds: 1));
        await a1.sendEdit(g.id, sent.id, 'v$i');
      }
      final before = server.groups[g.id]!.messages.length;
      await expectLater(
        a1.sendEdit(g.id, sent.id, 'v6'),
        throwsA(
          isA<GroupCryptoException>().having(
            (e) => e.failure,
            'failure',
            GroupCryptoFailure.editLimit,
          ),
        ),
      );
      expect(server.groups[g.id]!.messages, hasLength(before));
      expect(await world.texts('a1', g.id), ['v5']);
    });

    test('an edit inside the window applies', () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
      final sent = await a1.sendText(g.id, 'soon');
      final b1 = world.crypto('b1');
      await b1.sync(g.id);
      server.advance(const Duration(minutes: 14));
      await a1.sendEdit(g.id, sent.id, 'still ok');
      await b1.sync(g.id);
      expect(await world.texts('b1', g.id), ['still ok']);
    });
  });

  test('an unsent message becomes a tombstone', () async {
    final a1 = world.crypto('a1');
    final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
    final sent = await a1.sendText(g.id, 'oops');
    final b1 = world.crypto('b1');
    await b1.sync(g.id);
    server.unsend(g.id, sent.id);
    await b1.sync(g.id);
    expect(
      (await world.store('b1').message(g.id, sent.id))!.state,
      GroupMessageLocalState.removed,
    );
  });

  test('a member without devices cannot be added', () async {
    world.keys.byUser['erin'] = [];
    final a1 = world.crypto('a1');
    await expectLater(
      a1.createGroup(name: 'x', memberIds: ['bob', 'erin']),
      throwsA(
        isA<GroupCryptoException>().having((e) => e.userId, 'userId', 'erin'),
      ),
    );
    expect(server.groups, isEmpty);
    // Every member is checked before any claim: Bob lost no key package.
    expect(world.keys.claims, isEmpty);
    expect(world.keyDevice('b1').packages, hasLength(5));
  });

  // Audit K-1: a group claim is checked as a one-to-one claim is.
  group('group claims are checked against the directory', () {
    Matcher noDeviceFor(String uid) => throwsA(
      isA<GroupCryptoException>()
          .having(
            (e) => e.failure,
            'failure',
            GroupCryptoFailure.memberHasNoDevice,
          )
          .having((e) => e.userId, 'userId', uid),
    );

    test('a package with another key under a member\'s device id is never '
        'added', () async {
      final b1 = world.keyDevice('b1');
      b1.packages
        ..clear()
        ..addAll(await world.forgedPackages('b1'));
      await expectLater(
        world.crypto('a1').createGroup(name: 'x', memberIds: ['bob']),
        noDeviceFor('bob'),
      );
      expect(server.groups, isEmpty);
    });

    test('a claim answered with a key the directory does not list is '
        'skipped', () async {
      final b1 = world.keyDevice('b1');
      b1.claimKey = Uint8List.fromList(List.filled(32, 7));
      b1.packages
        ..clear()
        ..addAll(await world.forgedPackages('b1'));
      await expectLater(
        world.crypto('a1').createGroup(name: 'x', memberIds: ['bob']),
        noDeviceFor('bob'),
      );
      expect(server.groups, isEmpty);
    });

    test('a claimed device the directory does not list is skipped', () async {
      // Carol's package handed out under Bob's id: the credential names
      // another device.
      final c1 = world.keyDevice('c1');
      final b1 = world.keyDevice('b1');
      b1.packages
        ..clear()
        ..add(c1.packages.removeAt(0));
      await expectLater(
        world.crypto('a1').createGroup(name: 'x', memberIds: ['bob']),
        noDeviceFor('bob'),
      );
    });

    test('a forged package for an added member is refused too', () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
      final d1 = world.keyDevice('d1');
      d1.packages
        ..clear()
        ..addAll(await world.forgedPackages('d1'));
      await expectLater(a1.addMembers(g.id, ['dan']), noDeviceFor('dan'));
      expect(server.groups[g.id]!.devices['dan'] ?? const [], isEmpty);
    });

    test('an inactive member device is not added', () async {
      await world.addDevice('bob', 'b2');
      world.keyDevice('b2').inactive = true;
      await world.crypto('a1').createGroup(name: 'x', memberIds: ['bob']);
      expect(server.welcomes.keys, contains(_dev('b1')));
      expect(server.welcomes.keys, isNot(contains(_dev('b2'))));
    });

    test('a held own device is not added until it is approved', () async {
      world.keyDevice('a2').heldUntil = world.clock.add(
        const Duration(hours: 24),
      );
      await world.crypto('a1').createGroup(name: 'x', memberIds: ['bob']);
      expect(server.welcomes.keys, contains(_dev('b1')));
      expect(server.welcomes.keys, isNot(contains(_dev('a2'))));
    });

    test('a member whose only device is inactive cannot be added, and costs '
        'no one a package', () async {
      world.keyDevice('c1').inactive = true;
      await expectLater(
        world.crypto('a1').createGroup(name: 'x', memberIds: ['bob', 'carol']),
        noDeviceFor('carol'),
      );
      expect(world.keys.claims, isEmpty);
      expect(world.keyDevice('b1').packages, hasLength(5));
    });

    test('create and add read the directory without a group id; a rejoin '
        'claims and reads with it', () async {
      final a1 = world.crypto('a1');
      final g = await a1.createGroup(name: 'Trip', memberIds: ['bob']);
      expect(world.keys.claims.map((c) => c.$2), everyElement(isEmpty));
      expect(world.keys.lookups.map((l) => l.$2), everyElement(isEmpty));

      final b1 = world.crypto('b1');
      await b1.sync(g.id);
      await world.store('b1').write(() => world.store('b1').deleteGroup(g.id));
      await b1.sync(g.id);
      world.keys.claims.clear();
      world.keys.lookups.clear();
      expect(
        await a1.addRejoinDevices(g.id, server.groupFor(g.id, 'alice')),
        1,
      );
      expect(world.keys.claims, [('bob', g.id)]);
      expect(world.keys.lookups, hasLength(1));
      expect(world.keys.lookups.single.$2, g.id);
    });
  });
}

// ------------------------------------------------------------------ world

class _World {
  _World(this.server);

  final _Server server;
  final _Keys keys = _Keys();
  final Map<String, _Store> _stores = {};
  final Map<String, String> _owner = {};
  final Map<String, GroupCrypto> _cryptos = {};
  var _keyN = 0;

  /// The cryptos' clock (moved by tests of time-based rules).
  DateTime clock = DateTime.now();

  Future<void> addDevice(String user, String name) async {
    final id = _dev(name);
    final created = await _engine.createDevice(
      Uint8List.fromList(utf8.encode(id)),
    );
    final pkgs = await _engine.generateKeyPackages(
      created.deviceState,
      count: 5,
      lastResort: false,
    );
    _stores[name] = _Store(
      Uint8List.fromList(utf8.encode(id)),
      pkgs.deviceState,
    );
    _owner[name] = user;
    server.deviceOwner[id] = user;
    keys.byUser
        .putIfAbsent(user, () => [])
        .add(_KeyDevice(id, created.signaturePublicKey, [...pkgs.keyPackages]));
  }

  /// Key packages whose credential names [name]'s device id but carry
  /// another key (a malicious server or a stolen session's upload, audit
  /// K-1/K-2).
  Future<List<Uint8List>> forgedPackages(String name) async {
    final forger = _engine.createDeviceWithKey(
      Uint8List.fromList(utf8.encode(_dev(name))),
      Uint8List.fromList(List.filled(32, 7)),
    );
    final pkgs = await _engine.generateKeyPackages(
      forger.deviceState,
      count: 3,
      lastResort: false,
    );
    return pkgs.keyPackages;
  }

  _KeyDevice keyDevice(String name) =>
      keys.byUser[_owner[name]!]!.firstWhere((d) => d.id == _dev(name));

  _Store store(String name) => _stores[name]!;

  /// Drops [name]'s crypto, as an app restart would; the local store stays.
  void restart(String name) => _cryptos.remove(name);

  GroupCrypto crypto(String name) => _cryptos.putIfAbsent(
    name,
    () => GroupCrypto(
      store: _stores[name]!,
      engine: () => _engine,
      api: _Api(server, _owner[name]!),
      keys: keys,
      ownUserId: () => _owner[name]!,
      newKey: () async => (_keyN++).toRadixString(16).padLeft(32, '0'),
      now: () => clock,
      ackDelay: (delay) async => server.delays.add(delay),
      ownDeviceIds: () async {
        listCalls++;
        return [for (final d in keys.byUser[_owner[name]!]!) d.id];
      },
    ),
  );

  /// How many `ListMyKeyDevices` reads the cryptos made.
  var listCalls = 0;

  Future<List<String>> texts(String name, String gid) async => [
    for (final m in await _stores[name]!.messages(gid))
      if (m.state == GroupMessageLocalState.visible)
        decodeMessageContentLenient(m.content!).text,
  ];
}

class _KeyDevice {
  _KeyDevice(this.id, this.key, this.packages);

  final String id;

  /// The signature key the directory lists for the device.
  final Uint8List key;
  final List<Uint8List> packages;

  /// Listed with `inactive` (unseen for 30 days).
  bool inactive = false;

  /// Listed with `held_until` (the new-device hold).
  DateTime? heldUntil;

  /// A server that answers a claim with another key than the directory's.
  Uint8List? claimKey;
}

class _Keys implements GroupKeyClaims {
  /// Each user's key devices.
  final Map<String, List<_KeyDevice>> byUser = {};

  /// The user claimed for and the group id of every claim, in order.
  final List<(String, String)> claims = [];

  /// The users and group id of every `GetKeyDevices`, in order.
  final List<(List<String>, String)> lookups = [];

  @override
  Future<kpb.ClaimKeyPackagesResponse> claim({
    required String userId,
    String excludeDeviceId = '',
    required String idempotencyKey,
    String groupId = '',
  }) async {
    claims.add((userId, groupId));
    final out = kpb.ClaimKeyPackagesResponse();
    for (final d in byUser[userId] ?? const <_KeyDevice>[]) {
      if (d.id == excludeDeviceId) continue;
      if (d.packages.isEmpty) {
        out.keyPackages.add(
          kpb.ClaimedKeyPackage(deviceId: d.id, hasKeyPackage_4: false),
        );
        continue;
      }
      out.keyPackages.add(
        kpb.ClaimedKeyPackage(
          deviceId: d.id,
          signaturePublicKey: d.claimKey ?? d.key,
          keyPackage: d.packages.removeAt(0),
          hasKeyPackage_4: true,
        ),
      );
    }
    return out;
  }

  @override
  Future<kpb.GetKeyDevicesResponse> devices({
    required List<String> userIds,
    String groupId = '',
  }) async {
    lookups.add((List.of(userIds), groupId));
    return kpb.GetKeyDevicesResponse(
      users: [
        for (final uid in userIds)
          kpb.UserKeyDevices(
            userId: uid,
            devices: [
              for (final d in byUser[uid] ?? const <_KeyDevice>[])
                kpb.KeyDevice(
                  deviceId: d.id,
                  signaturePublicKey: d.key,
                  inactive: d.inactive,
                  heldUntil: d.heldUntil == null
                      ? null
                      : tpb.Timestamp.fromDateTime(d.heldUntil!),
                ),
            ],
          ),
      ],
    );
  }
}

class _Store implements GroupStateStore {
  _Store(this._id, this._state);

  final Uint8List _id;
  Uint8List _state;
  final Map<String, GroupLocal> _groups = {};
  final Map<String, Map<String, GroupStoredMessage>> _messages = {};
  GroupPendingCreate? _pending;
  var _inWrite = false;

  @override
  Future<T> write<T>(Future<T> Function() body) async {
    if (_inWrite) throw StateError('nested write');
    _inWrite = true;
    try {
      return await body();
    } finally {
      _inWrite = false;
    }
  }

  @override
  Future<GroupDevice?> device() async => GroupDevice(id: _id, state: _state);

  @override
  Future<void> putDeviceState(Uint8List state) async => _state = state;

  @override
  Future<GroupLocal?> group(String groupId) async => _groups[groupId];

  int groupWrites = 0;
  @override
  Future<void> putGroup(GroupLocal group) async {
    groupWrites++;
    _groups[group.groupId] = group;
  }

  @override
  Future<void> deleteGroup(String groupId) async {
    _groups.remove(groupId);
  }

  @override
  Future<bool> hasMessage(String groupId, String messageId) async =>
      _messages[groupId]?.containsKey(messageId) ?? false;

  @override
  Future<GroupStoredMessage?> message(String groupId, String messageId) async =>
      _messages[groupId]?[messageId];

  @override
  Future<void> putMessage(GroupStoredMessage message) async =>
      (_messages[message.groupId] ??= {})[message.messageId] = message;

  @override
  Future<List<GroupStoredMessage>> messages(
    String groupId, {
    int limit = 50,
  }) async {
    final all = [
      for (final m in [...?_messages[groupId]?.values])
        if (!m.isReaction && !m.isTimer) m,
    ]..sort((a, b) => b.createdAtMicros.compareTo(a.createdAtMicros));
    return all.take(limit).toList();
  }

  @override
  Future<List<GroupStoredMessage>> reactions(
    String groupId, {
    int limit = 500,
  }) async {
    final all = [
      for (final m in [...?_messages[groupId]?.values])
        if (m.isReaction) m,
    ]..sort((a, b) => b.createdAtMicros.compareTo(a.createdAtMicros));
    return all.take(limit).toList();
  }

  // Edits as the vault store keeps them (its rules have their own test):
  // enough here for who may edit what, and in which order.
  final Map<String, List<GroupEdit>> _edits = {};
  final Map<String, List<GroupEdit>> _waiting = {};

  @override
  Future<void> putEdit(
    GroupEdit edit, {
    required bool Function(GroupStoredMessage target) allowed,
  }) async {
    final target = _messages[edit.groupId]?[edit.targetMessageId];
    if (target == null) {
      (_waiting[edit.targetMessageId] ??= []).add(edit);
    } else if (allowed(target)) {
      _apply(edit, target);
    }
  }

  void _apply(GroupEdit edit, GroupStoredMessage target) {
    final all = (_edits[edit.targetMessageId] ??= [])
      ..add(edit)
      ..sort((a, b) => a.createdAtMicros.compareTo(b.createdAtMicros));
    final original = target.originalContent ?? target.content!;
    final text = pb.MessageContent.fromBuffer(all.last.content).edit.newText;
    _messages[edit.groupId]![target.messageId] = GroupStoredMessage(
      groupId: target.groupId,
      messageId: target.messageId,
      createdAtMicros: target.createdAtMicros,
      mine: target.mine,
      epoch: target.epoch,
      content: (pb.MessageContent.fromBuffer(
        original,
      )..text = text).writeToBuffer(),
      check: target.check,
      senderDeviceId: target.senderDeviceId,
      editedAtMicros: all.last.createdAtMicros,
      originalContent: original,
      expiresAtMicros: target.expiresAtMicros,
    );
  }

  @override
  Future<void> applyWaitingEdits(
    String groupId,
    String messageId, {
    required bool Function(GroupStoredMessage target, GroupEdit edit) allowed,
  }) async {
    for (final edit in _waiting.remove(messageId) ?? const <GroupEdit>[]) {
      final target = _messages[groupId]![messageId]!;
      if (allowed(target, edit)) _apply(edit, target);
    }
  }

  @override
  Future<List<GroupEdit>> edits(String groupId, String messageId) async =>
      _edits[messageId] ?? const [];

  @override
  Future<GroupStoredMessage?> newestTimer(String groupId) async {
    final all = [
      for (final m in [...?_messages[groupId]?.values])
        if (m.isTimer) m,
    ]..sort((a, b) => b.createdAtMicros.compareTo(a.createdAtMicros));
    return all.isEmpty ? null : all.first;
  }

  final Map<String, int> _ttl = {};
  final Map<String, int> _renewed = {};

  @override
  Future<int?> lastSelfUpdate(String groupId) async => _renewed[groupId];

  @override
  Future<void> putLastSelfUpdate(String groupId, int micros) async =>
      _renewed[groupId] = micros;

  @override
  Future<int> disappearingTtl(String groupId) async => _ttl[groupId] ?? 0;

  @override
  Future<void> putDisappearingTtl(String groupId, int ttlSeconds) async =>
      _ttl[groupId] = ttlSeconds;

  @override
  Future<GroupPendingCreate?> pendingCreate() async => _pending;

  @override
  Future<void> putPendingCreate(GroupPendingCreate? pending) async =>
      _pending = pending;

  final Map<String, List<GroupPendingSend>> _pendingSends = {};

  @override
  Future<List<GroupPendingSend>> pendingSends(String groupId) async =>
      List<GroupPendingSend>.from(_pendingSends[groupId] ?? const []);

  @override
  Future<void> putPendingSend(String groupId, GroupPendingSend send) async {
    final list = _pendingSends.putIfAbsent(groupId, () => []);
    list.removeWhere((s) => s.idempotencyKey == send.idempotencyKey);
    list.add(send);
  }

  @override
  Future<void> deletePendingSend(String groupId, String idempotencyKey) async {
    _pendingSends[groupId]?.removeWhere(
      (s) => s.idempotencyKey == idempotencyKey,
    );
  }
}

// ------------------------------------------------------------------ server

class _Commit {
  _Commit(this.epoch, this.data, this.sender);

  final int epoch;
  final List<int> data;
  final String sender;
}

class _Msg {
  _Msg(this.id, this.sender, this.at, this.req);

  final String id;
  final String sender;
  final int at;
  final pb.SendGroupMessageRequest req;
  bool unsent = false;
  int changedAt = 0;
}

class _Group {
  _Group(this.id, this.name);

  final String id;
  final String name;
  final List<String> members = [];
  final List<String> admins = [];
  final Map<String, List<String>> devices = {};
  List<String> pending = [];
  final Map<String, List<String>> rejoin = {};
  int epoch = 1;
  final List<_Commit> commits = [];
  final List<_Msg> messages = [];
}

class _Server {
  final delays = <Duration>[];
  final ackKeys = <String>[];
  AppException? ackError;
  final Map<String, _Group> groups = {};
  final Map<String, String> deviceOwner = {};
  final Map<String, List<pb.GroupWelcome>> welcomes = {};
  final Map<String, Object> _replays = {};
  var _n = 0;
  var _clock = 1000000;

  /// Moves the server clock on (message times are server stamps).
  void advance(Duration d) => _clock += d.inSeconds;
  var _change = 0;
  String? hideDevice;
  bool loseNextAnswer = false;
  var rejoinCalls = 0;

  String _id() => (++_n).toRadixString(16).padLeft(32, '0');
  tpb.Timestamp _ts() => tpb.Timestamp(seconds: Int64(_clock++));

  T _maybeLose<T>(T value) {
    if (loseNextAnswer) {
      loseNextAnswer = false;
      throw const NetworkException('lost');
    }
    return value;
  }

  Never _stale(_Group g) =>
      throw StaleEpochException('stale', generation: 1, epoch: g.epoch);

  void _welcome(_Group g, pb.GroupMlsChange c, int builtOn) {
    for (final d in c.welcomeDeviceIds) {
      final owner = deviceOwner[d]!;
      if (!g.members.contains(owner)) {
        throw const ValidationException('welcome to a non-member');
      }
      (g.devices[owner] ??= []).add(d);
      g.rejoin[owner]?.remove(d);
      welcomes
          .putIfAbsent(d, () => [])
          .add(
            pb.GroupWelcome(
              id: _id(),
              groupId: g.id,
              mlsGeneration: Int64(1),
              mlsEpoch: Int64(builtOn),
              welcome: c.welcome,
            ),
          );
    }
    final senderOwner = deviceOwner[c.senderDeviceId]!;
    final own = g.devices[senderOwner] ??= [];
    if (!own.contains(c.senderDeviceId)) own.add(c.senderDeviceId);
  }

  void _applyCommit(_Group g, String uid, pb.GroupMlsChange c, int epoch) {
    if (epoch != g.epoch) _stale(g);
    g.commits.add(_Commit(epoch, c.commit, uid));
    g.epoch++;
  }

  pb.Group groupFor(String gid, String uid) {
    final g = groups[gid]!;
    return pb.Group(
      id: g.id,
      name: g.name,
      memberCount: g.members.length,
      callerIsAdmin: g.admins.contains(uid),
      encryption: GroupEncryption.GROUP_ENCRYPTION_MLS,
      mlsGeneration: Int64(1),
      mlsEpoch: Int64(g.epoch),
      pendingRemovalDeviceIds: g.pending,
      members: [
        for (final m in g.members)
          pb.GroupMember(
            user: cpb.AuthorSnapshot(userId: m),
            admin: g.admins.contains(m),
            deviceIds: [
              for (final d in g.devices[m] ?? const <String>[])
                if (d != hideDevice) d,
            ],
            rejoinDeviceIds: g.rejoin[m] ?? const [],
          ),
      ],
    );
  }

  pb.GroupMessage _msgFor(_Group g, _Msg m, String uid) => pb.GroupMessage(
    id: m.id,
    groupId: g.id,
    senderId: m.sender,
    fromSelf: m.sender == uid,
    createdAt: tpb.Timestamp(seconds: Int64(m.at)),
    encrypted: true,
    unsent: m.unsent,
    ciphertext: m.unsent ? null : m.req.ciphertext,
    reportCommitment: m.unsent ? null : m.req.reportCommitment,
    mlsGeneration: Int64(1),
    mlsEpoch: m.req.mlsEpoch,
    controlMessage: m.req.controlMessage,
  );

  void unsend(String gid, String id) {
    final m = groups[gid]!.messages.firstWhere((m) => m.id == id);
    m.unsent = true;
    m.changedAt = ++_change;
  }

  // RPCs, by caller.

  pb.Group create(String uid, pb.CreateGroupRequest r) {
    final replay = _replays[r.idempotencyKey];
    if (replay is String) return groupFor(replay, uid);
    final g = _Group(_id(), r.name)
      ..members.addAll([uid, ...r.memberIds])
      ..admins.add(uid);
    for (final m in r.memberIds) {
      final welcomed = r.mlsInit.welcomeDeviceIds.any(
        (d) => deviceOwner[d] == m,
      );
      if (!welcomed) {
        throw const ValidationException('a member without a welcome');
      }
    }
    g.commits.add(_Commit(0, r.mlsInit.commit, uid));
    _welcome(g, r.mlsInit, 0);
    groups[g.id] = g;
    _replays[r.idempotencyKey] = g.id;
    return groupFor(g.id, uid);
  }

  pb.Group add(String uid, pb.AddGroupMembersRequest r) {
    final g = groups[r.groupId]!;
    if (_replays[r.idempotencyKey] != null) {
      return _maybeLose(groupFor(g.id, uid));
    }
    if (g.pending.isNotEmpty) _stale(g);
    final epoch = r.mlsEpoch.toInt();
    if (epoch != g.epoch) _stale(g);
    g.members.addAll(r.memberIds);
    _applyCommit(g, uid, r.mls, epoch);
    _welcome(g, r.mls, epoch);
    _replays[r.idempotencyKey] = true;
    return _maybeLose(groupFor(g.id, uid));
  }

  pb.Group remove(String uid, pb.RemoveGroupMemberRequest r) {
    final g = groups[r.groupId]!;
    if (r.userId == uid) {
      g.pending = [...g.pending, ...?g.devices.remove(uid)];
    } else {
      _applyCommit(g, uid, r.mls, r.mlsEpoch.toInt());
      g.devices.remove(r.userId);
    }
    g.members.remove(r.userId);
    g.admins.remove(r.userId);
    return groupFor(g.id, uid);
  }

  pb.GroupMessage send(String uid, pb.SendGroupMessageRequest r) {
    final g = groups[r.groupId]!;
    if (r.mlsEpoch.toInt() != g.epoch || g.pending.isNotEmpty) _stale(g);
    final m = _Msg(_id(), uid, _clock++, r)..changedAt = ++_change;
    g.messages.add(m);
    return _msgFor(g, m, uid);
  }

  pb.ListGroupMessagesResponse list(String uid, pb.ListGroupMessagesRequest r) {
    final g = groups[r.groupId]!;
    final since = r.sinceToken.isEmpty ? 0 : int.parse(r.sinceToken);
    final rows = [
      for (final m in g.messages)
        if (m.changedAt > since) m,
    ]..sort((a, b) => a.changedAt.compareTo(b.changedAt));
    final out = [for (final m in rows) _msgFor(g, m, uid)];
    return pb.ListGroupMessagesResponse(
      messages: r.sinceToken.isEmpty ? out.reversed : out,
      sinceToken: '$_change',
    );
  }

  pb.CommitGroupResponse commit(String uid, pb.CommitGroupRequest r) {
    final g = groups[r.groupId]!;
    final builtOn = g.epoch;
    _applyCommit(g, uid, r.change, r.mlsEpoch.toInt());
    // As the server's applyGroupCommit: welcomed devices join their owner.
    if (r.change.welcomeDeviceIds.isNotEmpty) _welcome(g, r.change, builtOn);
    g.pending = [
      for (final d in g.pending)
        if (!r.removedDeviceIds.contains(d)) d,
    ];
    return pb.CommitGroupResponse(
      mlsGeneration: Int64(1),
      mlsEpoch: Int64(g.epoch),
    );
  }

  /// As the server's RejoinGroup: a listed device becomes a pending removal;
  /// the device is listed for re-adding.
  pb.Group rejoin(String uid, pb.RejoinGroupRequest r) {
    final g = groups[r.groupId]!;
    if (!g.members.contains(uid)) throw const NotFoundException('group');
    if (deviceOwner[r.deviceId] != uid) {
      throw const ValidationException('device_id');
    }
    rejoinCalls++;
    if (g.devices[uid]?.remove(r.deviceId) ?? false) {
      if (!g.pending.contains(r.deviceId)) g.pending.add(r.deviceId);
    }
    final list = g.rejoin[uid] ??= [];
    if (!list.contains(r.deviceId)) list.add(r.deviceId);
    return groupFor(r.groupId, uid);
  }

  /// Drops the commits up to [epoch] (commit retention).
  void expireCommits(String gid, int epoch) =>
      groups[gid]!.commits.removeWhere((c) => c.epoch <= epoch);

  pb.ListGroupCommitsResponse commits(pb.ListGroupCommitsRequest r) {
    final g = groups[r.groupId]!;
    return pb.ListGroupCommitsResponse(
      commits: [
        for (final c in g.commits)
          if (c.epoch > r.afterEpoch.toInt())
            pb.GroupCommit(
              mlsGeneration: Int64(1),
              mlsEpoch: Int64(c.epoch),
              commit: c.data,
              senderId: c.sender,
              createdAt: _ts(),
            ),
      ],
    );
  }
}

class _Api implements GroupApi {
  _Api(this.s, this.uid);

  final _Server s;
  final String uid;

  @override
  Future<pb.Group> createGroup(pb.CreateGroupRequest request) async =>
      s.create(uid, request);

  @override
  Future<pb.Group> getGroup(String groupId) async => s.groupFor(groupId, uid);

  @override
  Future<pb.Group> addMembers(pb.AddGroupMembersRequest request) async =>
      s.add(uid, request);

  @override
  Future<pb.Group> removeMember(pb.RemoveGroupMemberRequest request) async =>
      s.remove(uid, request);

  @override
  Future<pb.GroupMessage> send(pb.SendGroupMessageRequest request) async =>
      s.send(uid, request);

  @override
  Future<pb.ListGroupMessagesResponse> listMessages(
    pb.ListGroupMessagesRequest request,
  ) async => s.list(uid, request);

  @override
  Future<pb.CommitGroupResponse> commit(pb.CommitGroupRequest request) async =>
      s.commit(uid, request);

  @override
  Future<pb.ListGroupCommitsResponse> listCommits(
    pb.ListGroupCommitsRequest request,
  ) async => s.commits(request);

  @override
  Future<pb.ListGroupWelcomesResponse> listWelcomes(String deviceId) async =>
      pb.ListGroupWelcomesResponse(welcomes: s.welcomes[deviceId] ?? const []);

  @override
  Future<void> ackWelcomes(pb.AckGroupWelcomesRequest request) async {
    s.ackKeys.add(request.idempotencyKey);
    if (s.ackError case final error?) throw error;
    s.welcomes[request.deviceId]?.removeWhere(
      (w) => request.ids.contains(w.id),
    );
  }

  @override
  Future<pb.Group> rejoin(pb.RejoinGroupRequest request) async =>
      s.rejoin(uid, request);
}
