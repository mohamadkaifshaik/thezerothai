import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:dzeroth/core/crypto/mls_derivations.dart'
    show expectedMessageId;
import 'package:dzeroth/core/crypto/mls_pair.dart';

import 'cipher/vault_cipher.dart';
import 'db/vault_database.dart';
import 'vault_records.dart';
import 'vault_status.dart';

export 'vault_records.dart';

part 'db/drift_secure_vault.dart';
part 'db/drift_vault_tx.dart';
part 'db/vault_migration.dart';
part 'vault_models.dart';

/// The encrypted, durable store of one user's end-to-end encryption state
/// and decrypted message history. Not a cache: nothing is trimmed, nothing
/// is dropped because a read failed, and nothing is wiped because of a key
/// problem (only [wipe] and `wipeVaultFile` delete rows).
///
/// Every value except ids, sort keys, message state, generation and epoch
/// is sealed with the user's [VaultCipher], bound to its table, column and
/// row key.
///
/// Rules for the code that uses it (the vault session and the messaging
/// engine):
///
/// - Write only inside [transaction] bodies, through the [VaultTx] they get.
///   A read made from outside the body while a transaction is open waits on
///   drift's lock until the transaction ends.
/// - The vault does NOT serialise its callers: two concurrent [transaction]s
///   run one after the other inside the database, but nothing orders a read
///   against a write, or two writers of one conversation. The vault session
///   owns that, with a keyed mutex and, on the web, single-tab ownership.
/// - On the web, after any failed write (a storage or worker error, not a
///   failure the body threw itself), close the vault and open it again
///   before writing more; do not keep using a connection that failed.
/// - Never call `wipeVaultFile` for a uid whose vault is open (it throws
///   [StateError] for a vault opened in this process). It erases every
///   copy the platform can find (on the web: every copy the storage probe
///   lists; one it cannot list survives): call it only for an explicit
///   user reset or
///   sign-out, a different user signing in, or a key loss the session has
///   confirmed. NEVER call it because of [VaultStatus.storageChanged]: that
///   would destroy the history the status is protecting.
/// - Setting keys ([VaultTx.putSetting]) are stored in clear: never put a
///   user id, a conversation id that is not already a clear column, or any
///   content in a key.
/// - [OutboxItem.lastError] is sealed but should still be a short error
///   code, never text returned by the server.
///
/// After [close] or [wipe], every call throws [StateError]; while [wipe]
/// runs, every new call does too.
/// The messages of ONE conversation of ONE vault that a reader has opened, so
/// that reading its window again decrypts only what is new (P0.5).
///
/// A message is reused only while its whole stored row is the same, sealed
/// bytes included: an edit, a delivery mark or a delete changes the row and it
/// is opened again. So nothing has to say what changed. It holds decrypted
/// text: keep it no longer than the text it feeds, and [retain] what is still
/// shown. Defines no `toString`.
class MessageRowCache {
  final Map<String, (VaultMessageRow, StoredMessage)> _rows = {};

  int get length => _rows.length;

  /// Forgets every message but [messageIds].
  void retain(Set<String> messageIds) =>
      _rows.removeWhere((id, _) => !messageIds.contains(id));

  void clear() => _rows.clear();

  StoredMessage? _of(VaultMessageRow row) {
    final hit = _rows[row.messageId];
    return hit != null && hit.$1 == row ? hit.$2 : null;
  }

  void _put(VaultMessageRow row, StoredMessage message) {
    // One that does not open is tried again every time.
    if (message.state == StoredMessageState.undecryptable) return;
    _rows[row.messageId] = (row, message);
  }
}

abstract interface class SecureVault {
  String get uid;

  /// The storage this vault lives in: on the web the drift storage's name
  /// (`opfsShared`, `opfsLocks`, `sharedIndexedDb`), on Android `native`.
  /// The vault session records it outside the vault (the storage marker).
  String get storageName;

  /// True when this open found no vault and wrote a new owner stamp and
  /// sentinel; false when it opened an existing one.
  bool get createdThisOpen;

  /// Runs [body] in one database transaction: if [body] throws, nothing it
  /// wrote is kept. [tx] must only be used inside [body] (otherwise
  /// [StateError]). Transactions do not nest ([StateError]). Reads made
  /// through this vault inside [body] see [body]'s writes.
  Future<T> transaction<T>(Future<T> Function(VaultTx tx) body);

  /// This device's id, or null before the device was created.
  Future<Uint8List?> deviceId();

  /// This device's engine state, or null before the device was created.
  Future<Uint8List?> deviceState();

  /// The group state of one generation of [conversationId], or null.
  Future<GroupRecord?> group(String conversationId, int generation);

  /// Every generation of [conversationId], ascending generation.
  Future<List<GroupRecord>> groups(String conversationId);

  /// The conversations that have a group state: distinct, ascending. Group
  /// chats (ids starting `grp:`, `VaultGroupStateStore`) are left out: they
  /// are not one-to-one conversations and that pipeline never walks them.
  Future<List<String>> groupConversationIds();

  /// The marks and sync record of [conversationId], or null when it has none
  /// (an absent mark is below every pair: `MlsPair.above(pair, null)`).
  Future<ConversationRecord?> conversation(String conversationId);

  /// The devices pinned in [conversationId], ascending device id hex.
  Future<List<MemberRecord>> members(String conversationId);

  /// Whether an outbox item expects the message id [expectedMessageId].
  /// Reads no sealed column.
  Future<bool> hasOutboxExpecting(String expectedMessageId);

  /// Whether the commit digest ([digestHex], 64 hex) was recorded for [pair]
  /// with [VaultTx.addSent]. Reads no sealed column.
  Future<bool> hasSent(String conversationId, MlsPair pair, String digestHex);

  /// Up to [limit] messages of [conversationId], newest first, strictly
  /// older than [beforeSortKey] when given ([StoredMessage.sortKey]). There
  /// is no cap on history: page with the last returned sort key until the
  /// result is shorter than [limit]. A row that no longer opens under the
  /// vault key comes back as [StoredMessageState.undecryptable] with no
  /// content; it is never deleted. Never write such a message back with
  /// [VaultTx.putMessage]: its content is null and its time may be 0, so
  /// that would replace the stored ciphertext and sort key for good.
  /// [onlyControlKind]: only control rows of that [StoredMessageControlKind]
  /// (for example every reaction of a conversation), whatever
  /// [includeControl] says. [onlyKind]: only rows of that
  /// [StoredMessageKind]; the others are not even opened.
  /// [cache]: messages opened before are taken from it while their stored
  /// row is unchanged, and the ones opened now are added.
  Future<List<StoredMessage>> messages(
    String conversationId, {
    int limit = 50,
    String? beforeSortKey,
    bool includeControl = false,
    bool includeDeletedForMe = false,
    int? onlyControlKind,
    String? onlyKind,
    MessageRowCache? cache,
  });

  /// The stored messages of [conversationId] among [messageIds], in no order.
  /// [controlKinds]: only rows of these [StoredMessageControlKind]s; the
  /// others are not opened. [cache]: as for [messages].
  Future<List<StoredMessage>> messagesById(
    String conversationId,
    Iterable<String> messageIds, {
    Set<int>? controlKinds,
    MessageRowCache? cache,
  });

  /// The conversations that have messages, one-to-one and group chats.
  Future<List<String>> messageConversations();

  /// The conversations that have messages the search does not know yet.
  Future<List<String>> conversationsToIndex();

  /// The search blocks of [conversationId]. Reads no sealed column.
  Future<List<int>> searchBlocks(String conversationId);

  /// What is in the search block [block]; empty when it is gone, or no longer
  /// opens under the vault key.
  Future<List<SearchEntry>> searchBlock(String conversationId, int block);

  /// What was said in the messages [messageIds] of [conversationId], where it
  /// was written down ([VaultTx.putTranscript]), by message. One that no longer
  /// opens under the vault key is left out.
  Future<Map<String, Uint8List>> transcripts(
    String conversationId,
    Iterable<String> messageIds,
  );

  /// One part of the encrypted file [objectId], or null when it is not here.
  Future<Uint8List?> mediaPart(String objectId, int part);

  /// The files whose message is not written yet, oldest first. One that no
  /// longer opens under the vault key is left out.
  Future<List<StoredMediaSend>> mediaSends();

  /// Returns up to [limit] stored messages whose `expires_at` is <= [nowMicros]
  /// and whose sealed `content` has not yet been wiped. Reads no sealed column
  /// beyond returning ids/conversationIds.
  Future<List<({String conversationId, String messageId})>> expiredMessages(
    int nowMicros, {
    int limit = 100,
  });

  /// Up to [limit] waiting controls whose time ran out at [nowMicros]
  /// (`pending_until`). Reads no sealed column.
  Future<List<({String conversationId, String messageId})>> expiredWaiting(
    int nowMicros, {
    int limit = 100,
  });

  /// The edits and deletes about [targetMessageId] in [state] (one of
  /// [StoredControlState]), oldest first.
  Future<List<StoredMessage>> controlsOf(
    String conversationId,
    String targetMessageId, {
    required int state,
  });

  /// Up to [limit] edits and deletes that do not say in clear which message
  /// they are about, oldest first: rows a version 3 app wrote.
  Future<List<StoredMessage>> unlinkedControls({int limit = 100});

  /// The messages on this device that a waiting control is about: a version 3
  /// app stored them without looking for it.
  Future<List<({String conversationId, String messageId})>> waitingWithTarget();

  /// The earliest time (in microseconds) the sweep has something to do: a
  /// disappearing message's `expires_at` or a waiting control's
  /// `pending_until`; null when there is none.
  Future<int?> nextExpirationMicros();

  Future<StoredMessage?> message(String conversationId, String messageId);

  /// Whether the message is stored (any state). Reads no sealed column, so
  /// it is the dedupe check before decrypting.
  Future<bool> hasMessage(String conversationId, String messageId);

  /// Pending items, oldest first, of one conversation or of all. A row that
  /// cannot be read does not hide the others: its key is listed in
  /// [OutboxRead.unreadableKeys] and the row is left in place. A cipher that
  /// cannot run throws [VaultKeyException] (nothing is reported unreadable
  /// because of an outage).
  ///
  /// Of all: the one-to-one items only, as [groupConversationIds]. A group
  /// chat's rows are read by its own id ([outboxGroupChats]).
  Future<OutboxRead> outbox({String? conversationId});

  /// The group chats (ids starting [kVaultGroupChatPrefix]) with an outbox
  /// row, ascending. Reads no sealed column.
  Future<List<String>> outboxGroupChats();

  /// Whether the vault key opens this vault's own sentinel right now: what
  /// tells a damaged row from a vault that cannot be read. False when the key
  /// does not open it; a cipher that cannot run throws [VaultKeyException].
  Future<bool> checkKey();

  /// A value stored with [VaultTx.putSetting], or null.
  Future<Uint8List?> setting(String key);

  /// Every setting whose key starts with [prefix] (not empty), by key. One
  /// that does not open is left out, and stays where it is.
  Future<Map<String, Uint8List>> settings(String prefix);

  /// The check an encrypted send makes after its outbox row was committed
  /// and before any network call (addendum R7): true only when this vault
  /// holds the outbox row [idempotencyKey] at an encrypted stage. Read-only;
  /// reads no sealed column.
  ///
  /// STATED LIMIT (R7 allows it): this is NOT the web persistence barrier.
  /// The read uses this vault's own connection. Drift awaits the file system
  /// flush after a statement that leaves SQLite in autocommit, including
  /// COMMIT. Persistence at this point has not been verified in a browser.
  /// A second, independent, read-only connection is what the barrier
  /// needs, and drift 2.35 cannot open one (see `vault_open_web.dart`). On
  /// Android a SQLite commit is durable when `transaction()` returns, so the
  /// answer is exact there.
  Future<bool> confirmStored(String idempotencyKey);

  /// Deletes every row (one transaction), compacts the file (`VACUUM`; with
  /// `secure_delete` on, freed pages are zeroed), then destroys the cipher
  /// (its platform key). From the start every other call is refused, so no
  /// transaction can commit rows under the key about to go. If the rows
  /// cannot be deleted this throws, the cipher is left alone and the vault
  /// is usable again (nothing was deleted). Once the rows are gone the vault
  /// is closed, even if compacting or destroying the cipher throws.
  Future<void> wipe();

  Future<void> close();
}

/// The writes of one [SecureVault.transaction].
abstract interface class VaultTx {
  /// Creates or replaces this device's id and state.
  Future<void> putDevice(Uint8List deviceId, Uint8List deviceState);

  /// Replaces this device's state; [StateError] when there is no device.
  Future<void> putDeviceState(Uint8List deviceState);

  /// Creates or replaces one generation's group state. A provisional record
  /// needs [GroupRecord.provisionalCreatedAtMicros] ([ArgumentError]). Never
  /// touches the marks.
  Future<void> putGroup(GroupRecord record);

  /// Deletes one generation's group state. Never touches the marks, so
  /// deleting a provisional group leaves the earlier marks as they were.
  Future<void> deleteGroup(String conversationId, int generation);

  /// Makes a provisional group final and writes the marks, all in this
  /// transaction. [StateError] when the group is absent or not provisional,
  /// or when a mark is not strictly above the stored one; [ArgumentError]
  /// when [afterPair] or [joinHighWater] is of another generation than
  /// [generation] (nothing is written then).
  Future<void> clearProvisional(
    String conversationId,
    int generation, {
    required MlsPair afterPair,
    MlsPair? joinHighWater,
  });

  /// Raises the after-pair mark. [StateError] when the stored group of
  /// `pair.generation` is provisional, or when [pair] is not strictly above
  /// the stored mark (marks never move back; an absent mark is below every
  /// pair).
  Future<void> setAfterPair(String conversationId, MlsPair pair);

  /// Raises the join high-water mark; the same rules as [setAfterPair].
  Future<void> setJoinHighWater(String conversationId, MlsPair pair);

  /// Replaces the sync record only; never touches the marks. [ArgumentError]
  /// for an integer or a completed epoch outside 0..2^53 - 1.
  Future<void> putConversationSync(
    String conversationId,
    ConversationSync sync,
  );

  Future<void> putMember(MemberRecord member);
  Future<void> deleteMember(String conversationId, Uint8List deviceId);

  /// Records a commit digest sent at [pair].
  Future<void> addSent(String conversationId, MlsPair pair, String digestHex);

  /// Deletes the digests of pairs below [pair]; the digests of [pair] stay.
  Future<void> clearSentBefore(String conversationId, MlsPair pair);

  /// Creates or replaces a message. A [StoredMessageState.visible] message
  /// needs content; every other state must have none ([ArgumentError]).
  ///
  /// This and every other call that takes a message's content away
  /// ([setMessageState], [deleteMessageForMe], [expireMessage]) also wipes its
  /// original content and the text of its edits.
  Future<void> putMessage(StoredMessage m);

  /// Marks the stored control [messageId]: about [targetMessageId], sent by
  /// [controlSender], in [controlState] with [editSlot]; [expiresAtMicros] is
  /// when an edit's text goes (its target's own expiry). Never changes its
  /// content.
  Future<void> markControl(
    String conversationId,
    String messageId, {
    required String targetMessageId,
    String? controlSender,
    int controlState = StoredControlState.done,
    int? pendingUntilMicros,
    int? editSlot,
    int? expiresAtMicros,
  });

  /// Wipes the content of the stored control [messageId] and leaves the row,
  /// so it is never fetched again. [controlState] is done or dropped.
  Future<void> wipeControl(
    String conversationId,
    String messageId, {
    int controlState = StoredControlState.done,
  });

  /// Drops the oldest waiting controls of [conversationId] until [sender] has
  /// at most [perSender] and the conversation at most [perConversation]. Over
  /// the conversation's limit, the sender with the most waiting loses its
  /// oldest, so nobody can push another sender's out. Other conversations are
  /// never touched.
  Future<void> capWaiting(
    String conversationId,
    String sender, {
    required int perSender,
    required int perConversation,
  });

  /// Wipes the text a version 3 app left behind: the original of a message
  /// that is no longer readable, and the text of an edit whose message is not
  /// readable or not here. Answers how many rows changed.
  Future<int> wipeLeftoverEdits();

  /// Sets the state of a stored message and, for any state but
  /// [StoredMessageState.visible], clears its content (stores NULL). Setting
  /// [StoredMessageState.visible] this way is refused ([ArgumentError]: a
  /// readable message comes through [putMessage]). A message that is not
  /// stored is left absent.
  Future<void> setMessageState(
    String conversationId,
    String messageId,
    String state,
  );

  /// Delete-for-me on a single message: wipes sealed `content` and sets
  /// `deleted_for_me = 1`, keeping the tombstone row so re-sync never
  /// resurrects it.
  Future<void> deleteMessageForMe(String conversationId, String messageId);

  /// Expires a disappearing message: wipes sealed `content`, clears
  /// `expires_at`, and marks `deleted_for_me = 1` + `state = removed`.
  Future<void> expireMessage(String conversationId, String messageId);

  /// Monotonically advances an outgoing message's delivery state
  /// (`sent -> delivered -> seen`). Never regresses a higher state.
  Future<void> advanceDeliveryState(
    String conversationId,
    String messageId, {
    required int deliveryState,
    int? timestampMicros,
  });

  /// Updates all outgoing messages in [conversationId] created at or before
  /// [upToCreatedAtMicros] monotonically to [deliveryState].
  Future<void> advanceDeliveryStateUpTo(
    String conversationId, {
    required int upToCreatedAtMicros,
    required int deliveryState,
    int? timestampMicros,
  });

  /// Delete-for-me: deletes the conversation's messages, all of them or
  /// those created at or before [upToCreatedAtMicros] (inclusive; a
  /// negative bound deletes nothing, the largest int deletes all). Group
  /// state and outbox items are not touched ([deleteGroup], [deleteOutbox]).
  Future<void> deleteConversation(
    String conversationId, {
    int? upToCreatedAtMicros,
  });

  /// [ArgumentError] for an empty local id or expected message id, among
  /// the stage rules.
  Future<void> putOutbox(OutboxItem item);
  Future<void> deleteOutbox(String idempotencyKey);
  Future<void> holdOutbox(String key, DateTime until, Duration delay);
  Future<void> putSetting(String key, Uint8List value);

  /// Puts the newest [limit] messages of [conversationId] that the search does
  /// not know into a new block. [textOf] gives the text to find a message by,
  /// null for none; `transcript` is what was said in it, if that was written
  /// down. They are read, sealed and marked in this one transaction, so a
  /// change can never fall in between. Answers how many were looked at.
  Future<int> indexMessages(
    String conversationId, {
    required String? Function(StoredMessage message, Uint8List? transcript)
    textOf,
    int limit = 200,
  });

  /// Keeps a part of the encrypted file [objectId] of a message that is stored
  /// here with its content; for any other message it keeps nothing, so a slow
  /// download cannot bring back the file of a message that is gone. The file
  /// goes with the content of its message, whichever call takes that away.
  /// Answers whether it was kept.
  Future<bool> putMediaPart(
    String conversationId,
    String messageId,
    String objectId, {
    required Uint8List bytes,
    required int storedAtMicros,
    int part = 0,
  });

  /// Keeps [payload], what was said in a message that is stored here with its
  /// content, in place of what was kept before; for any other message it keeps
  /// nothing. Writing it down takes a while, and a message that expired or was
  /// deleted meanwhile must not live on as its own words. It goes with the
  /// content of its message, whichever call takes that away. The search looks
  /// at the message again, unless it has the [sameWords] as before and only
  /// something beside them is new. Answers whether it was kept.
  Future<bool> putTranscript(
    String conversationId,
    String messageId, {
    required Uint8List payload,
    required int storedAtMicros,
    bool sameWords = false,
  });

  /// Saves a file to send, with its [parts]. The write that puts a message
  /// with this local id into the outbox takes the row away and gives the file
  /// to that message.
  Future<void> putMediaSend(StoredMediaSend send, List<Uint8List> parts);

  /// The server named the file of the send [localId] [objectId]; [content] is
  /// what the message says now. Nothing when there is no such send.
  Future<void> nameMediaSend(
    String localId,
    String objectId,
    Uint8List content,
  );

  /// Drops a send and its file.
  Future<void> deleteMediaSend(String localId);

  /// Deletes the files that belong to no message, waiting row or send, and
  /// then the oldest until the rest takes at most [maxBytes] (a file still to
  /// be sent stays).
  Future<void> sweepMedia({required int maxBytes});

  /// Deletes every setting whose key starts with [prefix] (not empty).
  Future<void> deleteSettings(String prefix);
}

/// Opens [uid]'s vault on [db] with [cipher]: the part of `openVault` that
/// does not depend on the platform. [db] is closed on every failure.
///
/// It never deletes a row.
///
/// - No `vault_meta` row and no other rows: a new vault. The owner stamp
///   and the sealed sentinel are written in one transaction. With [create]
///   false (the flag is not on) nothing is written: [VaultStatus.unavailable].
/// - The sentinel opens to the expected value under [cipher]: ready. When
///   the owner stamp names another uid (the file is per user, so only
///   corruption can do that) and the sentinel still opens, the stamp is
///   rewritten to [uid] in a transaction.
/// - The sentinel does not authenticate, or holds another value, or there
///   are rows but no `vault_meta` row: [VaultOpenException] with
///   [VaultStatus.keyLost], whatever the owner stamp says. Nothing is
///   changed: wiping after key loss is decided by the caller (it needs the
///   loss confirmed on two launches) and done with `wipeVaultFile`.
/// - The cipher is unavailable, the storage fails, the open takes longer
///   than [openTimeout], or the file was stamped by a newer schema:
///   [VaultStatus.unavailable], nothing written. After a timeout the
///   abandoned open may still finish in the background; at most it stamps
///   a new, empty vault for [uid] or rewrites a corrupted owner stamp.
/// - A file below schema version 2 is migrated here: the additive SQL ran
///   when drift opened it; the sealed step (`_migrateSealedV1`) runs only
///   after the sentinel opened, under [openTimeout]. On a timeout the
///   database is closed, so the step never half-applies: it is one
///   transaction, which either commits whole or rolls back (the stamp stays
///   1) and starts over at the next open. It never deletes a row.
///
/// With [registerAs] (`openVault` passes the database name), the open vault
/// is counted in this isolate's registry until it is closed or wiped, and
/// `wipeVaultFile` refuses that name meanwhile ([isVaultOpenInProcess]).
/// [storageName] becomes [SecureVault.storageName] (`openVault` passes the
/// storage the platform chose).
Future<SecureVault> openVaultOnDatabase(
  VaultDatabase db, {
  required String uid,
  required VaultCipher cipher,
  Duration openTimeout = const Duration(seconds: 30),
  String? registerAs,
  String storageName = 'native',
  bool create = true,
}) async {
  final bool created;
  try {
    created = await _claim(db, uid, cipher, create).timeout(openTimeout);
  } catch (error) {
    await db.closeQuietly();
    throw VaultOpenException(_statusFor(error));
  }
  if (registerAs != null) {
    _openVaultNames[registerAs] = (_openVaultNames[registerAs] ?? 0) + 1;
  }
  return _DriftSecureVault(
    db,
    uid,
    cipher,
    registerAs,
    storageName: storageName,
    createdThisOpen: created,
  );
}

/// Vault database names open in this ISOLATE (a name can be open more than
/// once, e.g. a test opening a second instance), counted. A Dart top-level:
/// each isolate has its own copy.
final Map<String, int> _openVaultNames = {};

/// Whether a vault opened with `registerAs: name` is still open in THIS
/// ISOLATE (despite the name, not process-wide): another tab, or another
/// isolate of the same process (e.g. a background isolate), is not seen.
/// Only the UI isolate's vault session opens the vault.
bool isVaultOpenInProcess(String name) => (_openVaultNames[name] ?? 0) > 0;

void _releaseVaultName(String name) {
  final count = (_openVaultNames[name] ?? 0) - 1;
  if (count > 0) {
    _openVaultNames[name] = count;
  } else {
    _openVaultNames.remove(name);
  }
}

/// Only this constant setting name is visible outside the sealed value.
/// Values are UTC microseconds and the original wait for clock rollback.
class OutboxRetryHolds {
  static const settingKey = 'outbox_retry_holds';
  static const limit = 1024;
  final Map<String, List<int>> _rows = {};

  OutboxRetryHolds.decode(Uint8List? bytes) {
    if (bytes == null) return;
    const corrupt = VaultCorruptException('vault_settings');
    try {
      final data = jsonDecode(utf8.decode(bytes));
      if (data is! Map || data['version'] != 1) throw corrupt;
      final rows = data['rows'];
      if (rows is! Map || rows.length > limit) throw corrupt;
      for (final entry in rows.entries) {
        if (entry.value case [final int until, final int delay]
            when delay > 0) {
          _rows[entry.key as String] = [until, delay];
        } else {
          throw corrupt;
        }
      }
    } on FormatException {
      throw corrupt;
    }
  }

  Uint8List encode() => utf8.encode(jsonEncode({'version': 1, 'rows': _rows}));

  void hold(String key, DateTime until, Duration delay) {
    if (_rows.length >= limit && !_rows.containsKey(key)) {
      throw StateError('Retry hold capacity reached');
    }
    _rows[key] = [until.microsecondsSinceEpoch, delay.inMicroseconds];
  }

  bool remove(String key) => _rows.remove(key) != null;
  void retain(Set<String> keys) =>
      _rows.removeWhere((key, _) => !keys.contains(key));

  Duration? remaining(String key, DateTime now) {
    final row = _rows[key];
    if (row == null) return null;
    return Duration(
      microseconds: (row.first - now.microsecondsSinceEpoch).clamp(0, row.last),
    );
  }
}
