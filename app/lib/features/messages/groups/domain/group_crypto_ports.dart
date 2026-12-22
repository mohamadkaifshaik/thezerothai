import 'dart:typed_data';

import '../../../../gen/dzeroth/keys/v1/keys.pb.dart' as kpb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;

// The seams of [GroupCrypto]: the group RPCs, the key-package claims and the
// device-local storage. Production adapters: `GroupsRepository`,
// `KeysGroupClaims` and `VaultGroupStateStore`; tests use in-memory ones.

/// The group RPCs [GroupCrypto] makes. Errors are `AppException`s
/// (`StaleEpochException` for a commit or send on an old epoch).
abstract interface class GroupApi {
  Future<pb.Group> createGroup(pb.CreateGroupRequest request);
  Future<pb.Group> getGroup(String groupId);
  Future<pb.Group> addMembers(pb.AddGroupMembersRequest request);
  Future<pb.Group> removeMember(pb.RemoveGroupMemberRequest request);
  Future<pb.GroupMessage> send(pb.SendGroupMessageRequest request);
  Future<pb.ListGroupMessagesResponse> listMessages(
    pb.ListGroupMessagesRequest request,
  );
  Future<pb.CommitGroupResponse> commit(pb.CommitGroupRequest request);
  Future<pb.ListGroupCommitsResponse> listCommits(
    pb.ListGroupCommitsRequest request,
  );
  Future<pb.ListGroupWelcomesResponse> listWelcomes(String deviceId);
  Future<void> ackWelcomes(pb.AckGroupWelcomesRequest request);

  /// Asks the members to add one of the caller's devices again (it lost its
  /// state for the group).
  Future<pb.Group> rejoin(pb.RejoinGroupRequest request);
}

/// Key-package claims and the directory they are checked against ([groupId]
/// set: co-members' devices in that group).
abstract interface class GroupKeyClaims {
  Future<kpb.ClaimKeyPackagesResponse> claim({
    required String userId,
    String excludeDeviceId = '',
    required String idempotencyKey,
    String groupId = '',
  });

  /// `GetKeyDevices` for 1-10 users (the caller's own id allowed), answered
  /// in the order asked. With [groupId], every other user must be a member of
  /// that encrypted group with the caller.
  Future<kpb.GetKeyDevicesResponse> devices({
    required List<String> userIds,
    String groupId = '',
  });
}

/// This device's MLS identity.
class GroupDevice {
  const GroupDevice({required this.id, required this.state});

  /// The device id bytes (UTF-8 of the id the server knows).
  final Uint8List id;
  final Uint8List state;
}

/// A commit this device sent and has not seen applied: [state] is the group
/// state with the commit pending, [commit] the exact bytes sent.
class GroupPendingCommit {
  const GroupPendingCommit({required this.builtOn, required this.commit});

  final int builtOn;
  final Uint8List commit;
}

/// The local MLS state of one encrypted group.
class GroupLocal {
  const GroupLocal({
    required this.groupId,
    required this.epoch,
    required this.state,
    required this.afterEpoch,
    this.sinceToken = '',
    this.pending,
  });

  final String groupId;

  /// The epoch [state] is in (a pending commit does not move it).
  final int epoch;
  final Uint8List state;

  /// The epoch the last applied commit was built on (`ListGroupCommits`
  /// after-pair, exclusive).
  final int afterEpoch;

  /// The `ListGroupMessages` since token of the last complete pass.
  final String sinceToken;
  final GroupPendingCommit? pending;

  GroupLocal copyWith({
    int? epoch,
    Uint8List? state,
    int? afterEpoch,
    String? sinceToken,
    GroupPendingCommit? pending,
    bool clearPending = false,
  }) => GroupLocal(
    groupId: groupId,
    epoch: epoch ?? this.epoch,
    state: state ?? this.state,
    afterEpoch: afterEpoch ?? this.afterEpoch,
    sinceToken: sinceToken ?? this.sinceToken,
    pending: clearPending ? null : (pending ?? this.pending),
  );

  @override
  String toString() => 'GroupLocal($groupId, epoch $epoch)';
}

/// One decrypted (or undecryptable) group message kept on this device.
class GroupStoredMessage {
  const GroupStoredMessage({
    required this.groupId,
    required this.messageId,
    required this.createdAtMicros,
    required this.mine,
    required this.epoch,
    this.content,
    this.state = GroupMessageLocalState.visible,
    this.check = 'ok',
    this.senderDeviceId,
    this.editedAtMicros,
    this.originalContent,
    this.isReaction = false,
    this.isTimer = false,
    this.expiresAtMicros,
    this.expired = false,
  });

  final String groupId;
  final String messageId;
  final int createdAtMicros;
  final bool mine;
  final int epoch;

  /// The serialized `MessageContent`; null unless [state] is visible.
  final Uint8List? content;
  final GroupMessageLocalState state;

  /// One of `StoredMessageCheck` (`ok`, `unverified`, ...).
  final String check;
  final Uint8List? senderDeviceId;
  final int? editedAtMicros;

  /// The content as first received, once edited; null while never edited.
  final Uint8List? originalContent;

  /// A reaction control row ([content] holds its `MessageContent`): kept
  /// apart from the feed, read by [GroupStateStore.reactions].
  final bool isReaction;

  /// A disappearing-messages timer change ([content] holds its
  /// `MessageContent` with `ttl_update`): shown as a line in the feed.
  final bool isTimer;

  /// When this device deletes the message (the group's timer when it was
  /// sent); null: it stays.
  final int? expiresAtMicros;

  /// The timer ran out: the text is gone and the feed leaves it out.
  final bool expired;

  @override
  String toString() => 'GroupStoredMessage($groupId/$messageId)';
}

enum GroupMessageLocalState { visible, removed, undecryptable }

/// One encrypted edit as it arrived: the control message [messageId] and its
/// exact bytes, from the MLS-authenticated [senderDeviceId].
class GroupEdit {
  const GroupEdit({
    required this.groupId,
    required this.messageId,
    required this.targetMessageId,
    required this.createdAtMicros,
    required this.mine,
    required this.epoch,
    required this.content,
    required this.senderDeviceId,
  });

  final String groupId;
  final String messageId;
  final String targetMessageId;

  /// The server's time of the control message: what orders edits.
  final int createdAtMicros;
  final bool mine;
  final int epoch;

  /// The serialized `MessageContent` with its `edit`.
  final Uint8List content;
  final Uint8List? senderDeviceId;
}

/// A create this device sent and has not seen answered (kept so a restart
/// sends the same request again and keeps the creator's state).
class GroupPendingCreate {
  const GroupPendingCreate({required this.request, required this.state});

  final pb.CreateGroupRequest request;

  /// The group state with the init commit pending.
  final Uint8List state;
}

/// An encrypted message whose MLS ratchet already advanced locally before the
/// server answered (kept so an offline drop followed by an `ownLeaf` echo
/// recovers the plaintext instead of leaving the row stuck in `waiting`).
class GroupPendingSend {
  const GroupPendingSend({
    required this.idempotencyKey,
    required this.ciphertextDigest,
    required this.content,
    required this.epoch,
    required this.senderDeviceId,
    required this.control,
  });

  final String idempotencyKey;

  /// Base64 SHA-256 of the MLS ciphertext sent to the server.
  final String ciphertextDigest;
  final Uint8List content;
  final int epoch;
  final Uint8List senderDeviceId;
  final bool control;
}

/// The device-local storage [GroupCrypto] uses. [write] runs its body
/// serialized with every other write to the device's encrypted storage (the
/// one-to-one pipeline included), so a body that reads the device state,
/// calls the engine and stores the result cannot lose an update.
abstract interface class GroupStateStore {
  Future<T> write<T>(Future<T> Function() body);
  Future<GroupDevice?> device();
  Future<void> putDeviceState(Uint8List state);
  Future<GroupLocal?> group(String groupId);
  Future<void> putGroup(GroupLocal group);
  Future<void> deleteGroup(String groupId);
  Future<bool> hasMessage(String groupId, String messageId);
  Future<GroupStoredMessage?> message(String groupId, String messageId);
  Future<void> putMessage(GroupStoredMessage message);
  Future<List<GroupStoredMessage>> messages(String groupId, {int limit = 50});

  /// Stores [edit] and applies it to its message when that is here and
  /// [allowed]; refused, it keeps no text. When the message is not here the
  /// edit waits for it ([applyWaitingEdits]). At most five edits of a message
  /// apply, the first by the server's time.
  Future<void> putEdit(
    GroupEdit edit, {
    required bool Function(GroupStoredMessage target) allowed,
  });

  /// Applies the edits that waited for the just stored [messageId], each when
  /// [allowed].
  Future<void> applyWaitingEdits(
    String groupId,
    String messageId, {
    required bool Function(GroupStoredMessage target, GroupEdit edit) allowed,
  });

  /// The edits that apply to [messageId], oldest first.
  Future<List<GroupEdit>> edits(String groupId, String messageId);

  /// The newest timer change stored ([GroupStoredMessage.isTimer]), or null.
  Future<GroupStoredMessage?> newestTimer(String groupId);

  /// The newest [limit] reaction rows of [groupId] ([GroupStoredMessage.isReaction]).
  Future<List<GroupStoredMessage>> reactions(String groupId, {int limit = 500});

  /// The group's disappearing-messages timer on this device, in seconds (0:
  /// off). Set only by an authenticated timer change (audit PR 3.4).
  Future<int> disappearingTtl(String groupId);
  Future<void> putDisappearingTtl(String groupId, int ttlSeconds);

  /// When this device last renewed its leaf in the group (a self-update
  /// commit), in microseconds; null: never seen (audit PR 3.6).
  Future<int?> lastSelfUpdate(String groupId);
  Future<void> putLastSelfUpdate(String groupId, int micros);
  Future<GroupPendingCreate?> pendingCreate();
  Future<void> putPendingCreate(GroupPendingCreate? pending);
  Future<List<GroupPendingSend>> pendingSends(String groupId);
  Future<void> putPendingSend(String groupId, GroupPendingSend send);
  Future<void> deletePendingSend(String groupId, String idempotencyKey);
}
