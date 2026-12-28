import 'dart:convert';
import 'dart:typed_data';

import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/features/keys/domain/device_keys_service.dart';
import 'package:dzeroth/features/keys/domain/key_prune_record.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pbenum.dart' as common;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes/fake_crypto_engine.dart';
import '../../support/fakes/fake_key_server.dart';
import '../../support/rigs/device_keys_rig.dart';

// Private key packages nobody can use any more (messages plan P1.0).

const _a = 'user-a';

void main() {
  group('planKeyPrune', () {
    const day = Duration(days: 1);
    const after = Duration(days: 45);
    int at(int days) => (day * days).inMicroseconds + 1;

    ({KeyPruneRecord record, Set<String> due}) plan(
      KeyPruneRecord before, {
      Set<String> held = const {'a', 'b'},
      Set<String> listed = const {'b'},
      required int server,
      int? device,
    }) => planKeyPrune(
      before,
      held: held,
      listed: listed,
      serverMicros: at(server),
      deviceMicros: at(device ?? server),
      after: after,
    );

    test('due 45 days after it was first missed, not before', () {
      final first = plan(const KeyPruneRecord(), server: 0);
      expect(first.due, isEmpty);
      expect(first.record.missing.keys, ['a']);
      final before = plan(first.record, server: 44);
      expect(before.due, isEmpty);
      expect(before.record.missing, first.record.missing);
      final then = plan(before.record, server: 45);
      expect(then.due, {'a'});
      expect(then.record.missing, isEmpty);
    });

    test('listed again: the wait starts anew', () {
      var r = plan(const KeyPruneRecord(), server: 0).record;
      r = plan(r, listed: {'a', 'b'}, server: 30).record;
      expect(r.missing, isEmpty);
      r = plan(r, server: 31).record;
      expect(plan(r, server: 60).due, isEmpty);
      expect(plan(r, server: 76).due, {'a'});
    });

    test('one clock alone deletes nothing', () {
      final r = plan(const KeyPruneRecord(), server: 0).record;
      expect(plan(r, server: 400, device: 1).due, isEmpty);
      expect(plan(r, server: 1, device: 400).due, isEmpty);
      expect(plan(r, server: 45, device: 45).due, {'a'});
    });

    test('a clock that was ahead and is set right starts the wait anew', () {
      final r = plan(const KeyPruneRecord(), server: 0, device: 400).record;
      final back = plan(r, server: 45, device: 45);
      expect(back.due, isEmpty);
      expect(back.record.missing['a']!.deviceMicros, at(45));
      expect(plan(back.record, server: 90, device: 90).due, {'a'});
    });

    test('what is no longer held is forgotten', () {
      final r = plan(const KeyPruneRecord(), server: 0).record;
      expect(plan(r, held: {'b'}, server: 1).record.missing, isEmpty);
    });

    test('the record is read back; one that can\'t be is empty', () {
      final r = plan(const KeyPruneRecord(), server: 3, device: 4).record;
      final again = KeyPruneRecord.decode(r.encode());
      expect(again.checkedMicros, r.checkedMicros);
      expect(again.missing, r.missing);
      for (final bad in [
        null,
        Uint8List(0),
        Uint8List.fromList('{"v":2}'.codeUnits),
        Uint8List.fromList('{"v":1,"checked":"x"}'.codeUnits),
      ]) {
        expect(KeyPruneRecord.decode(bad).missing, isEmpty);
        expect(KeyPruneRecord.decode(bad).checkedMicros, 0);
      }
    });
  });

  group('DeviceKeysService', () {
    late DeviceKeysRig rig;
    setUp(() {
      rig = DeviceKeysRig()
        ..pruneFlag = true
        ..pruneFrom = 1;
    });

    Future<void> run(Duration later) async {
      rig.advance(later);
      await rig.service.onAppResumed();
    }

    Future<Set<String>> held() async {
      final r = await FakeCryptoEngine().pruneKeyPackages(
        rig.file()!.deviceState!,
      );
      return {
        for (final p in r.keyPackages)
          [for (final b in p.hash.take(16)) b.toRadixString(16).padLeft(2, '0')]
              .join(),
      };
    }

    /// Hands out [n] packages, as a peer's claim does; their names.
    List<String> claim(int n) {
      final pool = rig.devices.values.single.pool;
      final ids = pool.take(n).map(FakeKeyServer.packageId).toList();
      pool.removeRange(0, n);
      return ids;
    }

    int deletes() => rig.engine.pruned.where((d) => d.isNotEmpty).length;

    test('claimed packages stay 45 days, then go; the others and the '
        'last-resort one stay', () async {
      rig.launch();
      await rig.signIn(_a);
      expect(await held(), hasLength(kKeyPackagePoolTarget + 1));
      final claimed = claim(5);
      await run(const Duration(days: 7));
      for (var week = 2; week <= 7; week++) {
        await run(const Duration(days: 7));
        expect(await held(), containsAll(claimed), reason: 'week $week');
      }
      final lastResorts = rig.engine.generated.where((g) => g.$2).length;
      expect(lastResorts, greaterThan(1), reason: 'replaced after 30 days');
      await run(const Duration(days: 7));
      final now = await held();
      expect(now.intersection(claimed.toSet()), isEmpty);
      final device = rig.devices.values.single;
      expect(now, containsAll(device.pool.map(FakeKeyServer.packageId)));
      expect(now, contains(FakeKeyServer.packageId(device.lastResort!)));
      expect(rig.service.status.value, DeviceKeysStatus.ready);
      expect(rig.reported, isEmpty);
    });

    test('only what is really missing is noted: not the pool, not the current '
        'last-resort package', () async {
      rig.launch();
      await rig.signIn(_a);
      final claimed = claim(5);
      await run(const Duration(hours: 2));
      final note = KeyPruneRecord.decode(
        Uint8List.fromList(utf8.encode(rig.setting(kVaultSettingKeyPrune))),
      );
      expect(note.missing.keys, unorderedEquals(claimed));
    });

    test('asked once a week, daily past the soft limit, never below the size '
        'or with the flag off', () async {
      int asked() => rig.server.calls.where((c) => c == 'packages').length;
      rig.launch();
      await rig.signIn(_a);
      await run(const Duration(hours: 2));
      expect(asked(), 1);
      await run(const Duration(days: 6));
      expect(asked(), 1);
      await run(const Duration(days: 1));
      expect(asked(), 2);

      rig.pruneFlag = false;
      await run(const Duration(days: 30));
      expect(asked(), 2);

      final full = DeviceKeysRig()
        ..pruneFlag = true
        ..pruneFrom = 1
        ..stateSoftLimit = 2
        ..launch();
      await full.signIn(_a);
      full.advance(const Duration(hours: 2));
      await full.service.onAppResumed();
      full.advance(const Duration(days: 1));
      await full.service.onAppResumed();
      expect(full.server.calls.where((c) => c == 'packages'), hasLength(2));

      final small = DeviceKeysRig()
        ..pruneFlag = true
        ..launch();
      await small.signIn(_a);
      small.advance(const Duration(days: 30));
      await small.service.onAppResumed();
      expect(small.server.calls, isNot(contains('packages')));
    });

    test(
      'a full device gets new packages again once old ones are gone',
      () async {
        rig.launch();
        await rig.signIn(_a);
        claim(kKeyPackagePoolTarget);
        // Full from here on: no new one-time packages. The fake engine keeps a
        // package in two or three bytes, so a full pool gone frees about 50.
        rig.stateSoftLimit = rig.file()!.deviceState!.length - 20;
        rig.launch();
        await rig.signIn(_a);
        final before = rig.engine.generated.length;
        await run(const Duration(hours: 2));
        expect(rig.devices.values.single.pool, isEmpty);
        expect(rig.engine.generated, hasLength(before));
        await run(const Duration(days: 46));
        expect(deletes(), 1);
        expect(
          rig.devices.values.single.pool,
          hasLength(kKeyPackagePoolTarget),
        );
      },
    );

    test('a batch the server may not have yet is not missing', () async {
      rig.launch();
      rig.server.failNext['upload'] = [
        for (var i = 0; i < 10; i++) keyServerUnavailable(),
      ];
      await rig.signIn(_a);
      await run(const Duration(hours: 2));
      expect(rig.server.calls, isNot(contains('packages')));
    });

    test('an answer that is refused, late or not usable deletes nothing and '
        'does not hold up the pool', () async {
      rig.launch();
      await rig.signIn(_a);
      claim(kKeyPackagePoolTarget - 5);
      await run(const Duration(hours: 2));
      expect(rig.devices.values.single.pool, hasLength(kKeyPackagePoolTarget));
      final before = await held();
      rig.server.failNext['packages'] = [
        keyServerUnavailable(),
        keyServerError(
          connect.Code.failedPrecondition,
          common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
          metadata: {'feature': 'key_prune'},
        ),
      ];
      for (var i = 0; i < 2; i++) {
        claim(kKeyPackagePoolTarget - 5);
        await run(const Duration(days: 50));
        expect(await held(), containsAll(before));
        expect(
          rig.devices.values.single.pool,
          hasLength(kKeyPackagePoolTarget),
        );
      }
      expect(rig.gate.enabled, isTrue, reason: 'e2ee_dm is not switched off');
      expect(rig.service.status.value, DeviceKeysStatus.ready);
      expect(rig.reported, isEmpty);
    });

    test('a server whose clock jumps ahead deletes nothing', () async {
      rig.launch();
      await rig.signIn(_a);
      final claimed = claim(5);
      await run(const Duration(hours: 2));
      rig.server.serverClockAhead = const Duration(days: 400);
      await run(const Duration(days: 8));
      expect(await held(), containsAll(claimed));
      expect(deletes(), 0);
    });

    test('killed before it is stored: both the state and the note are as they '
        'were, and the next run does it', () async {
      rig.launch();
      await rig.signIn(_a);
      final claimed = claim(5);
      await run(const Duration(hours: 2));
      final state = rig.file()!.deviceState!;
      final note = rig.setting(kVaultSettingKeyPrune);
      rig.engine.afterPrune = () => throw StateError('killed');
      await run(const Duration(days: 46));
      rig.engine.afterPrune = null;
      expect(rig.setting(kVaultSettingKeyPrune), note);
      expect(await held(), containsAll(claimed));
      expect(
        rig.file()!.deviceState!.length,
        greaterThanOrEqualTo(state.length),
      );
      expect('${rig.reported}', '[DeviceKeysError(keyPrune)]');
      await run(const Duration(hours: 2));
      expect((await held()).intersection(claimed.toSet()), isEmpty);
    });
  });
}
