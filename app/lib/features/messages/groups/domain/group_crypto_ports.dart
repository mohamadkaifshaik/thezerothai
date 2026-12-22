import 'dart:typed_data';

import '../../../../core/vault/secure_vault.dart' show MessageRowCache;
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

  /// Starts the group's next MLS generation (an admin's call, flag
  /// `groups_reset`).
  Future<pb.Group> resetEncryption(pb.ResetGroupEncryptionRequest request);
}

/// The MLS generation a group is created at; every reset starts the next.
const int kGroupFirstGeneration = 1;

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
    this.generation = kGroupFirstGeneration,
    this.sinceToken = '',
    this.pending,
  });

  final String groupId;

  /// The MLS generation [state] belongs to (the number of resets plus one).
  final int generation;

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
    generation: generation,
    epoch: epoch ?? this.epoch,
    state: state ?? this.state,
    afterEpoch: afterEpoch ?? this.afterEpoch,
    sinceToken: sinceToken ?? this.sinceToken,
    pending: clearPending ? null : (pending ?? this.pending),
  );

  @override
  String toString() => 'GroupLocal($groupId, $generation:$epoch)';
}

/// One decrypted (or undecryptable) group message kept on this device.
class GroupStoredMessage {
  const GroupStoredMessage({
    required this.groupId,
    required this.messageId,
    required this.createdAtMicros,
    required this.mine,
    required this.epoch,
    this.generation = kGroupFirstGeneration,
    this.content,
    this.state = GroupMessageLocalState.visible,
    this.check = 'ok',
    this.senderDeviceId,
    this.editedAtMicros,
    this.originalContent,
    this.isReaction = false,
    this.isTimer = false,
    this.isPin = false,
    this.expiresAtMicros,
    this.expired = false,
  });

  final String groupId;
  final String messageId;
  final int createdAtMicros;
  final bool mine;
  final int epoch;
  final int generation;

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

  /// A message pinned or unpinned ([content] says which): kept apart from the
  /// feed, read by [GroupStateStore.pins].
  final bool isPin;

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
    this.generation = kGroupFirstGeneration,
  });

  final String groupId;
  final String messageId;
  final String targetMessageId;
  final int generation;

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

/// A message this device has written and the server has not answered, in the
/// order it goes out. It is stored before anything is sent, so it survives
/// the app being closed at any moment.
class GroupOutboxRow {
  const GroupOutboxRow({
    required this.key,
    required this.localId,
    required this.content,
    required this.createdAtMicros,
    this.generation = 0,
    this.epoch = 0,
    this.ciphertext,
    this.reportCommitment,
    this.attempts = 0,
    this.lastError,
  });

  /// The idempotency key of its send once [encrypted]: the same key goes with
  /// the same bytes, every time. A row not encrypted yet has a key of its own
  /// that is never sent.
  final String key;

  /// Its id on this device, the same for its whole life.
  final String localId;

  /// The serialized `MessageContent`.
  final Uint8List content;
  final int createdAtMicros;

  /// The pair [ciphertext] was made in.
  final int generation;
  final int epoch;
  final Uint8List? ciphertext;
  final Uint8List? reportCommitment;
  final int attempts;

  /// Why the server refused it (`sendErrorName`). Nothing goes past it until
  /// the user sends it again or deletes it.
  final String? lastError;

  bool get encrypted => ciphertext != null;
}

/// The outbox of one group: the rows that open, oldest first, and the keys of
/// those that do not (`aside`: set aside, nothing waits for it).
class GroupOutboxRead {
  const GroupOutboxRead(this.rows, [this.unreadable = const []]);

  final List<GroupOutboxRow> rows;
  final List<({String key, bool aside})> unreadable;

  /// A row that does not open still holds the ones behind it.
  bool get held => unreadable.any((r) => !r.aside);
}

/// A reset this device sent and has not seen answered (kept so a retry sends
/// the same bytes, and a lost answer is recognised in the commit list).
class GroupPendingReset {
  const GroupPendingReset({required this.request, required this.state});

  final pb.ResetGroupEncryptionRequest request;

  /// The new MLS group's state with its first commit pending.
  final Uint8List state;

  /// The generation the reset starts.
  int get generation => request.expectedGeneration.toInt() + 1;
}

/// The stored commit this device could not apply: it reads nothing after it
/// until a member's welcome or an admin's reset brings it back.
class GroupRepair {
  const GroupRepair({
    required this.generation,
    required this.epoch,
    this.senderId = '',
    this.senderDeviceId = '',
    this.senderDeviceCode,
    this.reported = false,
  });

  /// The pair the commit was built on.
  final int generation;
  final int epoch;

  /// Who sent it: "" for an account since deleted.
  final String senderId;

  /// The device that sent it: "" when the server does not know (a commit from
  /// before it recorded devices).
  final String senderDeviceId;

  /// That device's verification code (`deviceCode`), when the tree lists it.
  final String? senderDeviceCode;

  /// The server was told (`RejoinGroup.bad_commit_*`).
  final bool reported;

  bool sameCommit(GroupRepair? other) =>
      other != null && other.generation == generation && other.epoch == epoch;

  GroupRepair asReported() => GroupRepair(
    generation: generation,
    epoch: epoch,
    senderId: senderId,
    senderDeviceId: senderDeviceId,
    senderDeviceCode: senderDeviceCode,
    reported: true,
  );
}

/// How often the engine failed on one message or commit for a reason that may
/// pass, and when it last did.
class GroupRetry {
  const GroupRetry({required this.count, required this.atMicros});

  final int count;
  final int atMicros;
}

/// The device-local storage [GroupCrypto] uses. [write] runs its body
/// serialized with every other write to the device's encrypted storage (the
/// one-to-one pipeline included), so a body that reads the device state,
/// calls the engine and stores the result cannot lose an update.
abstract interface class GroupStateStore {
  Future<T> write<T>(Future<T> Function() body);
  Future<GroupDevice?> device();
  Future<void> putDeviceState(Uint8List state);

  /// The state of the newest generation this device holds.
  Future<GroupLocal?> group(String groupId);

  /// Stores [group], replacing the state of an older generation.
  Future<void> putGroup(GroupLocal group);

  /// Deletes the MLS state, the repair mark and the retry counts (the
  /// decrypted history stays).
  Future<void> deleteGroup(String groupId);

  /// The commit this device is stopped at, or null.
  Future<GroupRepair?> repair(String groupId);
  Future<void> putRepair(String groupId, GroupRepair? repair);

  /// Failures that may pass, by message id or commit.
  Future<Map<String, GroupRetry>> retries(String groupId);
  Future<void> putRetries(String groupId, Map<String, GroupRetry> retries);
  Future<GroupPendingReset?> pendingReset(String groupId);
  Future<void> putPendingReset(String groupId, GroupPendingReset? pending);
  Future<bool> hasMessage(String groupId, String messageId);
  Future<GroupStoredMessage?> message(String groupId, String messageId);
  Future<void> putMessage(GroupStoredMessage message);

  /// Wipes this device's copy of a message, for this person only: the feed
  /// leaves it out ([GroupStoredMessage.expired]). Nothing without a copy.
  Future<void> deleteForMe(String groupId, String messageId);

  /// [cache] (here and below): what the reader opened before is not opened
  /// again while it is unchanged.
  Future<List<GroupStoredMessage>> messages(
    String groupId, {
    int limit = 50,
    MessageRowCache? cache,
  });

  /// The stored messages and timer changes among [messageIds], by id: what
  /// has a row in the feed. Edits and reactions are left out unopened.
  Future<Map<String, GroupStoredMessage>> feedRows(
    String groupId,
    Iterable<String> messageIds, {
    MessageRowCache? cache,
  });

  /// The messages that the edits among [messageIds] change.
  Future<Set<String>> editTargets(String groupId, Iterable<String> messageIds);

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
  Future<List<GroupStoredMessage>> reactions(
    String groupId, {
    int limit = 500,
    MessageRowCache? cache,
  });

  /// The newest [limit] pin rows of [groupId] ([GroupStoredMessage.isPin]).
  Future<List<GroupStoredMessage>> pins(String groupId, {int limit = 200});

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

  /// The rows waiting to go out. Reads only.
  Future<GroupOutboxRead> outbox(String groupId);

  /// Counts the rows of [groupId] that do not open, before a drain
  /// (`OutboxQuarantine`). It writes: never call it inside [write].
  Future<void> reviewOutbox(String groupId);

  /// The groups with a row in the outbox.
  Future<List<String>> outboxGroups();
  Future<void> putOutbox(String groupId, GroupOutboxRow row);
  Future<void> deleteOutbox(String key);

  /// Every row of [groupId], the ones that do not open included.
  Future<void> clearOutbox(String groupId);

  /// Whether the encrypted row [key] is in the storage a crash cannot undo:
  /// asked before its bytes leave the device.
  Future<bool> confirmStored(String key);

  /// The server's own retry time for the row [key], and what is left of it.
  Future<void> holdOutbox(String key, DateTime until, Duration delay);
  Future<Duration?> outboxHold(String key, DateTime now);

  /// The newest page of [groupId] as the server last gave it, the group and
  /// its tokens included, without any message bytes: what its thread is drawn
  /// from before the server answers. Null when the group was never opened.
  Future<pb.ListGroupMessagesResponse?> page(String groupId);

  /// Every group with a [page], in no order.
  Future<List<pb.Group>> pagedGroups();
  Future<void> putPage(pb.ListGroupMessagesResponse page);
  Future<void> deletePage(String groupId);
}
