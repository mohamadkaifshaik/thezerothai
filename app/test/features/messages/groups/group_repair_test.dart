import 'dart:convert';

import 'package:dzeroth/core/crypto/crypto_types.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/keys/domain/device_code.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/groups/domain/group_chats.dart'
    show groupReactionsOf;
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto_ports.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

import 'group_world.dart';

// A group keeps working when something fails (audit R1, R2, R5): failures
// that may pass, a commit no device can apply, an admin's reset, and this
// device's own controls after a lost answer. Every rule over both stores.

void main() {
  group('in memory', () => _tests(vault: false));
  group('in the vault', () => _tests(vault: true));
}

void _tests({required bool vault}) {
  late FakeGroupServer server;
  late GroupWorld world;
  late GroupCrypto a1;
  late GroupCrypto b1;
  late GroupCrypto c1;
  late String gid;

  setUp(() async {
    server = FakeGroupServer();
    world = GroupWorld(server, vault: vault);
    addTearDown(world.close);
    for (final (user, name) in [
      ('alice', 'a1'),
      ('alice', 'a2'),
      ('bob', 'b1'),
      ('carol', 'c1'),
      ('dan', 'd1'),
    ]) {
      await world.addDevice(user, name);
    }
    a1 = world.crypto('a1');
    b1 = world.crypto('b1');
    c1 = world.crypto('c1');
    gid = (await a1.createGroup(name: 'Trip', memberIds: ['bob', 'carol'])).id;
    await b1.sync(gid);
    await c1.sync(gid);
  });

  /// Time enough for another attempt.
  void later() => world.clock = world.clock.add(kGroupRetrySpacing);

  Future<GroupMessageLocalState?> stateOf(String name, String id) async =>
      (await world.store(name).message(gid, id))?.state;

  group('a failure that may pass', () {
    for (final code in [
      MlsErrorCode.internal,
      MlsErrorCode.deadline,
      MlsErrorCode.unavailable,
    ]) {
      test('${code.name}: the message is read by a later sync', () async {
        final sent = await a1.sendText(gid, 'do not lose me');
        world.engine('b1').fail = code;
        final r = await b1.sync(gid);
        expect(r.joined, isTrue);
        expect(r.complete, isFalse);
        expect(r.retryAfter, kGroupRetrySpacing);
        expect(await stateOf('b1', sent.id), isNull, reason: 'still waiting');

        world.engine('b1').fail = null;
        later();
        final again = await b1.sync(gid);
        expect(again.complete, isTrue);
        expect(again.retryAfter, isNull);
        expect(await world.texts('b1', gid), ['do not lose me']);
        expect(await world.store('b1').retries(gid), isEmpty);
      });
    }

    test(
      'an engine that is down is no message\'s fault, however long',
      () async {
        final sent = await a1.sendText(gid, 'patient');
        world.engine('b1').down = true;
        for (var i = 0; i < 10; i++) {
          later();
          await b1.sync(gid);
        }
        expect(await stateOf('b1', sent.id), isNull);
        world.engine('b1').down = false;
        await b1.sync(gid);
        expect(await world.texts('b1', gid), ['patient']);
      },
    );

    test(
      'one message that always fails is given up; the rest are not',
      () async {
        final bad = await a1.sendText(gid, 'poison');
        final cipher = server.groups[gid]!.messages.single.req.ciphertext;
        await a1.sendText(gid, 'after it');
        await c1.sendText(gid, 'from carol');
        world.engine('b1')
          ..fail = MlsErrorCode.internal
          ..failWhen = (w) => base64Encode(w) == base64Encode(cipher);

        await b1.sync(gid);
        // Carol's is read at once; Alice's next one waits behind the failure.
        expect(await world.texts('b1', gid), ['from carol']);
        final tries = world.engine('b1').processed;
        await b1.sync(gid);
        expect(
          world.engine('b1').processed,
          tries,
          reason: 'not again so soon',
        );
        later();
        await b1.sync(gid);
        expect(await stateOf('b1', bad.id), isNull, reason: 'two failures');
        later();
        final r = await b1.sync(gid);
        expect(
          await stateOf('b1', bad.id),
          GroupMessageLocalState.undecryptable,
        );
        expect(await world.texts('b1', gid), ['from carol', 'after it']);
        expect(r.complete, isTrue);
      },
    );

    test('a commit is tried again, not skipped and not blamed', () async {
      await a1.addMembers(gid, ['dan']);
      await a1.sendText(gid, 'hi dan');
      world.engine('b1').fail = MlsErrorCode.internal;
      final r = await b1.sync(gid);
      expect(r.repair, isNull);
      expect(r.retryAfter, kGroupRetrySpacing);
      expect(r.epoch, 1);
      expect(server.rejoinCalls, 0);
      world.engine('b1').fail = null;
      later();
      expect((await b1.sync(gid)).epoch, 2);
      expect(await world.texts('b1', gid), ['hi dan']);
    });

    test(
      'a waiting message is not left behind by the commits after it',
      () async {
        final sent = await a1.sendText(gid, 'epoch one');
        final cipher = server.groups[gid]!.messages.single.req.ciphertext;
        for (var i = 0; i < 3; i++) {
          await a1.addMembers(gid, ['dan']);
          await a1.removeMember(gid, 'dan');
        }
        world.engine('b1')
          ..fail = MlsErrorCode.internal
          ..failWhen = (w) => base64Encode(w) == base64Encode(cipher);
        final r = await b1.sync(gid);
        expect(
          r.epoch,
          1 + kGroupPastEpochs,
          reason: 'as far as it can be read',
        );
        expect(r.retryAfter, kGroupRetrySpacing);
        expect(await stateOf('b1', sent.id), isNull);
        // It is settled in the end, and the group goes on.
        later();
        await b1.sync(gid);
        later();
        expect((await b1.sync(gid)).epoch, server.groups[gid]!.epoch);
      },
    );

    test(
      'a write that fails after the message was opened loses nothing',
      () async {
        if (world.store('b1') case final FlakyVaultStore store) {
          await a1.sendText(gid, 'twice lucky');
          store.failPutMessage = 1;
          await expectLater(b1.sync(gid), throwsStateError);
          await b1.sync(gid);
          expect(await world.texts('b1', gid), ['twice lucky']);
        }
      },
    );
  });

  group('a commit no device can apply', () {
    final junk = utf8.encode('not a commit of this group');

    test('stops every device, names the one that sent it, and is told to the '
        'server once', () async {
      await a1.sendText(gid, 'before');
      await b1.sync(gid);
      server.storeCommit(gid, 'carol', groupDev('c1'), junk);

      for (final (name, crypto) in [('a1', a1), ('b1', b1)]) {
        for (var i = 0; i < 3; i++) {
          final r = await crypto.sync(gid);
          expect(r.joined, isFalse, reason: name);
          expect(r.removed, isFalse, reason: name);
          expect(r.rejoining, isTrue, reason: name);
          final repair = r.repair!;
          expect((repair.generation, repair.epoch), (1, 1), reason: name);
          expect(repair.senderId, 'carol', reason: name);
          expect(repair.senderDeviceId, groupDev('c1'), reason: name);
          expect(
            repair.senderDeviceCode,
            deviceCode(world.keyDevice('c1').key),
            reason: name,
          );
        }
        expect(await world.texts(name, gid), ['before'], reason: name);
      }
      expect(server.badCommits, [
        (groupDev('a1'), 1, 1),
        (groupDev('b1'), 1, 1),
      ]);
      await expectLater(
        b1.sendText(gid, 'nobody would read this'),
        throwsA(
          isA<GroupCryptoException>().having(
            (e) => e.failure,
            'failure',
            GroupCryptoFailure.notJoined,
          ),
        ),
      );
      // It survives a restart.
      world.restart('b1');
      expect((await world.crypto('b1').sync(gid)).repair, isNotNull);
    });

    test(
      'a commit from before devices were recorded names its sender only',
      () async {
        server.storeCommit(gid, 'carol', groupDev('c1'), junk);
        server.groups[gid]!.commits.last.senderDevice = '';
        final repair = (await b1.sync(gid)).repair!;
        expect(repair.senderId, 'carol');
        expect(repair.senderDeviceId, isEmpty);
        expect(repair.senderDeviceCode, isNull);
      },
    );

    test('a message stored as a commit moves nothing', () async {
      await c1.sendText(gid, 'hello');
      final wire = server.groups[gid]!.messages.single.req.ciphertext;
      server.storeCommit(gid, 'carol', groupDev('c1'), wire);
      final r = await b1.sync(gid);
      expect(r.repair, isNotNull);
      expect((await world.store('b1').group(gid))!.epoch, 1);
    });

    test(
      'one device alone is brought back by any member, with no reset',
      () async {
        await a1.addMembers(gid, ['dan']);
        final commit = server.groups[gid]!.commits.last.data;
        world.engine('b1')
          ..fail = MlsErrorCode.badInput
          ..failWhen = (w) => base64Encode(w) == base64Encode(commit);
        expect((await b1.sync(gid)).repair, isNotNull);

        await c1.sync(gid);
        expect(
          await c1.addRejoinDevices(gid, server.groupFor(gid, 'carol')),
          1,
        );
        await a1.sendText(gid, 'back together');
        final back = await b1.sync(gid);
        expect(back.joined, isTrue);
        expect(back.repair, isNull);
        expect(await world.store('b1').repair(gid), isNull);
        expect(await world.texts('b1', gid), ['back together']);
        expect(server.resetCalls, 0);
      },
    );

    test('once brought back, a passing failure is only that', () async {
      server.storeCommit(gid, 'carol', groupDev('c1'), junk);
      expect((await b1.sync(gid)).repair, isNotNull);
      await a1.resetEncryption(gid, generation: 1);
      await a1.addMembers(gid, ['dan']);
      world.engine('b1').fail = MlsErrorCode.internal;
      final r = await b1.sync(gid);
      expect(r.retryAfter, kGroupRetrySpacing);
      expect(r.repair, isNull);
      expect(r.joined, isTrue);
    });

    test('an app that can apply it after an update carries on', () async {
      await a1.addMembers(gid, ['dan']);
      world.engine('b1').fail = MlsErrorCode.badInput;
      expect((await b1.sync(gid)).repair, isNotNull);
      world.engine('b1').fail = null;
      final r = await b1.sync(gid);
      expect(r.joined, isTrue);
      expect(r.repair, isNull);
      expect(await world.store('b1').repair(gid), isNull);
    });
  });

  group('an admin\'s reset', () {
    final junk = utf8.encode('junk');

    Future<void> everyoneReads(String text, {int generation = 2}) async {
      for (final name in ['a1', 'a2', 'b1', 'c1']) {
        final r = await world.crypto(name).sync(gid);
        expect(r.joined, isTrue, reason: name);
        expect(r.repair, isNull, reason: name);
        final local = (await world.store(name).group(gid))!;
        expect(local.generation, generation, reason: name);
        expect(await world.texts(name, gid), contains(text), reason: name);
        expect(
          (await world.crypto(name).verify(server.groupFor(gid, 'alice')))
              .trusted,
          isTrue,
          reason: name,
        );
      }
    }

    test('gets every device going again and keeps their history', () async {
      final old = await a1.sendText(gid, 'before');
      for (final c in [b1, c1, world.crypto('a2')]) {
        await c.sync(gid);
      }
      server.storeCommit(gid, 'carol', groupDev('c1'), junk);
      for (final c in [a1, b1]) {
        expect((await c.sync(gid)).repair, isNotNull);
      }
      // The device it came from has no one else to name; it just asks back in.
      final sender = await c1.sync(gid);
      expect((sender.repair, sender.rejoining), (null, true));

      final group = await a1.resetEncryption(gid, generation: 1);
      expect(group.mlsGeneration.toInt(), 2);
      expect(server.resetsBy, ['alice']);
      await a1.sendText(gid, 'fresh start');
      await everyoneReads('fresh start');
      expect(await world.texts('b1', gid), ['fresh start', 'before']);

      // Everything works in the new generation, both ways, and after a restart.
      world.restart('b1');
      await world.crypto('b1').sendReaction(gid, old.id, '👍');
      final sent = await world.crypto('b1').sendText(gid, 'typo');
      await world.crypto('b1').sendEdit(gid, sent.id, 'fixed');
      await a1.addMembers(gid, ['dan']);
      await a1.sendText(gid, 'and dan');
      await everyoneReads('and dan');
      expect(await world.texts('c1', gid), contains('fixed'));
      await world.crypto('d1').sync(gid);
      expect(await world.texts('d1', gid), ['and dan']);
    });

    test('a device that was away reads what came before it first', () async {
      await a1.sendText(gid, 'sent while bob was away');
      await a1.addMembers(gid, ['dan']);
      await a1.sendText(gid, 'and this');
      await a1.resetEncryption(gid, generation: 1);
      await a1.sendText(gid, 'after the reset');
      // A push joins waiting welcomes first; the old keys must outlive that.
      expect(await b1.joinFromWelcomes(), isEmpty);
      await b1.sync(gid);
      expect(await world.texts('b1', gid), [
        'after the reset',
        'and this',
        'sent while bob was away',
      ]);
      expect((await world.store('b1').group(gid))!.generation, 2);
    });

    test(
      'a failure that may pass keeps the old keys until it is over',
      () async {
        await a1.sendText(gid, 'old but not lost');
        final cipher = server.groups[gid]!.messages.single.req.ciphertext;
        await a1.resetEncryption(gid, generation: 1);
        world.engine('b1')
          ..fail = MlsErrorCode.internal
          ..failWhen = (w) => base64Encode(w) == base64Encode(cipher);
        final r = await b1.sync(gid);
        expect(r.retryAfter, isNotNull);
        expect((await world.store('b1').group(gid))!.generation, 1);
        world.engine('b1').fail = null;
        later();
        await b1.sync(gid);
        expect(await world.texts('b1', gid), ['old but not lost']);
        expect((await world.store('b1').group(gid))!.generation, 2);
      },
    );

    test('what only the old keys could open says so', () async {
      server.storeCommit(gid, 'carol', groupDev('c1'), junk);
      await b1.sync(gid);
      // Carol's app went on alone in an epoch no one else reached.
      final g = server.groups[gid]!..pending = [];
      final lost = server.send(
        'carol',
        pb.SendGroupMessageRequest(
          idempotencyKey: 'x',
          groupId: gid,
          ciphertext: utf8.encode('unreachable'),
          mlsGeneration: Int64(g.generation),
          mlsEpoch: Int64(g.epoch),
        ),
      );
      await a1.resetEncryption(gid, generation: 1);
      await b1.sync(gid);
      expect(
        await stateOf('b1', lost.id),
        GroupMessageLocalState.undecryptable,
      );
    });

    test(
      'its lost answer is recognised, by a sync or by trying again',
      () async {
        for (final again in ['a sync', 'the same button']) {
          final before = server.groups[gid]!.generation;
          server.loseAnswers = 3;
          await expectLater(
            a1.resetEncryption(gid, generation: before),
            throwsA(isA<NetworkException>()),
          );
          world.restart('a1');
          a1 = world.crypto('a1');
          if (again == 'a sync') {
            expect((await a1.sync(gid)).joined, isTrue);
          } else {
            await a1.resetEncryption(gid, generation: before);
          }
          expect(server.groups[gid]!.generation, before + 1, reason: again);
          expect(await world.store('a1').pendingReset(gid), isNull);
          await a1.sendText(gid, 'after $again');
          await b1.sync(gid);
          expect(await world.texts('b1', gid), contains('after $again'));
        }
      },
    );

    test('one that never reached the server is sent again as it was', () async {
      // Offline for every try of the first press.
      Future<void> offline() async {
        server.beforeReset = offline;
        throw const NetworkException('offline');
      }

      server.beforeReset = offline;
      await expectLater(
        a1.resetEncryption(gid, generation: 1),
        throwsA(isA<NetworkException>()),
      );
      final kept = (await world.store('a1').pendingReset(gid))!;
      server.beforeReset = null;
      expect((await a1.sync(gid)).joined, isTrue, reason: 'nothing changed');
      final claims = world.keys.claims.length;
      await a1.resetEncryption(gid, generation: 1);
      expect(world.keys.claims, hasLength(claims), reason: 'the same bytes');
      expect(server.groups[gid]!.commits.last.data, kept.request.change.commit);
    });

    test('two admins at once make one new generation', () async {
      server.groups[gid]!.admins.add('bob');
      server.storeCommit(gid, 'carol', groupDev('c1'), junk);
      await a1.sync(gid);
      await b1.sync(gid);
      // Bob's reset is on its way when Alice's gets there first.
      server.beforeReset = () async {
        await a1.resetEncryption(gid, generation: 1);
      };
      final seen = await b1.resetEncryption(gid, generation: 1);
      expect(seen.mlsGeneration.toInt(), 2);
      expect(server.resetsBy, ['alice']);
      // And a press on a banner that is out of date does nothing.
      await b1.resetEncryption(gid, generation: 1);
      expect(server.groups[gid]!.generation, 2);
      await b1.sendText(gid, 'one group');
      await everyoneReads('one group');
    });

    test('a device it could not welcome is brought back after it', () async {
      final packages = world.keyDevice('c1').packages;
      final kept = [...packages];
      packages.clear();
      await a1.resetEncryption(gid, generation: 1);
      final waiting = await c1.sync(gid);
      expect(waiting.joined, isFalse);
      expect(waiting.rejoining, isTrue);
      expect(await world.store('c1').group(gid), isNull);
      packages.addAll(kept);
      await b1.sync(gid);
      expect(await b1.addRejoinDevices(gid, server.groupFor(gid, 'bob')), 1);
      await a1.sendText(gid, 'welcome back carol');
      await everyoneReads('welcome back carol');
    });

    test(
      'with the flag off nothing changes, and rejoining still works',
      () async {
        server
          ..resetOn = false
          ..storeCommit(gid, 'carol', groupDev('c1'), junk);
        await expectLater(
          a1.resetEncryption(gid, generation: 1),
          throwsA(isA<FeatureDisabledException>()),
        );
        expect(server.groups[gid]!.generation, 1);
        expect(await world.store('a1').pendingReset(gid), isNull);
        final r = await a1.sync(gid);
        expect(r.repair, isNotNull);
        expect(r.rejoining, isTrue);
      },
    );

    test('needs someone else to welcome', () async {
      for (final name in ['b1', 'c1']) {
        world.keyDevice(name).packages.clear();
      }
      await expectLater(
        a1.resetEncryption(gid, generation: 1),
        throwsA(
          isA<GroupCryptoException>().having(
            (e) => e.failure,
            'failure',
            GroupCryptoFailure.nobodyToAdd,
          ),
        ),
      );
      expect(server.resetCalls, 0);
    });
  });

  // Audit R5: the content of a control whose answer was lost is on this
  // device; it applies here as it does for everyone else.
  group('this device\'s own control after a lost answer', () {
    late pb.GroupMessage target;

    setUp(() async {
      target = await a1.sendText(gid, 'dinner at 6');
      await b1.sync(gid);
      server.loseAnswers = 1 + kGroupUnknownOutcomeRetries;
    });

    /// The send fails for good; the app starts again and syncs.
    Future<void> lost(Future<Object?> Function() send) async {
      await expectLater(send(), throwsA(isA<NetworkException>()));
      expect(server.loseAnswers, 0);
      world.restart('a1');
      a1 = world.crypto('a1');
      await a1.sync(gid);
      await b1.sync(gid);
      expect(await world.store('a1').pendingSends(gid), isEmpty);
    }

    test('an edit', () async {
      await lost(() => a1.sendEdit(gid, target.id, 'dinner at 7'));
      expect(await world.texts('a1', gid), ['dinner at 7']);
      expect(await world.texts('b1', gid), ['dinner at 7']);
      expect(await a1.edits(gid, target.id), hasLength(1));
    });

    test('a reaction', () async {
      await lost(() => a1.sendReaction(gid, target.id, '👍'));
      final group = server.groupFor(gid, 'alice');
      for (final c in [a1, b1]) {
        final r = groupReactionsOf(await c.reactions(gid), group);
        expect(r[target.id]!.single.count, 1);
      }
      expect(
        groupReactionsOf(
          await a1.reactions(gid),
          group,
        )[target.id]!.single.mine,
        isTrue,
      );
    });

    test('a timer', () async {
      await lost(() => a1.setDisappearingTimer(gid, 86400));
      expect(await a1.disappearingTimer(gid), 86400);
      expect(await b1.disappearingTimer(gid), 86400);
    });

    test('a message, even once the group moved past its epoch', () async {
      await expectLater(
        a1.sendText(gid, 'mine'),
        throwsA(isA<NetworkException>()),
      );
      await b1.sync(gid);
      for (var i = 0; i < kGroupPastEpochs + 1; i++) {
        server.groups[gid]!.pending = ['gone-device-00000$i'];
        await b1.sendText(gid, 'rotation $i');
      }
      await a1.sync(gid);
      final row = await world
          .store('a1')
          .message(gid, server.groups[gid]!.messages[1].id);
      expect(decodeMessageContentLenient(row!.content!).text, 'mine');
      expect(row.mine, isTrue);
    });
  });
}
