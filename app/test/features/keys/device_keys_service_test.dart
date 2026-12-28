import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show AppLifecycleState;

import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/core/crypto/crypto_types.dart';
import 'package:dzeroth/core/session/session_end.dart';
import 'package:dzeroth/core/vault/vault_records.dart'
    show kVaultSettingRegisteredOnce;
import 'package:dzeroth/core/vault/vault_status.dart';
import 'package:dzeroth/features/keys/domain/device_keys_service.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/rigs/device_keys_rig.dart';
import '../../support/fakes/fake_key_server.dart';

const _a = 'user-a';
const _b = 'user-b';
const _hour = Duration(hours: 1);
const _day = Duration(days: 1);

/// The server's device-id rule (keys.proto).
final _serverIdPattern = RegExp(r'^[A-Za-z0-9_-]{16,64}$');

void main() {
  late DeviceKeysRig rig;

  setUp(() {
    rig = DeviceKeysRig()..launch();
  });

  group('first run', () {
    test('creates a random device, persists id, state and key in ONE '
        'transaction, THEN registers; generates a full pool + a last-resort one, '
        'persists the new state, THEN uploads them', () async {
      await rig.signIn(_a);

      expect(rig.service.status.value, DeviceKeysStatus.ready);
      expect(rig.rpcs(), ['register', 'upload']);
      expect(rig.engine.createdIds, hasLength(1));
      // The device row existed when RegisterKeyDevice reached the server.
      expect(rig.deviceAtRegister, [true]);
      // The engine was asked for a full pool of one-time packages and a last-resort one.
      expect(rig.engine.generated, [(kKeyPackagePoolTarget, true)]);
      final upload = rig.server.uploads.single;
      expect(upload.keyPackages, hasLength(kKeyPackagePoolTarget));
      expect(upload.lastResortKeyPackage, isNotEmpty);
      expect(
        upload.lastResortKeyPackage,
        rig.engine.lastGenerated!.keyPackages.last,
      );
      // The state that holds the private parts was in the vault BEFORE the
      // upload reached the server.
      expect(rig.stateAtUpload.single, rig.engine.lastGenerated!.deviceState);
      // Engine order: random id -> create -> (register) -> generate.
      expect(rig.log, [
        'engine.random:16',
        'engine.create',
        'rpc.register',
        'engine.generate:$kKeyPackagePoolTarget:true',
        'rpc.upload',
      ]);

      final id = rig.storedId()!;
      final dev = rig.devices[id]!;
      expect(dev.pool, hasLength(kKeyPackagePoolTarget));
      expect(dev.lastResort, isNotNull);
      expect(
        dev.signatureKey,
        rig.server.registrations.single.signaturePublicKey,
      );
      expect(rig.server.registrations.single.deviceId, id);
      expect(upload.deviceId, id);
      expect(rig.reported, isEmpty);
    });

    test('the device id is 32 lower-case hex of 16 random bytes, valid for '
        "the server's pattern, the same bytes the engine got (UTF-8), and not "
        'a function of the uid', () async {
      await rig.signIn(_a);
      final id = rig.storedId()!;
      expect(id, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(id, matches(_serverIdPattern));
      expect(utf8.decode(rig.engine.createdIds.single), id);
      expect(id, isNot(contains(_a)));

      // The same uid on another install gets another id.
      final other = DeviceKeysRig()..launch();
      await other.signIn(_a);
      expect(other.storedId(), isNot(id));
      expect(other.storedId(), matches(_serverIdPattern));
    });

    test('vault setting keys never contain the uid', () async {
      await rig.signIn(_a);
      for (final key in rig.file()!.rows.keys) {
        expect(key, isNot(contains(_a)));
      }
      expect(rig.file()!.rows.keys, isNotEmpty);
    });

    test('two concurrent ensureReady calls share one run: one device, one '
        'registration, one upload', () async {
      rig.uid = _a;
      await rig.session.start(restoredUid: null, restoreDefinitive: true);
      await rig.session.onSignedIn(_a, flag: E2eeFlag.on);
      await Future.wait([
        rig.service.ensureReady(),
        rig.service.ensureReady(),
        rig.service.ensureReady(),
      ]);
      expect(rig.engine.createdIds, hasLength(1));
      expect(rig.rpcs(), ['register', 'upload']);
      expect(rig.devices, hasLength(1));
    });
  });

  group('later runs', () {
    test('a second ensureReady within the hour is a no-op (no RPC); after '
        'the hour it lists and, with a full pool, does nothing else', () async {
      await rig.signIn(_a);
      final before = rig.server.calls.length;
      await rig.service.ensureReady();
      expect(rig.rpcs(before), isEmpty);

      rig.advance(_hour);
      await rig.service.ensureReady();
      expect(rig.rpcs(before), ['list']);
      expect(rig.engine.createdIds, hasLength(1));
      expect(rig.service.status.value, DeviceKeysStatus.ready);
    });

    test('top-up threshold: kKeyPackageTopUpBelow left -> nothing; one fewer '
        '-> generate and upload what a full pool misses', () async {
      await rig.signIn(_a);
      final dev = rig.devices[rig.storedId()]!;
      dev.pool.removeRange(0, kKeyPackagePoolTarget - kKeyPackageTopUpBelow);
      rig.advance(_hour);
      var before = rig.server.calls.length;
      await rig.service.ensureReady();
      expect(rig.rpcs(before), ['list']);

      dev.pool.removeAt(0); // one under the threshold
      rig.advance(_hour);
      before = rig.server.calls.length;
      await rig.service.ensureReady();
      expect(rig.rpcs(before), ['list', 'upload']);
      final upload = rig.server.uploads.last;
      const missing = kKeyPackagePoolTarget - kKeyPackageTopUpBelow + 1;
      expect(upload.keyPackages, hasLength(missing));
      expect(upload.lastResortKeyPackage, isEmpty);
      expect(rig.engine.generated.last, (missing, false));
      expect(rig.stateAtUpload.last, rig.engine.lastGenerated!.deviceState);
      expect(dev.pool, hasLength(kKeyPackagePoolTarget));
    });

    test('the last-resort package is replaced once it is 30 days old, not '
        'before', () async {
      await rig.signIn(_a);
      rig.advance(const Duration(days: 29));
      await rig.service.ensureReady();
      expect(
        rig.server.uploads.where((u) => u.lastResortKeyPackage.isNotEmpty),
        hasLength(1),
      );
      rig.advance(_day);
      await rig.service.ensureReady();
      final rotated = rig.server.uploads.last;
      expect(rotated.lastResortKeyPackage, isNotEmpty);
      expect(rotated.keyPackages, isEmpty);
      expect(rig.engine.generated.last, (0, true));
      expect(
        rig.devices[rig.storedId()]!.lastResort,
        rotated.lastResortKeyPackage,
      );
      expect(rig.stateAtUpload.last, rig.engine.lastGenerated!.deviceState);
    });

    test('a server without the last-resort package gets one again', () async {
      await rig.signIn(_a);
      rig.devices[rig.storedId()]!.lastResort = null;
      rig.advance(_hour);
      await rig.service.ensureReady();
      expect(rig.server.uploads.last.lastResortKeyPackage, isNotEmpty);
      expect(rig.server.uploads.last.keyPackages, isEmpty);
    });

    test(
      'stay active: the last register/upload over 7 days ago -> '
      'RegisterKeyDevice although the pool is full; within 7 days -> not',
      () async {
        await rig.signIn(_a);
        rig.advance(const Duration(days: 6, hours: 23));
        var before = rig.server.calls.length;
        await rig.service.ensureReady();
        expect(rig.rpcs(before), ['list']);

        rig.advance(const Duration(hours: 2)); // 7 days and 1 hour
        before = rig.server.calls.length;
        await rig.service.ensureReady();
        expect(rig.rpcs(before), ['list', 'register']);
        expect(rig.server.registrations.last.deviceId, rig.storedId());

        // Registered just now: the next week does not register again.
        rig.advance(const Duration(days: 6));
        before = rig.server.calls.length;
        await rig.service.ensureReady();
        expect(rig.rpcs(before), ['list']);
      },
    );
  });

  group('crash safety', () {
    test('killed after the state was persisted and before the upload: the '
        'next launch tops up correctly under the same id', () async {
      rig.server.hold['upload'] = Completer<void>(); // never answers
      rig.uid = _a;
      await rig.session.start(restoredUid: null, restoreDefinitive: true);
      await rig.session.onSignedIn(_a, flag: E2eeFlag.on);
      // Let the run reach the held upload.
      for (var i = 0; i < 20 && rig.server.uploads.isEmpty; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(rig.server.uploads, hasLength(1));
      final id = rig.storedId()!;
      expect(rig.devices[id]!.pool, isEmpty);

      // "Killed": a new launch over the same device and directory.
      rig.server.hold.remove('upload');
      rig.advance(const Duration(minutes: 5));
      rig.launch();
      await rig.signIn(_a);

      expect(rig.storedId(), id);
      expect(rig.engine.createdIds, hasLength(1));
      expect(rig.devices.keys, [id]);
      expect(rig.devices[id]!.pool, hasLength(kKeyPackagePoolTarget));
      expect(rig.devices[id]!.lastResort, isNotNull);
      expect(
        rig.server.uploads.last.keyPackages,
        hasLength(kKeyPackagePoolTarget),
      );
      expect(rig.stateAtUpload.last, rig.engine.lastGenerated!.deviceState);
      expect(rig.service.status.value, DeviceKeysStatus.ready);
    });

    test('killed after the device was persisted and before it registered: '
        'the next launch registers the SAME id', () async {
      rig.server.hold['register'] = Completer<void>(); // never answers
      rig.uid = _a;
      await rig.session.start(restoredUid: null, restoreDefinitive: true);
      await rig.session.onSignedIn(_a, flag: E2eeFlag.on);
      for (var i = 0; i < 20 && rig.server.registrations.isEmpty; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      final id = rig.storedId()!;
      expect(rig.devices, isEmpty);

      rig.server.hold.remove('register');
      rig.launch();
      await rig.signIn(_a);
      expect(rig.engine.createdIds, hasLength(1));
      expect(rig.rpcs(1), ['list', 'register', 'upload']);
      expect(rig.devices.keys, [id]);
      expect(rig.devices[id]!.pool, hasLength(kKeyPackagePoolTarget));
    });

    test(
      'offline at the first registration: failed(retryable); retried on '
      'a resume an hour later, under the same id (no second device)',
      () async {
        rig.server.failNext['register'] = [keyServerUnavailable()];
        await rig.signIn(_a);
        expect(
          rig.service.status.value,
          const DeviceKeysStatus.failed(retryable: true),
        );
        final id = rig.storedId()!;
        expect(rig.devices, isEmpty);

        // A resume within the hour sends nothing.
        rig.advance(const Duration(minutes: 30));
        var before = rig.server.calls.length;
        await rig.service.onAppResumed();
        expect(rig.rpcs(before), isEmpty);

        rig.advance(const Duration(minutes: 31));
        before = rig.server.calls.length;
        await rig.service.onAppResumed();
        expect(rig.rpcs(before), ['list', 'register', 'upload']);
        expect(rig.devices.keys, [id]);
        expect(rig.engine.createdIds, hasLength(1));
        expect(rig.service.status.value, DeviceKeysStatus.ready);
        expect(rig.reported, isEmpty);
      },
    );
  });

  group('new identity', () {
    test(
      'a confirmed key loss (fresh vault) creates a NEW device id',
      () async {
        await rig.signIn(_a);
        final old = rig.storedId()!;
        await rig.session.close();

        // The platform key is gone: the first launch only records it; a
        // different launch an hour later wipes and opens a fresh vault.
        rig.world.loseKey(_a);
        rig.launch();
        await rig.signIn(_a);
        expect(rig.session.status.value, VaultStatus.keyLost);
        await rig.session.close();
        rig.advance(_hour + const Duration(minutes: 1));
        rig.launch();
        await rig.signIn(_a);
        expect(rig.session.status.value, VaultStatus.ready);

        final fresh = rig.storedId()!;
        expect(fresh, isNot(old));
        expect(fresh, matches(_serverIdPattern));
        expect(rig.server.registrations.last.deviceId, fresh);
        expect(rig.devices[fresh]!.pool, hasLength(kKeyPackagePoolTarget));
      },
    );

    test('historyLostThisOpen (the vault emptied outside the app) -> a NEW '
        'device id', () async {
      await rig.signIn(_a);
      final old = rig.storedId()!;
      await rig.session.close();
      rig.world.files[_a]!
        ..clearRows()
        ..stamped = false;

      rig.launch();
      await rig.signIn(_a);
      expect(rig.session.historyLostThisOpen, isTrue);
      final fresh = rig.storedId()!;
      expect(fresh, isNot(old));
      expect(rig.server.registrations.last.deviceId, fresh);
    });
  });

  group('errors', () {
    test('LIMIT_REACHED key_devices -> deviceLimitReached; nothing is '
        'retried until a new vault opens', () async {
      for (var i = 0; i < 5; i++) {
        rig.devices['other-device-$i-000000'] = FakeKeyDevice(
          id: 'other-device-$i-000000',
          signatureKey: Uint8List(32),
          createdAt: rig.now,
        );
      }
      await rig.signIn(_a);
      expect(rig.service.status.value, DeviceKeysStatus.deviceLimitReached);
      expect(rig.rpcs(), ['register']);

      rig.advance(const Duration(hours: 3));
      await rig.service.onAppResumed();
      await rig.service.ensureReady();
      rig.tick?.call();
      await rig.service.ensureReady();
      expect(rig.rpcs(), ['register']);
      expect(rig.reported, isEmpty);
    });

    test('VALIDATION signature_public_key (same id, other key) -> failed, '
        'reported generically, the id is NOT rotated', () async {
      await rig.signIn(_a);
      final id = rig.storedId()!;
      final dev = rig.devices[id]!;
      rig.devices[id] = FakeKeyDevice(
        id: id,
        signatureKey: Uint8List.fromList(List.filled(32, 1)),
        createdAt: dev.createdAt,
      );
      rig.advance(const Duration(days: 8));
      await rig.service.ensureReady();
      expect(
        rig.service.status.value,
        const DeviceKeysStatus.failed(retryable: false),
      );
      expect(rig.storedId(), id);
      expect(rig.engine.createdIds, hasLength(1));
      expect(rig.reported, [isA<DeviceKeysError>()]);
      expect(rig.reported.single.toString(), isNot(contains(id)));

      // Latched: no further attempts in this vault.
      rig.advance(const Duration(hours: 2));
      final before = rig.server.calls.length;
      await rig.service.onAppResumed();
      expect(rig.rpcs(before), isEmpty);
    });

    test('FEATURE_DISABLED from the server -> idle; the gate remembers it '
        'and nothing is sent until the flag set changes', () async {
      rig.server.featureEnabled = false;
      await rig.signIn(_a);
      expect(rig.service.status.value, DeviceKeysStatus.idle);
      expect(rig.rpcs(), ['register']);
      rig.advance(const Duration(hours: 2));
      await rig.service.onAppResumed();
      expect(rig.rpcs(), ['register']);

      // A fresh GetMe resets the gate: the next attempt goes through.
      rig.server.featureEnabled = true;
      rig.gate.reset();
      await rig.service.onAppResumed();
      expect(rig.rpcs(), ['register', 'list', 'register', 'upload']);
      expect(rig.service.status.value, DeviceKeysStatus.ready);
    });

    test('RATE_LIMITED -> backs off for the retry hint; never loops', () async {
      rig.server.failNext['register'] = [
        keyServerError(
          connect.Code.resourceExhausted,
          common.ErrorReason.ERROR_REASON_RATE_LIMITED,
          retryAfter: const Duration(hours: 2),
        ),
      ];
      await rig.signIn(_a);
      expect(
        rig.service.status.value,
        const DeviceKeysStatus.failed(retryable: true),
      );
      expect(rig.rpcs(), ['register']);

      rig.advance(const Duration(minutes: 90));
      await rig.service.onAppResumed();
      await rig.service.ensureReady();
      expect(rig.rpcs(), ['register']);

      rig.advance(const Duration(minutes: 31));
      await rig.service.onAppResumed();
      expect(rig.rpcs(), ['register', 'list', 'register', 'upload']);
    });

    test(
      'an engine failure -> failed(retryable), reported by step only',
      () async {
        rig.engine.failCreate = const MlsException(
          MlsErrorCode.internal,
          'secret detail',
        );
        await rig.signIn(_a);
        expect(
          rig.service.status.value,
          const DeviceKeysStatus.failed(retryable: true),
        );
        expect(rig.rpcs(), isEmpty);
        expect(rig.storedId(), isNull);
        expect(rig.reported.single, isA<DeviceKeysError>());
        expect(rig.reported.single.toString(), isNot(contains('secret')));
      },
    );

    test('a device state the engine cannot read is latched as an unusable '
        'record, reported once, not retried hourly', () async {
      rig.engine.failGenerate = const MlsException(
        MlsErrorCode.corruptState,
        'detail',
      );
      await rig.signIn(_a);
      expect(
        rig.service.status.value,
        const DeviceKeysStatus.failed(
          retryable: false,
          localRecordUnusable: true,
        ),
      );
      expect(rig.reported.map((e) => e.toString()), [
        'DeviceKeysError(deviceStateCorrupt)',
      ]);
      final generated = rig.engine.generated.length;
      rig.advance(_hour);
      await rig.service.onAppResumed();
      expect(rig.engine.generated, hasLength(generated));
      expect(rig.reported, hasLength(1));
    });
  });

  group('uploads with an unknown outcome', () {
    // Keys audit (Phase E): the pool count decides whether the batch is sent
    // again, so a retry never publishes packages that landed and were
    // claimed meanwhile.
    test('a batch that did not land is sent again once, same key and '
        'bytes', () async {
      rig.server.failNext['upload'] = [keyServerUnavailable()];
      await rig.signIn(_a);
      final uploads = rig.server.uploads;
      expect(uploads, hasLength(2));
      expect(uploads[1].idempotencyKey, uploads[0].idempotencyKey);
      expect(uploads[1].keyPackages, uploads[0].keyPackages);
      expect(uploads[1].lastResortKeyPackage, uploads[0].lastResortKeyPackage);
      expect(rig.rpcs(), ['register', 'upload', 'list', 'upload']);
      expect(
        rig.devices[rig.storedId()!]!.pool,
        hasLength(kKeyPackagePoolTarget),
      );
      expect(rig.service.status.value, DeviceKeysStatus.ready);
    });

    test('a batch that landed is not sent again', () async {
      rig.server.failAfterApply['upload'] = [keyServerUnavailable()];
      await rig.signIn(_a);
      expect(rig.server.uploads, hasLength(1));
      expect(rig.rpcs(), ['register', 'upload', 'list']);
      expect(
        rig.devices[rig.storedId()!]!.pool,
        hasLength(kKeyPackagePoolTarget),
      );
      expect(rig.service.status.value, DeviceKeysStatus.ready);

      // Nothing is left to resend: the next run only lists.
      rig.advance(_hour);
      await rig.service.onAppResumed();
      expect(rig.server.uploads, hasLength(1));
    });

    test('a batch that landed and was claimed from meanwhile is not sent '
        'again; the next run sends only its last-resort package', () async {
      rig.server.failAfterApply['upload'] = [keyServerUnavailable()];
      rig.server.onCall['list'] = () async {
        rig.server.onCall.remove('list');
        rig.devices.values.single.pool.removeRange(0, 10);
      };
      await rig.signIn(_a);
      final first = rig.server.uploads.single;
      expect(
        rig.service.status.value,
        const DeviceKeysStatus.failed(retryable: true),
      );

      rig.advance(_hour);
      await rig.service.onAppResumed();
      expect(rig.server.uploads, hasLength(2));
      expect(rig.server.uploads.last.keyPackages, isEmpty);
      expect(
        rig.server.uploads.last.lastResortKeyPackage,
        first.lastResortKeyPackage,
      );
      for (final p in rig.devices.values.single.pool) {
        expect(
          first.keyPackages.sublist(0, 10),
          isNot(contains(p)),
          reason: 'a claimed package is never published again',
        );
      }
    });
  });

  group('sign-out and the session', () {
    test('explicit sign-out removes the device from the directory, then the '
        'vault is wiped; signing in again gives a NEW id', () async {
      await rig.signIn(_a);
      final id = rig.storedId()!;
      await rig.signOut();
      expect(rig.devices, isEmpty);
      expect(rig.server.removals.single.deviceId, id);
      expect(rig.world.files[_a]?.deviceId, isNull);

      await rig.signIn(_a);
      final fresh = rig.storedId()!;
      expect(fresh, isNot(id));
      expect(rig.devices.keys, [fresh]);
    });

    test('a removal is idempotent and needs an open vault: with none in this '
        'tab it sends nothing', () async {
      await rig.signIn(_a);
      await rig.service.removeThisDevice(_a);
      await rig.service.removeThisDevice(_a);
      expect(rig.server.removals, hasLength(2));
      expect(rig.devices, isEmpty);

      await rig.session.close();
      final before = rig.server.calls.length;
      await rig.service.removeThisDevice(_a);
      expect(rig.rpcs(before), isEmpty);
    });

    test('a removal that hangs is given up after the short timeout', () {
      fakeAsync((async) {
        // Built inside the fake zone, so every future of the rig runs here.
        rig = DeviceKeysRig()..launch();
        rig.signIn(_a);
        async.flushMicrotasks();
        expect(rig.session.status.value, VaultStatus.ready);
        expect(rig.service.status.value, DeviceKeysStatus.ready);
        rig.server.hold['remove'] = Completer<void>();
        var done = false;
        Object? error;
        rig.service
            .removeThisDevice(_a)
            .then<void>(
              (_) => done = true,
              onError: (Object e) {
                error = e;
              },
            );
        async.flushMicrotasks();
        expect(done, isFalse);
        async.elapse(kDeviceKeysRemoveTimeout);
        // Given up (the RPC may keep running), without throwing.
        expect(done, isTrue);
        expect(error, isNull);
      });
    });

    test('sign-out during an in-flight registration: the registered id is '
        'removed afterwards', () async {
      final hold = rig.server.hold['register'] = Completer<void>();
      rig.uid = _a;
      await rig.session.start(restoredUid: null, restoreDefinitive: true);
      await rig.session.onSignedIn(_a, flag: E2eeFlag.on);
      for (var i = 0; i < 20 && rig.server.registrations.isEmpty; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      final id = rig.storedId()!;

      // The hook runs while RegisterKeyDevice is in flight.
      rig.server.hold.remove('register');
      await rig.session.beforeExplicitSignOut(_a);
      expect(rig.server.removals.map((r) => r.deviceId), [id]);
      // The registration lands after the removal...
      hold.complete();
      await rig.service.ensureReady(); // joins the run in flight
      for (var i = 0; i < 20 && rig.server.removals.length < 2; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      // ...and is removed again; nothing is uploaded.
      expect(rig.devices, isEmpty);
      expect(rig.server.uploads, isEmpty);
      expect(rig.server.removals.map((r) => r.deviceId), [id, id]);
      rig.uid = null;
      await rig.session.onSessionEnded(_a, SessionEnd.userSignedOut);
      expect(rig.reported, isEmpty);
    });

    test('a failed sign-out: the device removed by the hook is registered '
        'again under the SAME id, with a fresh pool', () async {
      await rig.signIn(_a);
      final id = rig.storedId()!;
      await rig.session.beforeExplicitSignOut(_a);
      expect(rig.devices, isEmpty);

      // The sign-out failed: the user is still signed in, the vault ready.
      await rig.session.explicitSignOutFailed(_a);
      await rig.service.onSignOutFailed(_a);

      expect(rig.storedId(), id);
      expect(rig.devices.keys, [id]);
      expect(rig.devices[id]!.pool, hasLength(kKeyPackagePoolTarget));
      expect(rig.devices[id]!.lastResort, isNotNull);
      expect(rig.server.registrations.last.deviceId, id);
      expect(rig.engine.createdIds, hasLength(1));
      expect(rig.service.status.value, DeviceKeysStatus.ready);
    });

    test('the vault handed to the hook is closed mid-run: nothing is '
        'written, nothing is uploaded, no error surfaces', () async {
      final hold = rig.server.hold['register'] = Completer<void>();
      rig.uid = _a;
      await rig.session.start(restoredUid: null, restoreDefinitive: true);
      await rig.session.onSignedIn(_a, flag: E2eeFlag.on);
      for (var i = 0; i < 20 && rig.server.registrations.isEmpty; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      final commits = rig.file(_a)!.commits;
      // The session is lost (vault closed, kept).
      rig.uid = null;
      await rig.session.onSessionEnded(_a, SessionEnd.sessionLost);
      rig.server.hold.remove('register');
      hold.complete();
      await rig.service.ensureReady();
      for (var i = 0; i < 10; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(rig.file(_a)!.commits, commits);
      expect(rig.server.uploads, isEmpty);
      expect(rig.reported, isEmpty);
      expect(rig.service.status.value, DeviceKeysStatus.idle);
    });

    test(
      'the vault is REPLACED by another user mid-run: no write of the old '
      "run lands in the new vault; the new user gets its own device",
      () async {
        final hold = rig.server.hold['register'] = Completer<void>();
        rig.uid = _a;
        await rig.session.start(restoredUid: null, restoreDefinitive: true);
        await rig.session.onSignedIn(_a, flag: E2eeFlag.on);
        for (var i = 0; i < 20 && rig.server.registrations.isEmpty; i++) {
          await Future<void>.delayed(Duration.zero);
        }
        final idA = rig.storedId(_a)!;

        // A's session is lost; B signs in (a new vault, B's own file).
        rig.uid = null;
        await rig.session.onSessionEnded(_a, SessionEnd.sessionLost);
        rig.server.hold.remove('register');
        rig.uid = _b;
        await rig.session.onSignedIn(_b, flag: E2eeFlag.on);
        hold.complete();
        await rig.service.ensureReady();

        // A different user signing in wiped A's vault (global wipe rule).
        expect(rig.file(_a), isNull);
        final idB = rig.storedId(_b)!;
        // B's own run: create, last-seen (and the registered-once marker)
        // after register, state after generation, last-seen after upload. A
        // write of the old run would be a fifth.
        expect(rig.file(_b)!.commits, 4);
        expect(idB, isNot(idA));
        // B's file holds B's device only, with B's key.
        expect(rig.server.uploads.map((u) => u.deviceId), [
          idB,
        ], reason: 'the old run never uploads');
        expect(rig.reported, isEmpty);
        expect(rig.service.status.value, DeviceKeysStatus.ready);
      },
    );

    test(
      'the vault is replaced for the SAME user mid-run (flag off and on '
      'again): the old run stops after its RPC, the new vault starts over',
      () async {
        final hold = rig.server.hold['register'] = Completer<void>();
        rig.uid = _a;
        await rig.session.start(restoredUid: null, restoreDefinitive: true);
        await rig.session.onSignedIn(_a, flag: E2eeFlag.on);
        for (var i = 0; i < 20 && rig.server.registrations.isEmpty; i++) {
          await Future<void>.delayed(Duration.zero);
        }
        final id = rig.storedId()!;

        // The same user's vault is closed (a lost session) and opened again:
        // a new vault object over the same file.
        await rig.session.onSessionEnded(_a, SessionEnd.sessionLost);
        rig.server.hold.remove('register');
        await rig.session.onSignedIn(_a, flag: E2eeFlag.on);
        expect(rig.session.status.value, VaultStatus.ready);
        hold.complete();
        await rig.service.ensureReady();

        // Old run: its register only. New run: list, register (its vault has
        // no last-seen time, the old run never wrote one), upload.
        expect(rig.rpcs(), ['register', 'list', 'register', 'upload']);
        expect(rig.storedId(), id);
        expect(rig.engine.createdIds, hasLength(1));
        expect(rig.server.uploads.single.deviceId, id);
        expect(rig.reported, isEmpty);
        expect(rig.service.status.value, DeviceKeysStatus.ready);
      },
    );

    test('flag off: removeThisDevice still sends RemoveKeyDevice', () async {
      await rig.signIn(_a);
      expect(rig.devices, hasLength(1));
      final before = rig.server.calls.length;
      rig.flag = false;
      await rig.session.onFlagChanged(E2eeFlag.off, uid: _a);
      expect(rig.session.vaultKnown, isTrue);
      await rig.service.removeThisDevice(_a);
      expect(rig.rpcs(before), ['remove']);
      expect(rig.devices, isEmpty);
    });
  });

  group('fail closed', () {
    test('a device row without its public key is never replaced: nothing is '
        'written or sent, the id stays, reported by step', () async {
      await rig.signIn(_a);
      final id = rig.storedId()!;
      await rig.session.close();
      rig.file()!.rows.remove(kVaultSettingDeviceSignatureKey);
      final commits = rig.file()!.commits;
      final calls = rig.server.calls.length;

      rig.launch();
      await rig.signIn(_a);
      expect(rig.session.status.value, VaultStatus.ready);
      expect(
        rig.service.status.value,
        const DeviceKeysStatus.failed(
          retryable: false,
          localRecordUnusable: true,
        ),
      );
      expect(rig.storedId(), id);
      expect(rig.file()!.commits, commits);
      expect(rig.rpcs(calls), isEmpty);
      expect(rig.engine.createdIds, hasLength(1));
      expect(rig.reported, [isA<DeviceKeysError>()]);
      expect(rig.reported.single.toString(), 'DeviceKeysError(deviceUnusable)');

      // Latched for this vault.
      rig.advance(const Duration(hours: 2));
      await rig.service.onAppResumed();
      expect(rig.rpcs(calls), isEmpty);
    });
  });

  group('gates', () {
    test('no device in the vault, flag off or unknown: nothing is generated or '
        'sent', () async {
      for (final answer in [E2eeFlag.off, E2eeFlag.unknown]) {
        rig = DeviceKeysRig()..launch();
        rig.flag = false;
        rig.answer = answer;
        await rig.signIn(_a);
        await rig.service.ensureReady();
        await rig.service.onAppResumed();
        expect(rig.server.rpcCount, 0, reason: '$answer');
        expect(rig.engine.createdIds, isEmpty, reason: '$answer');
        expect(rig.log, isEmpty, reason: 'no engine call at all');
        expect(rig.service.status.value, DeviceKeysStatus.idle);
        expect(rig.world.calls, isEmpty, reason: 'no vault opened');
        expect(rig.world.files, isEmpty);
      }
    });

    test('flag off with a device in the vault: dormant, no register, no '
        'upload, no list', () async {
      await rig.signIn(_a);
      final id = rig.storedId()!;
      final calls = rig.server.calls.length;
      final commits = rig.file()!.commits;
      rig.flag = false;
      await rig.session.onFlagChanged(E2eeFlag.off, uid: _a);
      rig.advance(const Duration(days: 40));
      rig.log.clear();
      await rig.service.ensureReady();
      await rig.service.onAppResumed();
      expect(rig.service.status.value.phase, DeviceKeysPhase.dormant);
      expect(rig.rpcs(calls), isEmpty);
      expect(rig.log, isEmpty, reason: 'no key package generated');
      expect(rig.file()!.commits, commits);
      expect(rig.storedId(), id);
      expect(rig.reported, isEmpty);
    });

    test('a flag-off vault with no device row is idle, not dormant', () async {
      rig.flag = false;
      rig.answer = E2eeFlag.on; // the session opens (creates) the vault
      await rig.signIn(_a);
      expect(rig.service.status.value, DeviceKeysStatus.idle);
      expect(rig.storedId(), isNull);
      expect(rig.server.rpcCount, 0);
      expect(rig.engine.createdIds, isEmpty);
    });

    test('the registered-once marker is written after the first successful '
        'register and not rewritten', () async {
      await rig.signIn(_a);
      expect(rig.setting(kVaultSettingRegisteredOnce), '\u0001');
      expect(rig.file()!.settingWrites[kVaultSettingRegisteredOnce], 1);
      // A later register for the same id (a week on) leaves it alone.
      rig.advance(const Duration(days: 8));
      await rig.service.ensureReady();
      expect(rig.server.registrations.length, greaterThanOrEqualTo(2));
      expect(rig.file()!.settingWrites[kVaultSettingRegisteredOnce], 1);
    });

    test('the marker is not written when the register fails', () async {
      rig.server.failNext['register'] = [keyServerUnavailable()];
      await rig.signIn(_a);
      expect(rig.setting(kVaultSettingRegisteredOnce), '');
    });

    test('flag back on resumes upkeep under the same device id', () async {
      await rig.signIn(_a);
      final id = rig.storedId()!;
      // A new launch: the flag is not answered yet, the vault opens at
      // sign-in and the device is dormant.
      rig.launch();
      rig.flag = false;
      rig.answer = E2eeFlag.unknown;
      await rig.signIn(_a);
      expect(rig.service.status.value.phase, DeviceKeysPhase.dormant);
      final calls = rig.server.calls.length;
      // The flag answer arrives through the real listener: no tick, no
      // resume, no hand-made ensureReady.
      final answers = StreamController<OnboardingState>();
      final sub = wireE2eeFlag(
        states: answers.stream,
        uidOf: (_) => rig.uid,
        vaultSession: rig.session,
        onFlagOnWithOpenVault: () => unawaited(rig.service.ensureReady()),
      );
      addTearDown(() async {
        await sub.cancel();
        await answers.close();
      });
      rig.flag = true;
      answers.add(
        const OnboardingState(
          status: OnboardingStatus.ready,
          flagsPending: false,
          enabledFeatures: {kFeatureE2eeDm},
        ),
      );
      await pumpEventQueue(times: 200);
      expect(rig.service.status.value, DeviceKeysStatus.ready);
      expect(rig.rpcs(calls), contains('list'));
      expect(rig.storedId(), id);
      expect(rig.engine.createdIds, hasLength(1));
    });

    test(
      'the flag reads off for the gate while a vault is open: no RPC',
      () async {
        rig.uid = _a;
        await rig.session.start(restoredUid: null, restoreDefinitive: true);
        rig.flag = false; // the gate's view
        await rig.session.onSignedIn(_a, flag: E2eeFlag.on);
        await rig.service.ensureReady();
        expect(rig.server.rpcCount, 0);
        expect(rig.engine.createdIds, isEmpty);
      },
    );

    test('unsupported platform (iOS): no RPC', () async {
      rig = DeviceKeysRig()
        ..supported = false
        ..launch();
      await rig.signIn(_a);
      await rig.service.ensureReady();
      expect(rig.session.status.value, VaultStatus.unsupported);
      expect(rig.server.rpcCount, 0);
      expect(rig.engine.createdIds, isEmpty);
    });

    test('vault not ready (held by another tab): no RPC', () async {
      rig.world.heldElsewhere.add(_a);
      await rig.signIn(_a);
      await rig.service.ensureReady();
      await rig.service.onAppResumed();
      expect(rig.session.status.value, VaultStatus.heldElsewhere);
      expect(rig.server.rpcCount, 0);
    });
  });

  group('cadence', () {
    test(
      'a periodic tick runs at most once an hour; resume likewise',
      () async {
        await rig.signIn(_a);
        expect(rig.timers, 1);
        expect(rig.tickPeriod, lessThanOrEqualTo(_hour));
        var before = rig.server.calls.length;
        rig.advance(const Duration(minutes: 59));
        rig.tick!();
        await rig.service.onAppResumed();
        expect(rig.rpcs(before), isEmpty);

        rig.advance(const Duration(minutes: 2));
        rig.tick!();
        await rig.service.ensureReady(); // joins the tick's run
        expect(rig.rpcs(before), ['list']);

        before = rig.server.calls.length;
        await rig.service.onAppResumed();
        expect(rig.rpcs(before), isEmpty);
      },
    );

    test('a second sign-in does not start a second timer', () async {
      await rig.signIn(_a);
      await rig.signOut();
      await rig.signIn(_a);
      expect(rig.timers, 1);
    });

    test('B-M6(5): the periodic tick does nothing while the app is not in '
        'the foreground', () async {
      await rig.signIn(_a);
      rig.advance(const Duration(hours: 2));
      final before = rig.server.calls.length;
      rig.foreground = false;
      rig.tick!();
      await pumpEventQueue();
      expect(rig.rpcs(before), isEmpty);
      rig.foreground = true;
      rig.tick!();
      await rig.service.ensureReady(); // joins the tick's run
      expect(rig.rpcs(before), ['list']);
    });
  });

  group('final fix wave', () {
    test('B-M5: a RATE_LIMITED back-off of user A does not hold back user '
        "B's first run", () async {
      rig.server.failNext['register'] = [
        keyServerError(
          connect.Code.resourceExhausted,
          common.ErrorReason.ERROR_REASON_RATE_LIMITED,
          retryAfter: const Duration(hours: 2),
        ),
      ];
      await rig.signIn(_a);
      expect(
        rig.service.status.value,
        const DeviceKeysStatus.failed(retryable: true),
      );
      rig.uid = null;
      await rig.session.onSessionEnded(_a, SessionEnd.sessionLost);
      final before = rig.server.calls.length;
      rig.uid = _b;
      await rig.session.onSignedIn(_b, flag: E2eeFlag.on);
      await rig.service.ensureReady();
      expect(rig.rpcs(before), ['register', 'upload']);
      expect(rig.service.status.value, DeviceKeysStatus.ready);
    });

    test('B-M6(3): a hung ListMyKeyDevices is given up at the client '
        "deadline, so the next user's run is not blocked", () async {
      // Real time: long enough for the calls that DO answer under load.
      rig.rpcTimeout = const Duration(seconds: 1);
      rig.launch();
      await rig.signIn(_a);
      rig.advance(_hour);
      rig.server.hold['list'] = Completer<void>(); // never answers
      unawaited(rig.service.ensureReady());
      for (var i = 0; i < 20 && !rig.server.calls.contains('list'); i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(rig.server.calls.last, 'list');
      rig.uid = null;
      await rig.session.onSessionEnded(_a, SessionEnd.sessionLost);
      rig.server.hold.remove('list');
      final before = rig.server.calls.length;
      rig.uid = _b;
      await rig.session.onSignedIn(_b, flag: E2eeFlag.on);
      await rig.service.ensureReady().timeout(const Duration(seconds: 5));
      expect(rig.rpcs(before), ['register', 'upload']);
      expect(rig.service.status.value, DeviceKeysStatus.ready);
    });

    test('B-M6(3): a register past the deadline is an unknown outcome: '
        'failed(retryable); a removal that started meanwhile removes the '
        'device again once the call lands', () async {
      // Real time: long enough for the calls that DO answer under load.
      rig.rpcTimeout = const Duration(seconds: 1);
      rig.launch();
      final hold = rig.server.hold['register'] = Completer<void>();
      rig.uid = _a;
      await rig.session.start(restoredUid: null, restoreDefinitive: true);
      await rig.session.onSignedIn(_a, flag: E2eeFlag.on);
      await rig.service.ensureReady().timeout(const Duration(seconds: 5));
      expect(
        rig.service.status.value,
        const DeviceKeysStatus.failed(retryable: true),
      );
      final id = rig.storedId()!;
      expect(rig.devices, isEmpty);
      // The sign-out hook runs after the deadline, then the call lands.
      await rig.service.removeThisDevice(_a);
      rig.server.hold.remove('register');
      hold.complete();
      for (var i = 0; i < 50 && rig.server.removals.length < 2; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(rig.devices, isEmpty);
      expect(rig.server.removals.map((r) => r.deviceId), [id, id]);
    });

    test('B-M6(3): an upload past the deadline is retried ONCE with the same '
        'idempotency key', () async {
      // Real time: long enough for the calls that DO answer under load.
      rig.rpcTimeout = const Duration(seconds: 1);
      rig.launch();
      final hold = rig.server.hold['upload'] = Completer<void>();
      rig.uid = _a;
      await rig.session.start(restoredUid: null, restoreDefinitive: true);
      await rig.session.onSignedIn(_a, flag: E2eeFlag.on);
      await rig.service.ensureReady().timeout(const Duration(seconds: 5));
      expect(rig.server.uploads, hasLength(2));
      expect(
        rig.server.uploads.first.idempotencyKey,
        rig.server.uploads.last.idempotencyKey,
      );
      expect(
        rig.service.status.value,
        const DeviceKeysStatus.failed(retryable: true),
      );
      rig.server.hold.remove('upload');
      hold.complete();
    });

    test("B-M6(4): a removal hook for another user than the open vault's "
        'sets no latch: that user keeps running', () async {
      await rig.signIn(_a);
      rig.advance(_hour);
      await rig.service.removeThisDevice(_b);
      expect(rig.server.removals, isEmpty);
      final before = rig.server.calls.length;
      await rig.service.ensureReady();
      expect(rig.rpcs(before), ['list']);
      expect(rig.service.status.value, DeviceKeysStatus.ready);
    });

    for (final liveAtFailure in [false, true]) {
      test('B-M6(7): a session-changed UNAUTHENTICATED while the run is '
          '${liveAtFailure ? 'still live -> failed' : 'no longer live -> '
                    'idle'}', () async {
        await rig.signIn(_a);
        rig.advance(_hour);
        rig.server.failNext['list'] = [
          connect.ConnectException(connect.Code.unauthenticated, 'changed'),
        ];
        rig.server.onCall['list'] = () async {
          if (!liveAtFailure) rig.uid = null;
        };
        await rig.service.ensureReady();
        expect(
          rig.service.status.value,
          liveAtFailure
              ? const DeviceKeysStatus.failed(retryable: true)
              : DeviceKeysStatus.idle,
        );
        expect(rig.reported, isEmpty);
      });
    }

    test('B-M6(8): the removal hook ran, the app was killed before the '
        'session ended, the same user is restored: the device registers '
        'again under the SAME id', () async {
      await rig.signIn(_a);
      final id = rig.storedId()!;
      await rig.session.beforeExplicitSignOut(_a);
      expect(rig.devices, isEmpty);

      // Killed: new session and service objects over the same stores.
      rig.launch();
      rig.uid = _a;
      await rig.session.start(restoredUid: _a, restoreDefinitive: true);
      await rig.session.onSignedIn(_a, flag: E2eeFlag.on);
      await rig.service.ensureReady();

      expect(rig.session.status.value, VaultStatus.ready);
      expect(rig.storedId(), id);
      expect(rig.devices.keys, [id]);
      expect(rig.devices[id]!.pool, hasLength(kKeyPackagePoolTarget));
      expect(rig.engine.createdIds, hasLength(1));
      expect(rig.service.status.value, DeviceKeysStatus.ready);
    });
  });

  testWidgets('B-M6(5): the default foreground check reads the binding\'s '
      'lifecycle state', (tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(deviceKeysForegroundFromBinding(), isTrue);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(deviceKeysForegroundFromBinding(), isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(deviceKeysForegroundFromBinding(), isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    expect(deviceKeysForegroundFromBinding(), isTrue);
  });
}
