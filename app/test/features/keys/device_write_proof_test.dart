import 'dart:convert';
import 'dart:typed_data';

import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/crypto/crypto_engine.dart';
import 'package:dzeroth/features/keys/domain/device_keys_service.dart';
import 'package:dzeroth/features/keys/domain/device_write_proof.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes/fake_crypto_engine.dart';
import '../../support/fakes/fake_key_server.dart';
import '../../support/rigs/device_keys_rig.dart';

const _uid = 'uid-alice';
const _device = 'device-alice-0000001';

/// 2026-11-18T12:00:00Z, the time the backend's vectors use.
const _t0 = 1795003200;

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

List<int> _ascii(String s) => utf8.encode(s);

/// Lets the unawaited retry started by the vault-ready hook finish.
Future<void> _settle() async {
  for (var i = 0; i < 50; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Keys audit K-2: the bytes a key write's proof signs, and where the app
/// signs one. The digests are pinned with the same values as
/// backend/internal/keys/write_proof_test.go (TestWriteDigest_MatchesTheApp):
/// a change on either side breaks both.
void main() {
  group('deviceWriteDigest', () {
    test('an upload matches the server', () {
      final d = deviceWriteDigest(
        op: DeviceWriteOp.upload,
        uid: _uid,
        deviceId: _device,
        signedAtSeconds: _t0,
        keyPackages: [_ascii('kp-1'), _ascii('kp-22')],
        lastResort: _ascii('lr'),
      );
      expect(
        _hex(d),
        '7afdf185f1e0d68fd79d98704f0f495b083e11bd85ff7ffc6b9a2f49010257b9',
      );
    });

    test('an empty upload matches the server', () {
      final d = deviceWriteDigest(
        op: DeviceWriteOp.upload,
        uid: _uid,
        deviceId: _device,
        signedAtSeconds: _t0,
      );
      expect(
        _hex(d),
        'b4250c4ec2b6bd1187bb0fc2052dc7b71e0420221ab96772ef5a5a6e308214fd',
      );
    });

    test('a sign-out matches the server', () {
      final d = deviceWriteDigest(
        op: DeviceWriteOp.signOut,
        uid: _uid,
        deviceId: _device,
        signedAtSeconds: _t0,
      );
      expect(
        _hex(d),
        'aaac6abf35923e61945beb4cf8608654ab4bce051a13696b1b2bc019f8808e16',
      );
    });

    test('each input changes the digest', () {
      Uint8List d({
        DeviceWriteOp op = DeviceWriteOp.upload,
        String uid = _uid,
        String device = _device,
        int at = _t0,
        List<List<int>> packages = const [],
        List<int>? lastResort,
      }) => deviceWriteDigest(
        op: op,
        uid: uid,
        deviceId: device,
        signedAtSeconds: at,
        keyPackages: packages,
        lastResort: lastResort,
      );
      final base = _hex(d());
      expect(_hex(d(op: DeviceWriteOp.signOut)), isNot(base));
      expect(_hex(d(uid: 'uid-bob')), isNot(base));
      expect(_hex(d(device: 'device-alice-0000002')), isNot(base));
      expect(_hex(d(at: _t0 + 1)), isNot(base));
      expect(
        _hex(
          d(
            packages: [
              [1],
            ],
          ),
        ),
        isNot(base),
      );
      expect(_hex(d(lastResort: [1])), isNot(base));
    });
  });

  test('the tag can never be a device id (16-64 of [A-Za-z0-9_-])', () {
    final idPattern = RegExp(r'^[A-Za-z0-9_-]{16,64}$');
    expect(idPattern.hasMatch(kDeviceWriteTag), isFalse);
    expect(utf8.encode(kDeviceWriteTag).length, inInclusiveRange(16, 64));
  });

  test('the header value is v1, the signer, the seconds and the unpadded '
      'base64url signature', () {
    final proof = DeviceWriteProof(
      signerDeviceId: _device,
      signedAtSeconds: _t0,
      signature: Uint8List.fromList(List.filled(64, 0xfb)),
    );
    final parts = proof.headerValue.split('.');
    expect(parts, hasLength(4));
    expect(parts.take(3), ['v1', _device, '$_t0']);
    expect(parts[3], isNot(contains('=')));
    expect(base64Url.decode('${parts[3]}=='), List.filled(64, 0xfb));
  });

  group('signDeviceWrite', () {
    late CryptoEngine engine;
    late Uint8List state;

    setUp(() async {
      engine = FakeCryptoEngine();
      state = (await engine.createDevice(
        Uint8List.fromList(utf8.encode(_device)),
      )).deviceState;
    });

    test('signs the digest with the device approval signer', () async {
      final now = DateTime.fromMillisecondsSinceEpoch(
        _t0 * 1000 + 999,
        isUtc: true,
      );
      final proof = await signDeviceWrite(
        engine: engine,
        deviceState: state,
        signerDeviceId: _device,
        op: DeviceWriteOp.signOut,
        uid: _uid,
        deviceId: _device,
        now: now,
      );
      expect(proof, isNotNull);
      expect(proof!.signerDeviceId, _device);
      expect(proof.signedAtSeconds, _t0);
      final expected = await engine.approveDevice(
        state,
        approvedDeviceId: Uint8List.fromList(utf8.encode(kDeviceWriteTag)),
        approvedSignatureKey: deviceWriteDigest(
          op: DeviceWriteOp.signOut,
          uid: _uid,
          deviceId: _device,
          signedAtSeconds: _t0,
        ),
      );
      expect(proof.signature, expected);
    });

    test('an engine failure is no proof, not an error', () async {
      final proof = await signDeviceWrite(
        engine: engine,
        deviceState: Uint8List.fromList([1, 2, 3]),
        signerDeviceId: _device,
        op: DeviceWriteOp.upload,
        uid: _uid,
        deviceId: _device,
        now: DateTime.now(),
      );
      expect(proof, isNull);
    });
  });

  group('DeviceKeysService', () {
    late DeviceKeysRig rig;

    setUp(() {
      rig = DeviceKeysRig();
      rig.pendingRemovals = rig.settingsRemovals();
      rig.launch();
    });

    String? proofOf(String call, [int index = 0]) => rig.server.proofHeaders
        .where((h) => h.call == call)
        .elementAt(index)
        .proof;

    test('every upload carries a proof signed by this device', () async {
      await rig.signIn('user-a');
      final id = rig.storedId()!;
      final uploads = rig.server.proofHeaders.where((h) => h.call == 'upload');
      expect(uploads, isNotEmpty);
      for (final u in uploads) {
        final parts = u.proof!.split('.');
        expect(parts.take(2), ['v1', id]);
      }
    });

    test('the proof is over exactly the packages sent', () async {
      await rig.signIn('user-a');
      final id = rig.storedId()!;
      final sent = rig.server.uploads.first;
      final parts = proofOf('upload')!.split('.');
      final at = int.parse(parts[2]);
      final digest = deviceWriteDigest(
        op: DeviceWriteOp.upload,
        uid: 'user-a',
        deviceId: id,
        signedAtSeconds: at,
        keyPackages: sent.keyPackages,
        lastResort: sent.hasLastResortKeyPackage()
            ? sent.lastResortKeyPackage
            : null,
      );
      final expected = await FakeCryptoEngine().approveDevice(
        rig.file()!.deviceState!,
        approvedDeviceId: Uint8List.fromList(utf8.encode(kDeviceWriteTag)),
        approvedSignatureKey: digest,
      );
      expect(base64Url.decode('${parts[3]}=='), expected);
    });

    test('the sign-out removal carries a proof signed by this '
        'device', () async {
      await rig.signIn('user-a');
      final id = rig.storedId()!;
      await rig.signOut();
      expect(rig.devices, isEmpty);
      final removal = proofOf('remove')!.split('.');
      expect(removal.take(2), ['v1', id]);
    });

    test('a retried sign-out removal is signed by the new device, and a '
        'refused proof keeps the record for the next sign-in', () async {
      await rig.signIn('user-a');
      final old = rig.storedId()!;
      rig.server.failNext['remove'] = [
        keyServerError(
          connect.Code.unavailable,
          common.ErrorReason.ERROR_REASON_UNSPECIFIED,
        ),
      ];
      await rig.signOut();
      expect(rig.devices.keys, contains(old));

      rig.launch();
      rig.server.failNext['remove'] = [
        keyServerError(
          connect.Code.invalidArgument,
          common.ErrorReason.ERROR_REASON_VALIDATION,
          metadata: {'field': kDeviceProofField},
        ),
      ];
      await rig.signIn('user-a');
      await _settle();
      final fresh = rig.storedId()!;
      final retried = rig.server.proofHeaders
          .where((h) => h.call == 'remove')
          .last
          .proof!
          .split('.');
      expect(retried.take(2), ['v1', fresh]);
      expect(rig.settings, hasLength(1), reason: 'kept for next time');
    });

    test('a refused upload proof is retried on the next run, not latched, '
        'and reported once', () async {
      rig.server.failNext['upload'] = [
        keyServerError(
          connect.Code.invalidArgument,
          common.ErrorReason.ERROR_REASON_VALIDATION,
          metadata: {'field': kDeviceProofField},
        ),
      ];
      await rig.signIn('user-a');
      expect(
        rig.service.status.value,
        const DeviceKeysStatus.failed(retryable: true),
      );
      expect(rig.reported.map((e) => e.toString()), [
        'DeviceKeysError(deviceProof)',
      ]);

      rig.advance(const Duration(hours: 1));
      await rig.service.onAppResumed();
      expect(rig.service.status.value, DeviceKeysStatus.ready);
      expect(rig.devices.values.single.pool, isNotEmpty);
      expect(rig.reported, hasLength(1));
    });
  });
}
