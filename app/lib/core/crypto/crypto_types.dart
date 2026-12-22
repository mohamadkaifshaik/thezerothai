import 'dart:typed_data';

/// Stable machine-readable failure codes shared with the Rust core
/// (`crypto/dzmls/src/error.rs`), carried across the binding as strings.
enum MlsErrorCode {
  /// An argument outside the documented limits or of the wrong shape.
  badInput('bad_input'),

  /// A state blob that cannot be decoded or is inconsistent, including a group
  /// state passed with the device state of another device.
  corruptState('corrupt_state'),

  /// A message that belongs to an epoch other than the group's current one.
  wrongEpoch('wrong_epoch'),

  /// This device is no longer a member of the group.
  evicted('evicted'),

  /// A commit of this device is already waiting for the server's decision.
  pendingCommit('pending_commit'),

  /// Confirm or discard was called with no commit waiting.
  noPendingCommit('no_pending_commit'),

  /// The message's generation was already consumed (a replay).
  duplicate('duplicate'),

  /// The wire message names this device's own leaf as its sender (its own
  /// application message or commit, echoed back). Returned only at the
  /// group's current epoch: an own commit processed after `confirmCommit` is
  /// [wrongEpoch]. **Not authenticated.**
  /// OpenMLS decides this from the sender data alone, before the content is
  /// decrypted or the signature checked, and every member holds the
  /// sender-data secret: any member can forge it and the server can replay
  /// this device's real ciphertext. Callers decide what to believe.
  ownLeaf('own_leaf'),

  /// An unexpected failure inside the engine.
  internal('internal'),

  /// Dart-only, never produced by the core: the call did not answer within the
  /// guarded engine's deadline. [parse] never returns it.
  deadline('deadline'),

  /// Dart-only, never produced by the core: the engine failed twice since the
  /// last app resume (or was closed). [parse] never returns it.
  unavailable('unavailable');

  const MlsErrorCode(this.wire);

  /// The string the Rust core uses for this code (the Dart-only codes
  /// [deadline] and [unavailable] have none the core would send).
  final String wire;

  /// The code for [wire]; an unknown string, or one of the Dart-only codes, is
  /// [internal].
  static MlsErrorCode parse(String wire) {
    for (final code in values) {
      if (code == deadline || code == unavailable) continue;
      if (code.wire == wire) return code;
    }
    return internal;
  }
}

/// The one message of an engine failure that carries no core code (a wasm
/// trap, a glue error, anything unexpected): its own text is never kept.
const String kUncodedEngineErrorText = 'the MLS worker failed';

/// A failed engine call. [message] carries codes and sizes only, never state,
/// keys, plaintext or wire bytes.
class MlsException implements Exception {
  const MlsException(this.code, this.message);

  /// A failure reply of the engine's worker. Only a core code other than
  /// `internal` keeps the reply's text (the core's fixed text with sizes);
  /// no code, an unknown code, a Dart-only code or `internal` becomes
  /// [MlsErrorCode.internal] with [kUncodedEngineErrorText], whatever text
  /// came with it (the worker's own guard is the first line; this is the
  /// second).
  factory MlsException.fromEngineReply(String? code, String? message) {
    final parsed = MlsErrorCode.parse(code ?? '');
    if (parsed == MlsErrorCode.internal || message == null) {
      return MlsException(
        message == null && parsed != MlsErrorCode.internal
            ? parsed
            : MlsErrorCode.internal,
        kUncodedEngineErrorText,
      );
    }
    return MlsException(parsed, message);
  }

  final MlsErrorCode code;
  final String message;

  @override
  String toString() => 'MlsException(${code.wire}): $message';
}

// The result and event types below carry state blobs, keys, plaintext and
// wire bytes. Never give them a generated toString, Equatable or freezed: those
// print every byte list into logs and test output. They keep Object.toString
// (pinned by test/core/crypto/crypto_types_test.dart).

/// A new device: its state blob and the public half of its signature key.
class DeviceCreated {
  const DeviceCreated({
    required this.deviceState,
    required this.signaturePublicKey,
  });

  final Uint8List deviceState;
  final Uint8List signaturePublicKey;
}

/// What a key package says about its device, after full validation.
class KeyPackageInfo {
  const KeyPackageInfo({
    required this.deviceId,
    required this.signaturePublicKey,
  });

  final Uint8List deviceId;
  final Uint8List signaturePublicKey;
}

/// Key packages to publish, and the device state after generating them.
class KeyPackagesResult {
  const KeyPackagesResult({
    required this.deviceState,
    required this.keyPackages,
  });

  final Uint8List deviceState;

  /// With a last-resort package, it is the last element.
  final List<Uint8List> keyPackages;
}

/// A key package whose private part the device state still holds.
class HeldKeyPackage {
  const HeldKeyPackage({required this.hash, required this.lastResort});

  /// SHA-256 (32 bytes) of the package as [KeyPackagesResult] returned it.
  final Uint8List hash;
  final bool lastResort;
}

/// The device state after a prune, and what it still holds, by hash.
class HeldKeyPackagesResult {
  const HeldKeyPackagesResult({
    required this.deviceState,
    required this.keyPackages,
  });

  final Uint8List deviceState;
  final List<HeldKeyPackage> keyPackages;
}

/// A staged commit. The group stays in its epoch until the commit is confirmed
/// or discarded.
class CommitResult {
  const CommitResult({
    required this.groupState,
    required this.commit,
    required this.welcome,
    required this.epoch,
  });

  /// The group state with the commit pending.
  final Uint8List groupState;

  /// The commit message to send to the server.
  final Uint8List commit;

  /// The Welcome for the added devices; null when the commit only removes.
  final Uint8List? welcome;

  /// The epoch the commit was made in (the group's epoch before the commit).
  final int epoch;
}

/// A joined group.
class JoinResult {
  const JoinResult({
    required this.deviceState,
    required this.groupState,
    required this.groupId,
    required this.epoch,
  });

  final Uint8List deviceState;
  final Uint8List groupState;
  final Uint8List groupId;
  final int epoch;
}

/// An encrypted message and the group state after sending.
class EncryptResult {
  const EncryptResult({
    required this.groupState,
    required this.ciphertext,
    required this.epoch,
  });

  final Uint8List groupState;
  final Uint8List ciphertext;
  final int epoch;
}

/// What processing one server message produced.
class ProcessResult {
  const ProcessResult({required this.groupState, required this.event});

  final Uint8List groupState;
  final MlsEvent event;
}

/// The outcome of processing a message.
sealed class MlsEvent {
  const MlsEvent();
}

/// An application message from another member.
class MlsMessageEvent extends MlsEvent {
  const MlsMessageEvent({
    required this.plaintext,
    required this.senderDeviceId,
  });

  final Uint8List plaintext;
  final Uint8List senderDeviceId;
}

/// Another member's commit, now merged.
class MlsCommitEvent extends MlsEvent {
  const MlsCommitEvent({
    required this.epoch,
    required this.committerDeviceId,
    required this.added,
    required this.addedSignatureKeys,
    required this.removed,
    required this.selfRemoved,
  });

  /// The epoch the group is in after the commit.
  final int epoch;

  /// The device id of the member that made the commit.
  final Uint8List committerDeviceId;

  /// Device ids added by the commit, in commit order.
  final List<Uint8List> added;

  /// Signature public keys of the added devices, parallel to [added].
  final List<Uint8List> addedSignatureKeys;

  /// Device ids removed by the commit, in commit order.
  final List<Uint8List> removed;

  /// This device was removed; every later call on the group fails with
  /// [MlsErrorCode.evicted] and the caller should delete the group state.
  final bool selfRemoved;
}

/// A group state blob, read.
class GroupDescription {
  const GroupDescription({
    required this.groupId,
    required this.epoch,
    required this.members,
    required this.hasPendingCommit,
  });

  final Uint8List groupId;
  final int epoch;

  /// Sorted by device id.
  final List<GroupMember> members;
  final bool hasPendingCommit;
}

/// One device in a group.
class GroupMember {
  const GroupMember({required this.deviceId, required this.signaturePublicKey});

  final Uint8List deviceId;
  final Uint8List signaturePublicKey;
}

/// One side of a security code comparison: a user and the signature public
/// keys of all their devices.
class SecurityParty {
  const SecurityParty({required this.userId, required this.deviceKeys});

  /// The user id bytes (UTF-8 of the uid).
  final Uint8List userId;
  final List<Uint8List> deviceKeys;
}

/// The native bridge cannot safely be initialized again in this process.
class NativeLoadFailure extends MlsException {
  const NativeLoadFailure({this.libraryUnavailable = false})
    : super(MlsErrorCode.unavailable, 'native encryption unavailable');

  final bool libraryUnavailable;
}
