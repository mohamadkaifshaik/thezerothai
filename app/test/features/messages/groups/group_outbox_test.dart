import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart'
    show UnsentDiscard;
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto.dart';
import 'package:dzeroth/features/messages/groups/domain/group_crypto_ports.dart';
import 'package:flutter_test/flutter_test.dart';

import 'group_world.dart';

// The outbox of an encrypted group (audit R3): what was written is sent once,
// in order, whatever happens to the app or the network in between.

void main() {
  for (final vault in [false, true]) {
    group(vault ? 'in the vault' : 'in memory', () {
      late FakeGroupServer server;
      late GroupWorld world;
      late String gid;

      setUp(() async {
        server = FakeGroupServer();
        world = GroupWorld(server, vault: vault);
        await world.addDevice('alice', 'a1');
        await world.addDevice('bob', 'b1');
        gid =
            (await world
                    .crypto('a1')
                    .createGroup(name: 'g', memberIds: ['bob']))
                .id;
        await world.crypto('b1').sync(gid);
        await world.crypto('a1').sync(gid);
      });
      tearDown(() => world.close());

      GroupCrypto alice() => world.crypto('a1');

      Future<List<GroupOutboxRow>> rows() async =>
          (await world.store('a1').outbox(gid)).rows;

      List<String> sentTexts() => [
        for (final m in server.groups[gid]!.messages) m.id,
      ];

      /// Bob reads everything: what the group got, oldest first.
      Future<List<String>> atBob() async {
        await world.crypto('b1').sync(gid);
        return (await world.texts('b1', gid)).reversed.toList();
      }

      Future<List<String>> atAlice() async =>
          (await world.texts('a1', gid)).reversed.toList();

      /// Every key went out with one ciphertext only.
      void expectSameBytes() {
        final byKey = <String, List<int>>{};
        for (final r in server.sends) {
          final before = byKey.putIfAbsent(
            r.idempotencyKey,
            () => r.ciphertext,
          );
          expect(r.ciphertext, before, reason: 'other bytes under a used key');
        }
      }

      test('texts go out in order and are kept as sent', () async {
        final events = <GroupOutboxEvent>[];
        final sub = alice().outboxEvents.listen(events.add);
        for (final t in ['one', 'two', 'three']) {
          await alice().queueText(gid, 'l-$t', t);
        }
        expect((await rows()).map((r) => r.encrypted), [false, false, false]);
        expect(server.sends, isEmpty);
        final drained = await alice().drain(gid);
        expect((drained.sent, drained.retryAfter), (3, null));
        expect(await rows(), isEmpty);
        expect(await atBob(), ['one', 'two', 'three']);
        expect(await atAlice(), ['one', 'two', 'three']);
        await pumpEventQueue();
        expect([for (final e in events) ?e.sent?.id], sentTexts());
        await sub.cancel();
      });

      test('killed at every step: nothing is lost, nothing is sent twice, and '
          'a key never goes out with other bytes', () async {
        const texts = ['one', 'two', 'three'];
        // How many steps an undisturbed run takes.
        Future<void> run(GroupCrypto crypto, int round) async {
          for (final t in texts) {
            await crypto.queueText(gid, 'l-$round-$t', '$round $t');
          }
          await crypto.drain(gid);
        }

        final kill = world.kill('a1');
        final from = kill.steps;
        await run(alice(), 0);
        final steps = kill.steps - from;
        expect(steps, greaterThan(20));

        final expected = [for (final t in texts) '0 $t'];
        for (var at = 0; at < steps; at++) {
          final round = at + 1;
          kill.after = at;
          var written = 0;
          try {
            for (final t in texts) {
              await alice().queueText(gid, 'l-$round-$t', '$round $t');
              written++;
            }
            await alice().drain(gid);
          } on StateError {
            // Dead.
          }
          world.restart('a1');
          // What the user was told was written goes out; a text whose write
          // did not answer may be there too, and is written again under its
          // own id by nobody (the composer still holds it).
          final left = await rows();
          final known = {
            for (final r in left) decodeMessageContentLenient(r.content).text,
          };
          await alice().drain(gid);
          expect(await rows(), isEmpty, reason: 'step $at');
          final now = await atBob();
          final mine = [
            for (final t in now)
              if (t.startsWith('$round ')) t,
          ];
          expect(mine, [
            for (final t in texts.take(mine.length)) '$round $t',
          ], reason: 'step $at: each once, in order');
          expect(
            mine.length,
            greaterThanOrEqualTo(written),
            reason: 'step $at: written and lost ($known)',
          );
          expected.addAll(mine);
        }
        expect(await atBob(), expected);
        expect(await atAlice(), expected);
        expectSameBytes();
      });

      test('lost answers: the same bytes under the same key, once', () async {
        await alice().queueText(gid, 'l1', 'hello');
        server.loseAnswers = 3;
        final first = await alice().drain(gid);
        expect((first.sent, first.retryAfter), (0, kGroupOutboxRetry));
        expect((await rows()).single.encrypted, isTrue);
        world.restart('a1');
        expect((await alice().drain(gid)).sent, 1);
        expect(server.sends, hasLength(4));
        expect({for (final r in server.sends) r.idempotencyKey}, hasLength(1));
        expectSameBytes();
        expect(await atBob(), ['hello']);
        expect(await atAlice(), ['hello']);
      });

      test('a lost answer whose message comes back in the list: kept once, '
          'and never sent again', () async {
        await alice().queueText(gid, 'l1', 'hello');
        server.loseAnswers = 3;
        await alice().drain(gid);
        world.restart('a1');
        await alice().sync(gid);
        expect(await rows(), isEmpty);
        expect(await atAlice(), ['hello']);
        expect((await alice().drain(gid)).sent, 0);
        expect(server.sends, hasLength(3));
      });

      test('the group moved on while offline: encrypted again under a new key, '
          'sent once', () async {
        await alice().queueText(gid, 'l1', 'hello');
        await alice().queueText(gid, 'l2', 'again');
        // Encrypted, and never at the server.
        server.refuseSends.addAll(
          List.filled(3, const NetworkException('gone')),
        );
        await alice().drain(gid);
        final before = (await rows()).first;
        await world.addDevice('carol', 'c1');
        // Another member's commit: Alice's epoch is old.
        final bob = world.crypto('b1');
        server.groups[gid]!.admins.add('bob');
        await bob.addMembers(gid, ['carol']);
        await world.crypto('c1').sync(gid);
        world.restart('a1');
        expect((await alice().drain(gid)).sent, 2);
        expect(await atBob(), ['hello', 'again']);
        await world.crypto('c1').sync(gid);
        expect((await world.texts('c1', gid)).reversed, [
          'hello',
          'again',
        ], reason: 'the newest member reads it: it is of the new epoch');
        expect(
          server.groups[gid]!.messages.map((m) => m.req.idempotencyKey),
          isNot(contains(before.key)),
        );
        expectSameBytes();
      });

      test('offline for the whole of it, then on a new launch', () async {
        server.offline = true;
        await alice().queueText(gid, 'l1', 'hello');
        expect((await alice().drain(gid)).retryAfter, kGroupOutboxRetry);
        world.restart('a1');
        await alice().queueText(gid, 'l2', 'still offline');
        await alice().drain(gid);
        server.offline = false;
        world.restart('a1');
        await alice().drain(gid);
        expect(await atBob(), ['hello', 'still offline']);
      });

      test('a refused text holds the ones behind it until it is sent again or '
          'deleted', () async {
        server.refuseSends.add(const RateLimitedException('slow down'));
        await alice().queueText(gid, 'l1', 'one');
        await alice().queueText(gid, 'l2', 'two');
        await alice().drain(gid);
        expect((await rows()).map((r) => r.lastError), [
          'RateLimitedException',
          null,
        ]);
        expect(alice().sendErrorOf('l1'), isA<RateLimitedException>());
        // A new launch does not try it by itself.
        world.restart('a1');
        await alice().drain(gid);
        expect(server.sends, hasLength(1));
        final key = (await rows()).first.key;
        await alice().retryQueued(gid, 'l1');
        await alice().drain(gid);
        expect(server.sends[1].idempotencyKey, key);
        expectSameBytes();
        expect(await atBob(), ['one', 'two']);

        server.refuseSends.add(const RateLimitedException('slow down'));
        await alice().queueText(gid, 'l3', 'three');
        await alice().queueText(gid, 'l4', 'four');
        await alice().drain(gid);
        expect(await alice().discardQueued(gid, 'l3'), UnsentDiscard.discarded);
        await alice().drain(gid);
        expect(await atBob(), ['one', 'two', 'four']);
      });

      test('a refused reaction holds nothing up, and is told', () async {
        final events = <GroupOutboxEvent>[];
        final sub = alice().outboxEvents.listen(events.add);
        await alice().queueText(gid, 'l1', 'one');
        await alice().drain(gid);
        final id = sentTexts().single;
        server.refuseSends.add(const RateLimitedException('slow down'));
        await alice().queueReaction(gid, 'l2', id, '👍');
        await alice().queueText(gid, 'l3', 'two');
        await alice().drain(gid);
        expect(await atBob(), ['one', 'two']);
        await pumpEventQueue();
        expect(events.where((e) => e.dropped != null), hasLength(1));
        await sub.cancel();
      });

      test('an edit and a reaction written offline arrive; an edit that comes '
          'too late is told, not sent', () async {
        world.clock = DateTime.fromMillisecondsSinceEpoch(1000000 * 1000);
        await alice().queueText(gid, 'l1', 'helo');
        await alice().drain(gid);
        final id = sentTexts().single;
        await alice().queueEdit(gid, 'l2', id, 'hello');
        await alice().queueReaction(gid, 'l3', id, '👍');
        await alice().drain(gid);
        expect(await atAlice(), ['hello']);
        expect(await atBob(), ['hello']);
        expect(await world.crypto('b1').reactions(gid), hasLength(1));

        await alice().queueEdit(gid, 'l4', id, 'too late');
        world.clock = world.clock.add(const Duration(hours: 1));
        final sends = server.sends.length;
        await alice().drain(gid);
        expect(server.sends, hasLength(sends));
        expect(await rows(), isEmpty);
        expect(await atAlice(), ['hello']);
      });

      test('deleting a row whose bytes may have arrived asks the group '
          'first', () async {
        await alice().queueText(gid, 'l1', 'did it?');
        server.loseAnswers = 3;
        await alice().drain(gid);
        server.offline = true;
        expect(await alice().discardQueued(gid, 'l1'), UnsentDiscard.held);
        expect(await rows(), hasLength(1));
        server.offline = false;
        expect(await alice().discardQueued(gid, 'l1'), UnsentDiscard.delivered);
        expect(await atAlice(), ['did it?']);

        await alice().queueText(gid, 'l2', 'never');
        server.refuseSends.addAll(
          List.filled(3, const NetworkException('gone')),
        );
        await alice().drain(gid);
        expect(await alice().discardQueued(gid, 'l2'), UnsentDiscard.discarded);
        await alice().drain(gid);
        expect(await atBob(), ['did it?']);
      });

      test('no longer a member: the row says so and is not sent', () async {
        await alice().queueText(gid, 'l1', 'hello');
        server.groups[gid]!
          ..members.remove('alice')
          ..devices.remove('alice');
        await alice().drain(gid);
        expect(server.sends, isEmpty);
        expect((await rows()).single.lastError, 'NotFoundException');
      });

      test('leaving deletes what waited', () async {
        server.offline = true;
        await alice().queueText(gid, 'l1', 'hello');
        await alice().drain(gid);
        server.offline = false;
        await alice().leave(gid);
        expect(await rows(), isEmpty);
        expect(await alice().outboxGroups(), isEmpty);
      });

      test(
        'two drains at once and a text written meanwhile: once each',
        () async {
          await alice().queueText(gid, 'l1', 'one');
          final a = alice().drain(gid);
          final b = alice().drain(gid);
          await alice().queueText(gid, 'l2', 'two');
          final c = alice().drain(gid);
          await Future.wait([a, b, c]);
          expect(await atBob(), ['one', 'two']);
          expect(server.sends, hasLength(2));
        },
      );
    });
  }
  group('in the vault only', () {
    late FakeGroupServer server;
    late GroupWorld world;
    late String gid;

    setUp(() async {
      server = FakeGroupServer();
      world = GroupWorld(server, vault: true);
      await world.addDevice('alice', 'a1');
      await world.addDevice('bob', 'b1');
      gid =
          (await world.crypto('a1').createGroup(name: 'g', memberIds: ['bob']))
              .id;
      await world.crypto('b1').sync(gid);
      await world.crypto('a1').sync(gid);
    });
    tearDown(() => world.close());

    GroupCrypto alice() => world.crypto('a1');
    Future<List<String>> atBob() async {
      await world.crypto('b1').sync(gid);
      return (await world.texts('b1', gid)).reversed.toList();
    }

    Future<GroupOutboxRead> outbox() => world.store('a1').outbox(gid);
    Future<void> damage(String localId) =>
        world.databases['a1']!.customStatement(
          "UPDATE vault_outbox SET content = x'00' WHERE local_id = ?",
          [localId],
        );

    test(
      'a new launch over the same file sends what the last one wrote',
      () async {
        server.offline = true;
        await alice().queueText(gid, 'l1', 'hello');
        await alice().drain(gid);
        server.offline = false;
        await world.reopenVault('a1');
        expect(await alice().outboxGroups(), [gid]);
        await alice().drain(gid);
        expect(await atBob(), ['hello']);
      },
    );

    test('one damaged row of five: held in this launch, set aside in the '
        'next, and the other four go out in order', () async {
      for (var i = 1; i <= 5; i++) {
        await alice().queueText(gid, 'l$i', 'text $i');
      }
      await damage('l3');
      await alice().drain(gid);
      await alice().drain(gid);
      expect(server.sends, isEmpty);
      expect((await outbox()).held, isTrue);

      await world.reopenVault('a1');
      expect((await alice().drain(gid)).sent, 4);
      expect(await atBob(), ['text 1', 'text 2', 'text 4', 'text 5']);
      final left = (await outbox()).unreadable.single;
      expect(left.aside, isTrue);
      expect(await alice().deleteUnreadableQueued(gid, left.key), isTrue);
      expect((await outbox()).unreadable, isEmpty);
      expect(await alice().outboxGroups(), isEmpty);
    });

    test('a damaged row whose message arrived is not called unsent', () async {
      await alice().queueText(gid, 'l1', 'hello');
      server.loseAnswers = 3;
      await alice().drain(gid);
      await damage('l1');
      await alice().sync(gid);
      await alice().queueText(gid, 'l2', 'next');
      await alice().drain(gid);
      expect((await outbox()).unreadable, isEmpty);
      expect(await atBob(), ['hello', 'next']);
    });

    test(
      'the vault closes while the answer is on its way: sent once',
      () async {
        await alice().queueText(gid, 'l1', 'hello');
        server.onSent = () => world.closeVault('a1');
        await expectLater(alice().drain(gid), throwsStateError);
        await world.reopenVault('a1');
        expect((await outbox()).rows.single.encrypted, isTrue);
        await alice().drain(gid);
        expect((await outbox()).rows, isEmpty);
        expect(server.sends, hasLength(2));
        expect(server.groups[gid]!.messages, hasLength(1));
        expect(await atBob(), ['hello']);
        expect(await world.texts('a1', gid), ['hello']);
      },
    );

    test('with the vault closed nothing is written, and it says so', () async {
      await world.closeVault('a1');
      await expectLater(
        alice().queueText(gid, 'l1', 'hello'),
        throwsStateError,
      );
      await world.reopenVault('a1');
      expect((await outbox()).rows, isEmpty);
    });

    test('the one-to-one pipeline never sees a group row', () async {
      await alice().queueText(gid, 'l1', 'hello');
      final all = await world.session('a1').vault!.outbox();
      expect([...all.items, ...all.unreadable], isEmpty);
    });

    // An older app reads a stage that is not `plain` or `encrypted` as a row
    // that does not open: it skips it, keeps it and never sends it.
    test('group rows have stages of their own', () async {
      await alice().queueText(gid, 'l1', 'hello');
      final stages = await world.databases['a1']!
          .customSelect('SELECT stage FROM vault_outbox')
          .get();
      expect(stages.map((r) => r.read<String>('stage')), ['group-plain']);
    });
  });
}
