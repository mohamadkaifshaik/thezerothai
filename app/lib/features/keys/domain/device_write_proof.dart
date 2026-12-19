import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import '../../../core/crypto/crypto_engine.dart';

/// Device-signed key writes (Keys audit K-2): an `UploadKeyPackages` and a
/// `REMOVE_REASON_SIGN_OUT` removal carry a proof that one of the user's
/// devices holds its private key, so a stolen sign-in alone cannot fill a
/// device's pool, replace its last-resort package or delete it. The server
/// checks it only while `keys_signed_writes` is on for the user
/// (backend/internal/keys/write_proof.go); with it off a proof is ignored,
/// so sending one is always safe.
///
/// The proof is signed with the device's existing approval signer
/// ([CryptoEngine.approveDevice]): an "approval" of [kDeviceWriteTag] with
/// [deviceWriteDigest] where an approval has a device key. The tag holds
/// ':', which no device id may, so a proof can never pass as the approval of
/// a device.

/// The request header carrying the proof (keys.DeviceProofHeader).
const kDeviceProofHeader = 'x-dz-device-proof';

/// The request field a refused proof is reported on (VALIDATION, field
/// `device_proof`).
const kDeviceProofField = 'device_proof';

/// Stands where an approval names the approved device (keys.WriteProofTag).
const kDeviceWriteTag = 'dzeroth:keys-write:v1';

const _kWriteDigestLabel = 'dzeroth/keys-write/v1';

/// The write a proof is for (keys.WriteOp).
enum DeviceWriteOp {
  upload(1),
  signOut(2);

  const DeviceWriteOp(this.code);

  final int code;
}

/// The 32 bytes a proof signs: SHA-256 of the label, a zero byte, the op
/// byte, the uid (2-byte big-endian length first), the device id the write
/// is for (1-byte length first), the time in unix seconds (8 bytes
/// big-endian) and, for an upload only, the package count, each package as
/// sent and the last-resort package as sent (each with a 4-byte length
/// first; 0 when absent). Mirrors keys.WriteDigest; both pin the same
/// vector.
Uint8List deviceWriteDigest({
  required DeviceWriteOp op,
  required String uid,
  required String deviceId,
  required int signedAtSeconds,
  List<List<int>> keyPackages = const [],
  List<int>? lastResort,
}) {
  final out = BytesBuilder(copy: false);
  // Big-endian by arithmetic, not shifts or setUint64: the same bytes on the
  // web, where ints are doubles (the seconds stay far below 2^53).
  void bigEndian(int n, int width) {
    final bytes = List<int>.filled(width, 0);
    var v = n;
    for (var i = width - 1; i >= 0; i--) {
      bytes[i] = v % 256;
      v ~/= 256;
    }
    out.add(bytes);
  }

  final uidBytes = utf8.encode(uid);
  final idBytes = utf8.encode(deviceId);
  out.add(utf8.encode(_kWriteDigestLabel));
  out.add([0, op.code]);
  bigEndian(uidBytes.length, 2);
  out.add(uidBytes);
  bigEndian(idBytes.length, 1);
  out.add(idBytes);
  bigEndian(signedAtSeconds, 8);
  if (op == DeviceWriteOp.upload) {
    bigEndian(keyPackages.length, 4);
    for (final p in keyPackages) {
      bigEndian(p.length, 4);
      out.add(p);
    }
    final lr = lastResort ?? const <int>[];
    bigEndian(lr.length, 4);
    out.add(lr);
  }
  return Uint8List.fromList(crypto.sha256.convert(out.takeBytes()).bytes);
}

/// One signed proof, sent as [headerValue] in [kDeviceProofHeader].
class DeviceWriteProof {
  const DeviceWriteProof({
    required this.signerDeviceId,
    required this.signedAtSeconds,
    required this.signature,
  });

  final String signerDeviceId;
  final int signedAtSeconds;
  final Uint8List signature;

  /// `v1.<signer>.<unix seconds>.<signature in unpadded base64url>`.
  String get headerValue =>
      'v1.$signerDeviceId.$signedAtSeconds.'
      '${base64Url.encode(signature).replaceAll('=', '')}';
}

/// Signs one write with [deviceState]'s key ([signerDeviceId] is that
/// device's id). Best effort: any failure (a malformed state, an engine
/// error) is null, and the write is sent without a proof, which the server
/// accepts while `keys_signed_writes` is off for the user.
Future<DeviceWriteProof?> signDeviceWrite({
  required CryptoEngine engine,
  required Uint8List deviceState,
  required String signerDeviceId,
  required DeviceWriteOp op,
  required String uid,
  required String deviceId,
  required DateTime now,
  List<List<int>> keyPackages = const [],
  List<int>? lastResort,
}) async {
  try {
    final seconds = now.toUtc().millisecondsSinceEpoch ~/ 1000;
    final digest = deviceWriteDigest(
      op: op,
      uid: uid,
      deviceId: deviceId,
      signedAtSeconds: seconds,
      keyPackages: keyPackages,
      lastResort: lastResort,
    );
    final signature = await engine.approveDevice(
      deviceState,
      approvedDeviceId: Uint8List.fromList(utf8.encode(kDeviceWriteTag)),
      approvedSignatureKey: digest,
    );
    if (signature.length != 64) return null;
    return DeviceWriteProof(
      signerDeviceId: signerDeviceId,
      signedAtSeconds: seconds,
      signature: signature,
    );
  } catch (_) {
    return null;
  }
}
