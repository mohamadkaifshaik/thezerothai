import 'dart:typed_data';

import 'package:connectrpc/connect.dart' as connect;

import '../../../core/feature_flags/service_feature_gate.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/keys/v1/keys.pb.dart' as pb;
import '../domain/device_write_proof.dart';

/// The only caller of `KeyService`, the end-to-end encryption key directory
/// (proto/dzeroth/keys/v1/keys.proto).
///
/// - **Flag.** `registerDevice`, `uploadKeyPackages` and `claim` go through
///   the `e2ee_dm` [ServiceFeatureGate]: with the flag off nothing is sent
///   and [FeatureDisabledException] is thrown; a server FEATURE_DISABLED is
///   remembered until the next `GetMe`. `listMine`, `removeDevice` and
///   `getDevices` are also sent with the flag off when this device holds a
///   vault (the server answers them unless messaging keys are globally off);
///   with neither, nothing is sent and the same exception is thrown. A server
///   FEATURE_DISABLED on those three is rethrown, not recorded in the gate.
/// - **Errors** are typed by the shared mapper: [ValidationException] with
///   its `field` (`signature_public_key`: a known id with another key),
///   [LimitReachedException] with `quota` = `key_devices` (a sixth device),
///   [RateLimitedException] with its retry hint, [NotFoundException] (an
///   upload for an unregistered device), [NetworkException] (offline,
///   UNAVAILABLE, timeouts).
/// - **Idempotency.** Every mutation takes the caller's `idempotencyKey`; a
///   retry of the same logical request passes the same key. Nothing is
///   retried here.
/// - Key bytes and device ids are never logged.
class KeysRepository {
  KeysRepository({
    required ApiClient apiClient,
    required ServiceFeatureGate gate,
    required bool Function() deviceFacts,
  }) : _apiClient = apiClient,
       _gate = gate,
       _deviceFacts = deviceFacts;

  final ApiClient _apiClient;
  final ServiceFeatureGate _gate;

  /// True when this device holds an encryption vault (so it may still list,
  /// remove and look up devices with the flag off).
  final bool Function() _deviceFacts;

  /// Whether `e2ee_dm` is on for the caller (and the server has not said
  /// otherwise since the last `GetMe`): may START. Not what ListMine,
  /// RemoveDevice and GetDevices need.
  bool get enabled => _gate.enabled;

  /// Runs [call] for the three RPCs the server answers with the flag off as
  /// long as it is not globally off: sent when the flag is on or this device
  /// holds a vault. Otherwise nothing is sent. A server FEATURE_DISABLED is
  /// rethrown and NOT recorded in the gate (it means globally off here, and
  /// must not switch off the flag-gated calls). An unexpected
  /// [UnknownApiException] still reaches the gate's `onUnexpectedError`.
  Future<T> _open<T>(Future<T> Function() call) async {
    if (!(_gate.enabled || _deviceFacts())) {
      throw const FeatureDisabledException('This feature is not available.');
    }
    return await _gate.runUnrecorded(call);
  }

  /// Publishes this device (idempotent for the same id and key).
  Future<pb.RegisterKeyDeviceResponse> registerDevice({
    required String deviceId,
    required List<int> signaturePublicKey,
    required String idempotencyKey,
  }) => _gate.run(
    () => _apiClient.keys.registerKeyDevice(
      pb.RegisterKeyDeviceRequest(
        idempotencyKey: idempotencyKey,
        deviceId: deviceId,
        signaturePublicKey: signaturePublicKey,
      ),
    ),
  );

  /// The caller's devices (at most 5, oldest first, inactive included).
  Future<pb.ListMyKeyDevicesResponse> listMine() => _open(
    () => _apiClient.keys.listMyKeyDevices(pb.ListMyKeyDevicesRequest()),
  );

  /// The names of the key packages stored for [deviceId], this device, with the
  /// server's time. Needs `key_prune` on for the caller: a server
  /// FEATURE_DISABLED is rethrown and not recorded, as for [listMine].
  Future<pb.ListMyKeyPackagesResponse> listMyKeyPackages(String deviceId) =>
      _open(
        () => _apiClient.keys.listMyKeyPackages(
          pb.ListMyKeyPackagesRequest(deviceId: deviceId),
        ),
      );

  /// Removes one of the caller's devices with its pool (a missing device is
  /// success).
  ///
  /// [reason] is required (removal design section 4, security audit L3):
  /// `REMOVE_REASON_SIGN_OUT` for this device's own sign-out (no removed
  /// mark, so a failed sign-out may register the same id again);
  /// `REMOVE_REASON_REMOTE` for another device of the user (the server keeps
  /// a removed mark, answers DEVICE_REMOVED to that id's Register and Upload,
  /// and needs a recent sign-in: REAUTH_REQUIRED unless the id is already
  /// marked). Never `REMOVE_REASON_UNSPECIFIED` (the server reads it as
  /// SIGN_OUT): an [ArgumentError] before any call (fix wave 8, SA L4);
  /// `test/guards/remove_reason_guard_test.dart` scans for it.
  ///
  /// [proof] (Keys audit K-2) is sent in [kDeviceProofHeader] when given: a
  /// sign-out signed by this device. The server needs it only while
  /// `keys_signed_writes` is on for the user.
  Future<pb.RemoveKeyDeviceResponse> removeDevice({
    required String deviceId,
    required String idempotencyKey,
    required pb.RemoveReason reason,
    DeviceWriteProof? proof,
  }) {
    if (reason == pb.RemoveReason.REMOVE_REASON_UNSPECIFIED) {
      throw ArgumentError.value(reason, 'reason', 'A removal names its reason');
    }
    return _open(
      () => _apiClient.keys.removeKeyDevice(
        pb.RemoveKeyDeviceRequest(
          idempotencyKey: idempotencyKey,
          deviceId: deviceId,
          reason: reason,
        ),
        headers: _proofHeaders(proof),
      ),
    );
  }

  static connect.Headers? _proofHeaders(DeviceWriteProof? proof) =>
      proof == null
      ? null
      : (connect.Headers()..[kDeviceProofHeader] = proof.headerValue);

  /// Adds [keyPackages] (0-100) to the device's pool and, when given,
  /// replaces its last-resort package. The private parts of every package
  /// must already be persisted (the caller's rule).
  /// ApproveKeyDevice (the new-device hold, audit P1-14): [approverDeviceId]
  /// (this device) releases the held [deviceId] with [signature], its
  /// engine's `approveDevice` over that device's directory key. Needs
  /// `device_hold` on for the caller (FEATURE_DISABLED otherwise).
  Future<pb.ApproveKeyDeviceResponse> approveDevice({
    required String deviceId,
    required String approverDeviceId,
    required List<int> signature,
    required String idempotencyKey,
  }) => _open(
    () => _apiClient.keys.approveKeyDevice(
      pb.ApproveKeyDeviceRequest(
        idempotencyKey: idempotencyKey,
        deviceId: deviceId,
        approverDeviceId: approverDeviceId,
        signature: signature,
      ),
    ),
  );

  /// UploadKeyPackages: [proof] (Keys audit K-2) is this device's signature
  /// over exactly these packages, sent in [kDeviceProofHeader] when given;
  /// the server needs it only while `keys_signed_writes` is on for the user.
  Future<pb.UploadKeyPackagesResponse> uploadKeyPackages({
    required String deviceId,
    required List<Uint8List> keyPackages,
    Uint8List? lastResortKeyPackage,
    required String idempotencyKey,
    DeviceWriteProof? proof,
  }) => _gate.run(
    () => _apiClient.keys.uploadKeyPackages(
      pb.UploadKeyPackagesRequest(
        idempotencyKey: idempotencyKey,
        deviceId: deviceId,
        keyPackages: keyPackages,
        lastResortKeyPackage: lastResortKeyPackage,
      ),
      headers: _proofHeaders(proof),
    ),
  );

  /// Active devices of 1-10 users (later plans; unused in this one).
  Future<pb.GetKeyDevicesResponse> getDevices(List<String> userIds) => _open(
    () => _apiClient.keys.getKeyDevices(
      pb.GetKeyDevicesRequest(userIds: userIds),
    ),
  );

  /// [getDevices] scoped to the encrypted group [groupId]: every other user
  /// in [userIds] must be a member of it with the caller, and the messaging
  /// permission is not asked (a separate method so the one-to-one path never
  /// sends a group id). Used to check the key packages a group claims.
  Future<pb.GetKeyDevicesResponse> getDevicesForGroup(
    List<String> userIds, {
    required String groupId,
  }) => _open(
    () => _apiClient.keys.getKeyDevices(
      pb.GetKeyDevicesRequest(userIds: userIds, groupId: groupId),
    ),
  );

  /// Claims one key package per active device of [userId]. A lost answer is
  /// asked for once more under the same key: the server then answers with the
  /// packages this call already took, so none is used up twice.
  Future<pb.ClaimKeyPackagesResponse> claim({
    required String userId,
    String excludeDeviceId = '',
    required String idempotencyKey,
  }) => _claim(
    pb.ClaimKeyPackagesRequest(
      idempotencyKey: idempotencyKey,
      userId: userId,
      excludeDeviceId: excludeDeviceId,
    ),
  );

  /// [claim] scoped to the encrypted group [groupId]: the server lets a
  /// co-member claim without the one-to-one rules (a separate method so the
  /// one-to-one path never sends a group id).
  Future<pb.ClaimKeyPackagesResponse> claimForGroup({
    required String userId,
    String excludeDeviceId = '',
    required String idempotencyKey,
    required String groupId,
  }) => _claim(
    pb.ClaimKeyPackagesRequest(
      idempotencyKey: idempotencyKey,
      userId: userId,
      excludeDeviceId: excludeDeviceId,
      groupId: groupId,
    ),
  );

  Future<pb.ClaimKeyPackagesResponse> _claim(
    pb.ClaimKeyPackagesRequest request,
  ) async {
    Future<pb.ClaimKeyPackagesResponse> send() =>
        _gate.run(() => _apiClient.keys.claimKeyPackages(request));
    try {
      return await send();
    } on NetworkException {
      return send();
    }
  }
}
