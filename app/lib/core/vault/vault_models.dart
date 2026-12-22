part of 'secure_vault.dart';

/// The `state` values of a [StoredMessage].
abstract final class StoredMessageState {
  /// A readable message; the only state that has content.
  static const String visible = 'visible';

  /// Removed by its sender or a moderator; a tombstone without content.
  static const String removed = 'removed';

  /// Its sender's account was deleted; a tombstone without content.
  static const String deletedAccount = 'deletedAccount';

  /// It could not be decrypted (by the engine, or its sealed row no longer
  /// opens under the vault key); no content.
  static const String undecryptable = 'undecryptable';

  static const Set<String> all = {
    visible,
    removed,
    deletedAccount,
    undecryptable,
  };
}

/// Monotonic peer delivery/read progress for an outgoing [StoredMessage].
abstract final class StoredMessageDeliveryState {
  static const int sent = 0;
  static const int delivered = 1;
  static const int seen = 2;
}

/// Discriminator for control rows stored in `vault_messages` for idempotency.
abstract final class StoredMessageControlKind {
  static const int none = 0;
  static const int delete = 1;
  static const int edit = 2;
  static const int receipt = 3;
  static const int ttlUpdate = 4;
  static const int reaction = 5;

  /// A control payload of a type this build does not know.
  static const int unknown = 6;

  /// Pins or unpins a message.
  static const int pin = 7;
}

/// The edits of one message that apply (`messaging.proto` MessageEdit); the
/// `edit_slot` column holds no more.
const int kMaxEditsPerMessage = 5;

/// What became of a stored edit or delete.
abstract final class StoredControlState {
  /// Applied, refused, or nothing to do.
  static const int done = 0;

  /// Its target has not arrived; it is applied when it does.
  static const int waiting = 1;

  /// Given up: too many waiting, or waited too long. Its content is gone.
  static const int dropped = 2;
}

/// One message of the decrypted history. [toString] shows ids only.
///
/// A message read back as [StoredMessageState.undecryptable] (its row did
/// not open, or its stored sort key is damaged) must never be passed to
/// [VaultTx.putMessage]: its content is null and [createdAtMicros] may be
/// 0, so writing it back would destroy the stored ciphertext and sort key.
class StoredMessage {
  const StoredMessage({
    required this.conversationId,
    required this.messageId,
    required this.createdAtMicros,
    required this.mine,
    required this.state,
    required this.generation,
    required this.epoch,
    required this.content,
    this.check = StoredMessageCheck.ok,
    this.kind = StoredMessageKind.message,
    this.senderDeviceId,
    this.deletedForMe = false,
    this.editedAtMicros,
    this.expiresAtMicros,
    this.deliveryState = StoredMessageDeliveryState.sent,
    this.deliveredAtMicros,
    this.seenAtMicros,
    this.controlKind = StoredMessageControlKind.none,
    this.targetMessageId,
    this.controlSender,
    this.controlState = StoredControlState.done,
    this.pendingUntilMicros,
    this.editSlot,
    this.originalContent,
  }) : _storedSortKey = null;

  /// A message read back from the vault: [sortKey] is the stored one, so
  /// paging continues past a row whose clear sort key is damaged.
  const StoredMessage._read({
    required this.conversationId,
    required this.messageId,
    required this.createdAtMicros,
    required this.mine,
    required this.state,
    required this.generation,
    required this.epoch,
    required this.content,
    required this.check,
    required this.kind,
    required this.senderDeviceId,
    required this.deletedForMe,
    required this.editedAtMicros,
    required this.expiresAtMicros,
    required this.deliveryState,
    required this.deliveredAtMicros,
    required this.seenAtMicros,
    required this.controlKind,
    required this.targetMessageId,
    required this.controlSender,
    required this.controlState,
    required this.pendingUntilMicros,
    required this.editSlot,
    required this.originalContent,
    required String storedSortKey,
  }) : _storedSortKey = storedSortKey;

  final String conversationId;
  final String messageId;

  /// For a row whose stored sort key is damaged: 0 (and [state] is
  /// [StoredMessageState.undecryptable]).
  final int createdAtMicros;

  /// Whether the sender is one of this user's own devices (derived by the
  /// pipeline from the sender device's pinned side). Stored in clear; the
  /// legacy sealed `from_self` column is always written equal to it.
  final bool mine;

  /// One of [StoredMessageState].
  final String state;
  final int generation;
  final int epoch;

  /// The decrypted `MessageContent` bytes (for a system row, the encoded
  /// [SystemLineContent]); required for every [StoredMessageState.visible]
  /// row whatever its [check], null for any other state.
  final Uint8List? content;

  /// One of [StoredMessageCheck]; a value other than `ok` is allowed only on
  /// a visible message row.
  final String check;

  /// One of [StoredMessageKind].
  final String kind;

  /// The sender's device id, when known.
  final Uint8List? senderDeviceId;

  /// True when hidden locally via Delete for Me (content wiped, tombstone kept).
  final bool deletedForMe;

  /// Last edit timestamp in microseconds, or null.
  final int? editedAtMicros;

  /// Disappearing-message expiration timestamp in microseconds, or null.
  final int? expiresAtMicros;

  /// One of [StoredMessageDeliveryState] (0=sent, 1=delivered, 2=seen).
  final int deliveryState;

  /// Peer-delivered timestamp in microseconds, or null.
  final int? deliveredAtMicros;

  /// Peer-seen timestamp in microseconds, or null.
  final int? seenAtMicros;

  /// One of [StoredMessageControlKind] (0 = normal visible/system message).
  final int controlKind;

  /// The message an edit or a delete is about, or null.
  final String? targetMessageId;

  /// Lower-case hex of the device a control came from, or null.
  final String? controlSender;

  /// One of [StoredControlState].
  final int controlState;

  /// When a waiting control is given up (microseconds), or null.
  final int? pendingUntilMicros;

  /// 1 to 5 for an edit that applies to its target, or null.
  final int? editSlot;

  /// The content as first received, once the message was edited; null while
  /// it never was. [VaultTx.putMessage] with null keeps the stored one.
  final Uint8List? originalContent;

  final String? _storedSortKey;

  /// The key [SecureVault.messages] pages by (`beforeSortKey`): the stored
  /// key for a message read from the vault.
  String get sortKey =>
      _storedSortKey ?? vaultSortKey(createdAtMicros, messageId);

  @override
  String toString() => 'StoredMessage($conversationId, $messageId)';
}

/// One message in a block of the search ([SecureVault.searchBlock]). Holds
/// text: no `toString`.
class SearchEntry {
  const SearchEntry(this.messageId, this.createdAtMicros, this.text);

  final String messageId;
  final int createdAtMicros;

  /// Lower-cased.
  final String text;
}

/// A file whose message is not written yet: it still has to be uploaded
/// (`vault_media_sends`). [toString] shows the local id only.
class StoredMediaSend {
  const StoredMediaSend({
    required this.localId,
    required this.conversationId,
    required this.createdAtMicros,
    required this.content,
  });

  final String localId;
  final String conversationId;
  final int createdAtMicros;

  /// What the message will say, the file's key included.
  final Uint8List content;

  @override
  String toString() => 'StoredMediaSend($localId)';
}

/// A message waiting to be sent and not yet accepted by the server: at
/// stage `encrypted` its ciphertext, or at stage `plain` its content only,
/// saved before it may be encrypted ([stage]).
/// Exactly one of [conversationId] and [recipientUserId] is set.
/// [toString] shows the idempotency key only.
class OutboxItem {
  const OutboxItem({
    required this.idempotencyKey,
    required this.localId,
    required this.expectedMessageId,
    this.conversationId,
    this.recipientUserId,
    required this.generation,
    required this.epoch,
    required this.ciphertext,
    required this.reportCommitment,
    required this.content,
    required this.createdAtMicros,
    this.stage = OutboxStage.encrypted,
    this.init,
    this.attempts = 0,
    this.lastError,
  });

  /// The row's key, and for a stage-encrypted row the idempotency key of
  /// its send. A stage-plain row's key is never put on the wire: whoever
  /// encrypts makes a new key and a new expected id in the same
  /// transaction.
  final String idempotencyKey;

  /// The caller's stable local row id, preserved across re-keying.
  final String localId;

  /// The message id the server will give this send (`expectedMessageId`).
  final String expectedMessageId;
  final String? conversationId;

  /// The reference exactly as sent.
  final String? recipientUserId;
  final int generation;
  final int epoch;
  final Uint8List ciphertext;
  final Uint8List reportCommitment;
  final Uint8List content;
  final int createdAtMicros;

  /// One of [OutboxStage]. A `plain` item has no ciphertext, no report
  /// commitment, no init and pair (0, 0).
  final String stage;

  /// The serialized `MlsInit`, exact bytes.
  final Uint8List? init;
  final int attempts;
  final String? lastError;

  @override
  String toString() => 'OutboxItem($idempotencyKey)';
}

/// The MLS group state of one generation of one conversation. [toString]
/// shows the id only. (It stays here rather than in `vault_records.dart`
/// because the vault guard pins this `toString` to this file.)
class GroupRecord {
  const GroupRecord({
    required this.conversationId,
    required this.generation,
    required this.epoch,
    required this.state,
    this.pending,
    this.provisional = false,
    this.provisionalCreatedAtMicros,
  });

  final String conversationId;
  final int generation;
  final int epoch;
  final Uint8List state;

  /// The commit this device built and has not seen accepted yet.
  final PendingCommit? pending;

  /// True while the group was created locally and the server has not
  /// accepted it. No mark is ever written for a provisional group.
  final bool provisional;

  /// When a provisional group was created; required when [provisional].
  final int? provisionalCreatedAtMicros;

  bool get hasPending => pending != null;

  @override
  String toString() => 'GroupRecord($conversationId)';
}

/// An outbox row that does not open, by what it says in clear. Defines no
/// `toString`.
class UnreadableOutboxRow {
  const UnreadableOutboxRow({
    required this.key,
    this.conversationId,
    this.recipientUserId,
    this.expectedMessageId,
    this.hasInit = false,
    this.newer = false,
  });

  /// Its idempotency key.
  final String key;
  final String? conversationId;

  /// The recipient of a first message ([conversationId] is null), when that
  /// much of the row still opens.
  final String? recipientUserId;

  /// The message id the server gives this send: a stored message under it
  /// means the row went out after all.
  final String? expectedMessageId;

  /// It carries the start of a group: later messages depend on it.
  final bool hasInit;

  /// Its stage is one this app does not know: a newer app wrote it, and
  /// nothing is wrong with it.
  final bool newer;
}

/// What [SecureVault.outbox] could read: the readable [items], oldest first,
/// and the rows that no longer open under the vault key (or hold a malformed
/// value). Those rows are kept; the caller decides, for example
/// `VaultTx.deleteOutbox(key)`. [toString] shows counts only.
class OutboxRead {
  const OutboxRead(this.items, this.unreadable);

  final List<OutboxItem> items;
  final List<UnreadableOutboxRow> unreadable;

  /// The idempotency keys of [unreadable].
  List<String> get unreadableKeys => [for (final r in unreadable) r.key];

  @override
  String toString() =>
      'OutboxRead(${items.length} items, ${unreadableKeys.length} unreadable)';
}
