import 'dart:async';

import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/group_starter/group_starter.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../support/rigs/e2ee_pipeline_rig.dart';

import 'group_starter_fixture.dart';

void main() => _Alerts().register();

class _Alerts extends GroupStarterFixture {
  void register() {
    group('the own-device alert', () {
      test('an own-side device never pinned before gets the own-device alert '
          'at init', () async {
        final sib = await sibling('sib');
        // 1. A brand-new vault: none.
        var r = await start();
        expect(r.result, StartResult.started);
        await done();
        expect((await groupOf())!.provisional, isFalse);
        expect(await rig.lines(c1), isEmpty);

        // 2. A request: nothing now (Task 9 writes it at acceptance).
        final carol = await RigPeer.create('carol');
        final sib2 = await sibling('sib2');
        person('ref-carol', c2, [carol], accepted: false);
        r = await start(localId: 'local-2', peer: 'ref-carol');
        expect(r.result, StartResult.started);
        await done(c2);
        expect((await groupOf(c2))!.provisional, isFalse);
        expect(
          (await rig.device.vault.conversation(c2))!.sync.requestAccepted,
          isFalse,
        );
        expect(await rig.lines(c2), isEmpty);

        // 3. Accepted: written with the success, never while provisional, and
        // only for the pair this vault never pinned mine before.
        final dave = await RigPeer.create('dave');
        person('ref-dave', c3, [dave]);
        gate = Completer<void>();
        r = await start(localId: 'local-3', peer: 'ref-dave');
        expect(r.result, StartResult.started);
        expect((await groupOf(c3))!.provisional, isTrue);
        expect(await rig.lines(c3), isEmpty);
        gate!.complete();
        await done(c3);
        final lines = await rig.lines(c3);
        expect(lines, hasLength(1));
        expect(lines.single.line, SystemLine.deviceAdded);
        expect(lines.single.side, MemberSide.mine);
        expect(rigEq(lines.single.deviceId!, sib2.id), isTrue);
        expect(rigEq(lines.single.deviceId!, sib.id), isFalse);
      });

      test('an ACCEPTED init does not count its own pins as seen', () async {
        // Another accepted conversation pins another own device.
        final old = await RigPeer.create('old');
        rig.keys.own.add(rigKeyDevice(old.idString, old.key));
        await joined(c2, bob, others: [await old.keyPackage()]);
        rig.keys.own.removeLast();
        final sib = await sibling('sib');

        expect((await start()).result, StartResult.started);
        await done();

        // sib is pinned mine in c1 itself: that never counts as seen.
        final pin = (await rig.device.vault.members(c1))
            .singleWhere((m) => rigEq(m.deviceId, sib.id));
        expect(pin.side, MemberSide.mine);
        final lines = await rig.lines(c1);
        expect(lines, hasLength(1));
        expect(rigEq(lines.single.deviceId!, sib.id), isTrue);

        // Settled once: a later resume writes nothing more.
        await starter.resumeProvisional();
        expect(await rig.lines(c1), hasLength(1));
      });

      test('a single-device account gets the own-device alert for the first '
          'own-side device met at init', () async {
        // The vault already stored a group of another accepted conversation,
        // with no other own device in it: it is not exempt.
        await joined(c2, bob);
        final sib = await sibling('sib');

        expect((await start()).result, StartResult.started);
        await done();

        final lines = await rig.lines(c1);
        expect(lines, hasLength(1));
        expect(lines.single.line, SystemLine.deviceAdded);
        expect(lines.single.side, MemberSide.mine);
        expect(rigEq(lines.single.deviceId!, sib.id), isTrue);
      });
    });
  }
}
