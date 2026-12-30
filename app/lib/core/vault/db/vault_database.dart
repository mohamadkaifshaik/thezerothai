import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../cipher/vault_cipher.dart' show requireVaultKeyAlias, vaultKeyAlias;

part 'vault_database.g.dart';

// The vault's on-disk schema. It is NOT a cache: nothing here is trimmed,
// dropped on error or kept in memory. Renaming a table or a column, or
// changing a row key, orphans every value sealed under the old name (see
// [vaultSealLabel] and [vaultRowKey]); `vault_schema_test.dart` pins them.
//
// Clear columns are only: ids (conversation, message, idempotency key,
// setting key, the fixed meta/device slot, the device id as hex, the expected
// message id, the local id), sort keys, message state, check and kind, the
// outbox stage, `mine`, generation, epoch (and the other pair columns: marks,
// member `since`, sent digests), the provisional flag and time, the member
// side, the owner uid and the schema version. `vault_media.bytes` is sealed
// under the photo's own key, which is inside the sealed message. Every other
// column holds `VaultCipher.seal(vaultSealLabel(table, column),
// vaultRowKey(parts), bytes)`.

/// The vault's own bookkeeping: one row (`meta_key = 'vault'`) holding the
/// owner stamp, the schema version and the sealed sentinel that proves the
/// current key opens this file. Stamp and sentinel share the row, so one
/// cannot exist without the other.
@DataClassName('VaultMetaRow')
class VaultMeta extends Table {
  @override
  String get tableName => 'vault_meta';

  TextColumn get metaKey => text()();

  /// Clear: the uid that owns this file.
  TextColumn get ownerUid => text()();

  /// Clear: the schema version the vault was stamped with.
  IntColumn get schemaVersion => integer()();

  /// Sealed: [kVaultSentinel].
  BlobColumn get sentinel => blob()();

  @override
  Set<Column> get primaryKey => {metaKey};
}

/// This device's MLS identity: one row (`slot = 'device'`).
@DataClassName('VaultDeviceRow')
class VaultDevice extends Table {
  @override
  String get tableName => 'vault_device';

  TextColumn get slot => text()();

  /// Sealed.
  BlobColumn get deviceId => blob()();

  /// Sealed.
  BlobColumn get deviceState => blob()();

  @override
  Set<Column> get primaryKey => {slot};
}

/// MLS group state per conversation and generation (schema version 2).
@DataClassName('VaultGroupStateRow')
class VaultGroupStates extends Table {
  @override
  String get tableName => 'vault_group_states';

  TextColumn get conversationId => text()();
  IntColumn get generation => integer()();
  IntColumn get epoch => integer()();

  /// Clear: 1 while the group was created locally and the server has not
  /// accepted it yet.
  IntColumn get provisional => integer().withDefault(const Constant(0))();

  /// Clear: when a provisional group was created (microseconds).
  IntColumn get provisionalCreatedAt => integer().nullable()();

  /// Sealed.
  BlobColumn get state => blob()();

  /// Sealed: an encoded `PendingCommit`; NULL when there is none.
  BlobColumn get pending => blob().nullable()();

  @override
  Set<Column> get primaryKey => {conversationId, generation};
}

/// The marks and the sync record of one conversation (schema version 2).
@DataClassName('VaultConversationRow')
class VaultConversations extends Table {
  @override
  String get tableName => 'vault_conversations';

  TextColumn get conversationId => text()();

  /// Clear: the after-pair mark (both columns, or neither).
  IntColumn get afterGeneration => integer().nullable()();
  IntColumn get afterEpoch => integer().nullable()();

  /// Clear: the join high-water mark (both columns, or neither).
  IntColumn get joinGeneration => integer().nullable()();
  IntColumn get joinEpoch => integer().nullable()();

  /// Sealed: an encoded `ConversationSync`; NULL before the first write.
  BlobColumn get sync => blob().nullable()();

  @override
  Set<Column> get primaryKey => {conversationId};
}

/// The devices pinned in a conversation (schema version 2).
@DataClassName('VaultMemberRow')
class VaultMembers extends Table {
  @override
  String get tableName => 'vault_members';

  TextColumn get conversationId => text()();

  /// Clear: lower-case hex of the device id bytes.
  TextColumn get deviceId => text()();

  /// Clear: one of `MemberSide`.
  TextColumn get side => text()();
  IntColumn get sinceGeneration => integer()();
  IntColumn get sinceEpoch => integer()();

  /// Sealed.
  BlobColumn get signatureKey => blob()();

  @override
  Set<Column> get primaryKey => {conversationId, deviceId};
}

/// Digests of the commits this device sent, per pair (schema version 2).
@DataClassName('VaultSentRow')
class VaultSent extends Table {
  @override
  String get tableName => 'vault_sent';

  TextColumn get conversationId => text()();
  IntColumn get generation => integer()();
  IntColumn get epoch => integer()();

  /// Clear: 64 hex.
  TextColumn get digest => text()();

  @override
  Set<Column> get primaryKey => {conversationId, generation, epoch, digest};
}

/// Version 1 MLS group state, one row per conversation. Never written by
/// version 2 (its rows are copied to `vault_group_states` and left in place,
/// sealed and unread); kept in the schema, in [VaultDatabase.vaultTables] and
/// so covered by the wipe.
@DataClassName('VaultGroupRow')
class VaultGroups extends Table {
  @override
  String get tableName => 'vault_groups';

  TextColumn get conversationId => text()();
  IntColumn get generation => integer()();
  IntColumn get epoch => integer()();

  /// Sealed.
  BlobColumn get state => blob()();

  /// Sealed: one byte, 1 when a commit is pending.
  BlobColumn get pendingCommit => blob()();

  @override
  Set<Column> get primaryKey => {conversationId};
}

/// Decrypted message history. Never trimmed.
@DataClassName('VaultMessageRow')
@TableIndex(
  name: 'vault_messages_by_sort',
  columns: {#conversationId, #sortKey},
)
@TableIndex(name: 'vault_messages_by_expires', columns: {#expiresAt})
@TableIndex.sql(kVaultMessagesByTargetSql)
@TableIndex.sql(kVaultMessagesEditSlotSql)
@TableIndex.sql(kVaultMessagesPendingSql)
@TableIndex.sql(kVaultMessagesPendingUntilSql)
@TableIndex.sql(kVaultMessagesBySearchBlockSql)
@TableIndex.sql(kVaultMessagesUnindexedSql)
class VaultMessages extends Table {
  @override
  String get tableName => 'vault_messages';

  TextColumn get conversationId => text()();
  TextColumn get messageId => text()();

  /// Clear: [vaultSortKey] of the message's creation time and id. The
  /// creation time is read back from it, so it has no column of its own.
  TextColumn get sortKey => text()();

  /// Clear: one of [StoredMessageState].
  TextColumn get state => text()();
  IntColumn get generation => integer()();
  IntColumn get epoch => integer()();

  /// Sealed: one byte, 1 for a message this user sent. Legacy (version 1):
  /// version 2 always writes it equal to [mine].
  BlobColumn get fromSelf => blob()();

  /// Sealed; NULL for a tombstone (never a sealed empty value).
  BlobColumn get content => blob().nullable()();

  /// Clear (version 2): one of `StoredMessageCheck`.
  TextColumn get checkState => text().withDefault(const Constant('ok'))();

  /// Clear (version 2): one of `StoredMessageKind`.
  TextColumn get kind => text().withDefault(const Constant('message'))();

  /// Clear (version 2): 1 for a message from this user's own devices; NULL
  /// for a version 1 row whose sealed [fromSelf] did not authenticate.
  IntColumn get mine => integer().nullable()();

  /// Sealed (version 2): the sender's device id; NULL when not known.
  BlobColumn get senderDeviceId => blob().nullable()();

  /// Clear (version 3): 1 when locally hidden via Delete for Me (content wiped,
  /// tombstone kept so re-sync never resurrects the message).
  IntColumn get deletedForMe => integer().withDefault(const Constant(0))();

  /// Clear (version 3): last edit timestamp in microseconds, or NULL.
  IntColumn get editedAt => integer().nullable()();

  /// Clear (version 3): disappearing-message expiry in microseconds, or NULL.
  IntColumn get expiresAt => integer().nullable()();

  /// Clear (version 3): 0 = sent (server ack), 1 = delivered, 2 = seen.
  IntColumn get deliveryState => integer().withDefault(const Constant(0))();

  /// Clear (version 3): peer-delivered timestamp in microseconds, or NULL.
  IntColumn get deliveredAt => integer().nullable()();

  /// Clear (version 3): peer-seen timestamp in microseconds, or NULL.
  IntColumn get seenAt => integer().nullable()();

  /// Clear (version 3): 0 = regular visible/system row; non-zero = control
  /// message kind (delete, edit, receipt, ttlUpdate, reaction) stored for
  /// idempotency/dedup and excluded from visible thread pagination.
  IntColumn get controlKind => integer().withDefault(const Constant(0))();

  /// Clear (version 4): the message an edit or a delete is about; NULL for
  /// every other row and for a control row written before version 4.
  TextColumn get targetMessageId => text().nullable()();

  /// Clear (version 4): lower-case hex of the device that sent the control
  /// (as `vault_members.device_id`), what a waiting control is counted under.
  TextColumn get controlSender => text().nullable()();

  /// Clear (version 4): one of `StoredControlState`.
  IntColumn get controlState => integer()
      .withDefault(const Constant(0))
      // drift reads the column's own name out of the getter.
      // ignore: recursive_getters
      .check(controlState.isBetweenValues(0, 2))();

  /// Clear (version 4): when a waiting control is dropped (microseconds).
  IntColumn get pendingUntil => integer().nullable()();

  /// Clear (version 4): 1 to [kMaxEditsPerMessage] for an edit that applies
  /// to its target, else NULL. Unique per target, so the database itself
  /// refuses one edit too many.
  IntColumn get editSlot =>
      integer().nullable()
      // ignore: recursive_getters
      .check(editSlot.isBetweenValues(1, 5))();

  /// Sealed (version 4): the content as it was first received, set by the
  /// first edit; NULL while the message was never edited.
  BlobColumn get originalContent => blob().nullable()();

  /// Clear (version 6): the [VaultSearch] block that holds the text; 0 when
  /// there is no text to find; NULL until it is looked at, and again whenever
  /// the content changes ([kVaultSearchTriggersSql]).
  IntColumn get searchBlock => integer().nullable()();

  @override
  Set<Column> get primaryKey => {conversationId, messageId};
}

/// Messages encrypted but not yet accepted by the server.
@DataClassName('VaultOutboxRow')
class VaultOutbox extends Table {
  @override
  String get tableName => 'vault_outbox';

  TextColumn get idempotencyKey => text()();

  /// Clear; NULL for a first message to [recipientUserId].
  TextColumn get conversationId => text().nullable()();

  /// Clear: [vaultSortKey] of the item's creation time and idempotency key.
  TextColumn get sortKey => text()();
  IntColumn get generation => integer()();
  IntColumn get epoch => integer()();

  /// Sealed (utf8); NULL when [conversationId] is set.
  BlobColumn get recipientUserId => blob().nullable()();

  /// Sealed.
  BlobColumn get ciphertext => blob()();

  /// Sealed.
  BlobColumn get reportCommitment => blob()();

  /// Sealed.
  BlobColumn get content => blob()();

  /// Sealed (utf8 decimal).
  BlobColumn get attempts => blob()();

  /// Sealed (utf8); NULL when there was no error.
  BlobColumn get lastError => blob().nullable()();

  /// Clear (version 2): one of `OutboxStage`.
  TextColumn get stage => text().withDefault(const Constant('encrypted'))();

  /// Clear (version 2): the message id the server will give this send.
  TextColumn get expectedMessageId => text().nullable()();

  /// Clear (version 2): stable across re-keying; the first idempotency key.
  TextColumn get localId => text().nullable()();

  /// Sealed (version 2): the serialized `MlsInit`, exact bytes.
  BlobColumn get init => blob().nullable()();

  @override
  Set<Column> get primaryKey => {idempotencyKey};
}

/// Vault-scoped settings.
@DataClassName('VaultSettingRow')
class VaultSettings extends Table {
  @override
  String get tableName => 'vault_settings';

  TextColumn get settingKey => text()();

  /// Sealed.
  BlobColumn get value => blob()();

  @override
  Set<Column> get primaryKey => {settingKey};
}

/// The text of messages for the search on this device (version 6): some hundred
/// messages of one conversation, lower-cased and sealed as one value, so a
/// search opens a few blocks instead of every message.
///
/// A block is only a copy, and never outlives what it copies: the statement
/// that changes or deletes one of its messages deletes the whole block, and the
/// others are put into a new one at the next search.
@DataClassName('VaultSearchRow')
@TableIndex.sql(kVaultSearchByConversationSql)
class VaultSearch extends Table {
  @override
  String get tableName => 'vault_search';

  /// Never given twice: an opened block may still be in memory.
  IntColumn get block => integer().autoIncrement()();
  TextColumn get conversationId => text()();

  /// Sealed, padded to whole KiB.
  BlobColumn get entries => blob()();
}

const String kVaultSearchByConversationSql =
    'CREATE INDEX IF NOT EXISTS vault_search_by_conversation '
    'ON vault_search (conversation_id)';
const String kVaultMessagesBySearchBlockSql =
    'CREATE INDEX IF NOT EXISTS vault_messages_by_search_block '
    'ON vault_messages (search_block) WHERE search_block > 0';

/// What a message has to be to be looked at for the search. The index and the
/// queries say it in the same words, or SQLite does not use the index.
const String kVaultUnindexed =
    'search_block IS NULL AND content IS NOT NULL AND control_kind = 0';
const String kVaultMessagesUnindexedSql =
    'CREATE INDEX IF NOT EXISTS vault_messages_unindexed '
    'ON vault_messages (conversation_id, sort_key) WHERE $kVaultUnindexed';

const String _dropSearchBlock =
    'DELETE FROM vault_search WHERE block = OLD.search_block; '
    'UPDATE vault_messages SET search_block = NULL '
    'WHERE search_block = OLD.search_block AND search_block > 0; ';

/// The version 6 triggers, `IF NOT EXISTS` so the step can run again.
const List<String> kVaultSearchTriggersSql = [
  'CREATE TRIGGER IF NOT EXISTS vault_search_content_changed '
      'AFTER UPDATE OF content ON vault_messages '
      'WHEN OLD.search_block IS NOT NULL BEGIN $_dropSearchBlock'
      'UPDATE vault_messages SET search_block = NULL '
      'WHERE conversation_id = NEW.conversation_id '
      'AND message_id = NEW.message_id; END',
  'CREATE TRIGGER IF NOT EXISTS vault_search_message_gone '
      'AFTER DELETE ON vault_messages WHEN OLD.search_block > 0 '
      'BEGIN ${_dropSearchBlock}END',
];

/// The encrypted files of the messages kept here (version 5), each cut into
/// parts of at most 1 MiB. A file lives as long as the text of its message:
/// [kVaultMediaTriggersSql] deletes it in the statement that takes the content
/// away, whoever runs it, an older app included.
@DataClassName('VaultMediaRow')
@TableIndex.sql(kVaultMediaByMessageSql)
class VaultMedia extends Table {
  @override
  String get tableName => 'vault_media';

  /// Clear: the server's object id; until the upload has one, the local id.
  TextColumn get objectId => text()();
  IntColumn get part => integer()();
  TextColumn get conversationId => text()();

  /// Clear: the message it belongs to; for one on its way the id it will have
  /// (`vault_outbox.expected_message_id`), before that the local id.
  TextColumn get messageId => text()();

  /// Clear: the send it came from; NULL for a downloaded file.
  TextColumn get localId => text().nullable()();

  /// Clear: when it was stored (microseconds); the oldest go first when the
  /// files take too much room.
  IntColumn get storedAt => integer()();

  /// Ciphertext as the server has it. Its key is in the message only.
  BlobColumn get bytes => blob()();

  @override
  Set<Column> get primaryKey => {objectId, part};
}

/// Files on their way to the server whose message is not written yet
/// (version 5). The row goes in the write that puts the message into
/// `vault_outbox`, so after a crash a file is sent once.
@DataClassName('VaultMediaSendRow')
class VaultMediaSends extends Table {
  @override
  String get tableName => 'vault_media_sends';

  TextColumn get localId => text()();
  TextColumn get conversationId => text()();

  /// Clear: [vaultSortKey] of the time it was added and the local id.
  TextColumn get sortKey => text()();

  /// Sealed: what the message will say, the file's key included.
  BlobColumn get content => blob()();

  @override
  Set<Column> get primaryKey => {localId};
}

const String kVaultMediaByMessageSql =
    'CREATE INDEX IF NOT EXISTS vault_media_by_message '
    'ON vault_media (conversation_id, message_id)';

/// The version 5 triggers, `IF NOT EXISTS` so the step can run again.
const List<String> kVaultMediaTriggersSql = [
  'CREATE TRIGGER IF NOT EXISTS vault_media_content_gone '
      'AFTER UPDATE OF content ON vault_messages WHEN NEW.content IS NULL '
      'BEGIN DELETE FROM vault_media WHERE '
      'conversation_id = NEW.conversation_id AND message_id = NEW.message_id; '
      'END',
  'CREATE TRIGGER IF NOT EXISTS vault_media_message_gone '
      'AFTER DELETE ON vault_messages '
      'BEGIN DELETE FROM vault_media WHERE '
      'conversation_id = OLD.conversation_id AND message_id = OLD.message_id; '
      'END',
  // The message of a file is on its way: the file is that message's from here,
  // under the id it gets, and there is nothing left to send twice.
  'CREATE TRIGGER IF NOT EXISTS vault_media_queued '
      'AFTER INSERT ON vault_outbox WHEN NEW.local_id IS NOT NULL '
      'BEGIN UPDATE vault_media SET message_id = NEW.expected_message_id '
      'WHERE local_id = NEW.local_id; '
      'DELETE FROM vault_media_sends WHERE local_id = NEW.local_id; END',
  // A send given up: its file, unless the trigger above just gave it away.
  'CREATE TRIGGER IF NOT EXISTS vault_media_send_gone '
      'AFTER DELETE ON vault_media_sends '
      'BEGIN DELETE FROM vault_media WHERE '
      'local_id = OLD.local_id AND message_id = OLD.local_id; END',
];

/// What is said in a voice message or a video, written down on this device
/// (version 7). It lives as long as the text of its message:
/// [kVaultTranscriptTriggersSql] deletes it in the statement that takes the
/// content away, whoever runs it, an older app included. It can be made again
/// from the sound, so no backup and no history transfer carries it.
@DataClassName('VaultTranscriptRow')
class VaultTranscripts extends Table {
  @override
  String get tableName => 'vault_transcripts';

  TextColumn get conversationId => text()();
  TextColumn get messageId => text()();

  /// Clear: when it was written (microseconds).
  IntColumn get storedAt => integer()();

  /// Sealed: the words, their times and the language.
  BlobColumn get payload => blob()();

  @override
  Set<Column> get primaryKey => {conversationId, messageId};
}

/// The version 7 triggers, `IF NOT EXISTS` so the step can run again.
const List<String> kVaultTranscriptTriggersSql = [
  'CREATE TRIGGER IF NOT EXISTS vault_transcript_content_gone '
      'AFTER UPDATE OF content ON vault_messages WHEN NEW.content IS NULL '
      'BEGIN DELETE FROM vault_transcripts WHERE '
      'conversation_id = NEW.conversation_id AND message_id = NEW.message_id; '
      'END',
  'CREATE TRIGGER IF NOT EXISTS vault_transcript_message_gone '
      'AFTER DELETE ON vault_messages '
      'BEGIN DELETE FROM vault_transcripts WHERE '
      'conversation_id = OLD.conversation_id AND message_id = OLD.message_id; '
      'END',
];

/// An older app that opened the file since knows no transcripts: it marked
/// every voice message as one without text. The search looks at those again.
const String _transcriptsUnseen =
    'UPDATE vault_messages SET search_block = NULL WHERE search_block = 0 '
    'AND EXISTS (SELECT 1 FROM vault_transcripts t '
    'WHERE t.conversation_id = vault_messages.conversation_id '
    'AND t.message_id = vault_messages.message_id)';

/// The version stamped into `vault_meta`: the OLDEST schema whose app may
/// still open this file. An app refuses a file stamped above its own.
///
/// It stays at 3 while the SQL is at [kVaultSqlVersion] 7: versions 4 to 7
/// only add columns, indexes, tables and triggers a version 3 app ignores, so the app can be rolled back
/// without locking anyone out of their messages. What a rolled-back app leaves
/// undone is put right at the next version 4 open (`VaultTx.wipeLeftoverEdits`
/// and `ControlRepair`). Raise it only for a change an older app must not touch.
const int kVaultSchemaVersion = 3;

/// SQLite's `user_version`, which decides whether [VaultDatabase.migration]
/// runs. An older app sets it back to its own when it opens the file, so the
/// later steps run again after every rollback: each part of them must be safe
/// to repeat.
const int kVaultSqlVersion = 7;

/// The version 4 indexes, `IF NOT EXISTS` so the step can run again.
const String kVaultMessagesByTargetSql =
    'CREATE INDEX IF NOT EXISTS vault_messages_by_target '
    'ON vault_messages (conversation_id, target_message_id) '
    'WHERE target_message_id IS NOT NULL';
const String kVaultMessagesEditSlotSql =
    'CREATE UNIQUE INDEX IF NOT EXISTS vault_messages_edit_slot '
    'ON vault_messages (conversation_id, target_message_id, edit_slot) '
    'WHERE edit_slot IS NOT NULL';
const String kVaultMessagesPendingSql =
    'CREATE INDEX IF NOT EXISTS vault_messages_pending '
    'ON vault_messages (conversation_id, control_sender, sort_key) '
    'WHERE control_state = 1';
const String kVaultMessagesPendingUntilSql =
    'CREATE INDEX IF NOT EXISTS vault_messages_pending_until '
    'ON vault_messages (pending_until) WHERE pending_until IS NOT NULL';

/// The fixed primary key of the one `vault_meta` row.
const String kVaultMetaKey = 'vault';

/// The fixed primary key of the one `vault_device` row.
const String kVaultDeviceSlot = 'device';

/// The plaintext sealed into the sentinel.
const String kVaultSentinel = 'dzeroth.vault.sentinel.v1';

/// THE row key formula, the only place it is defined. Each part is written
/// as its length in UTF-16 code units, `:`, then the part, and the results
/// are concatenated: `vaultRowKey(['c1', 'm1']) == '2:c12:m1'`. The length
/// prefix makes the encoding unambiguous for any part content (`|`, `:`
/// and digits included), so no two keys collide. Row keys used:
///
/// - `vault_meta`: `[kVaultMetaKey]`
/// - `vault_device`: `[kVaultDeviceSlot]`
/// - `vault_groups` (legacy, version 1): `[conversationId]`
/// - `vault_group_states`: `[conversationId, '$generation']`
/// - `vault_conversations`: `[conversationId]`
/// - `vault_members`: `[conversationId, deviceIdHex]`
/// - `vault_messages`: `[conversationId, messageId]`
/// - `vault_outbox`: `[idempotencyKey]`
/// - `vault_settings`: `[settingKey]`
/// - `vault_media_sends`: `[localId]`
/// - `vault_search`: `[conversationId, '$block']`
/// - `vault_transcripts`: `[conversationId, messageId]`
///
/// Changing it, or a table's key parts, orphans every sealed value.
String vaultRowKey(List<String> parts) =>
    parts.map((p) => '${p.length}:$p').join();

/// The `table` argument passed to `VaultCipher.seal`/`open` for [column] of
/// [table]: `'$table.$column'`. Binding the column (not only the table)
/// means two sealed values of one row cannot be swapped and still open.
String vaultSealLabel(String table, String column) => '$table.$column';

/// The sort key of a message or outbox item: [createdAtMicros] zero-padded
/// to 20 digits, `|`, then [id]. Sorts by time, then id, as text.
String vaultSortKey(int createdAtMicros, String id) {
  if (createdAtMicros < 0) {
    throw ArgumentError.value(createdAtMicros, 'createdAtMicros', 'negative');
  }
  return '${createdAtMicros.toString().padLeft(20, '0')}|$id';
}

/// The creation time inside a [vaultSortKey], or null when the stored key is damaged (too short,
/// not 20 digits followed by `|`, or out of range).
int? vaultSortKeyMicrosOrNull(String sortKey) {
  if (sortKey.length < 21 || sortKey[20] != '|') return null;
  final digits = sortKey.substring(0, 20);
  if (!RegExp(r'^[0-9]{20}$').hasMatch(digits)) return null;
  final value = int.tryParse(digits);
  return value == null || value < 0 ? null : value;
}

/// The database name of [uid]'s vault: `dzeroth_vault_` and the same 32 hex
/// digits as the uid's [vaultKeyAlias], so one vault file per user and the
/// name does not reveal the uid. On native the file is `<name>.sqlite`.
String vaultDatabaseName(String uid) =>
    vaultDatabaseNameForAlias(vaultKeyAlias(uid));

/// [vaultDatabaseName] from the key [alias] ([ArgumentError] for a value that
/// is not an alias).
String vaultDatabaseNameForAlias(String alias) =>
    'dzeroth_vault_${requireVaultKeyAlias(alias).substring('dzeroth.vault.'.length)}';

/// The encrypted, durable vault database of one user. Only `secure_vault.dart`
/// reads and writes it; this class holds the schema and whole-file helpers.
@DriftDatabase(
  tables: [
    VaultMeta,
    VaultDevice,
    VaultGroups,
    VaultGroupStates,
    VaultConversations,
    VaultMembers,
    VaultSent,
    VaultMessages,
    VaultOutbox,
    VaultSettings,
    VaultMedia,
    VaultMediaSends,
    VaultSearch,
    VaultTranscripts,
  ],
)
class VaultDatabase extends _$VaultDatabase {
  /// On a platform connection from `vault_open.dart` (never in memory).
  VaultDatabase(super.connection);

  /// Test-only: any executor, e.g. `NativeDatabase.memory()`.
  @visibleForTesting
  VaultDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => kVaultSqlVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _addTriggers([
        ...kVaultMediaTriggersSql,
        ...kVaultSearchTriggersSql,
        ...kVaultTranscriptTriggersSql,
      ]);
    },
    onUpgrade: (m, from, to) async {
      // Additive SQL only: steps ADD tables and columns (never rename, drop
      // or rewrite: sealed values are bound to table, column and row key
      // names), run when drift opens the file, before the sentinel is
      // checked, and change no existing row, so a file whose key is lost
      // keeps every sealed byte. The part that needs the key (re-sealing)
      // is `_migrateSealedV1` in secure_vault.dart. Drift does not run this
      // in one transaction and sets `user_version` only afterwards, so every
      // step is safe to run again after a crash halfway.
      if (from < 2) {
        await m.createTable(vaultGroupStates);
        await m.createTable(vaultConversations);
        await m.createTable(vaultMembers);
        await m.createTable(vaultSent);
        await _addColumn(m, vaultMessages, vaultMessages.checkState);
        await _addColumn(m, vaultMessages, vaultMessages.kind);
        await _addColumn(m, vaultMessages, vaultMessages.mine);
        await _addColumn(m, vaultMessages, vaultMessages.senderDeviceId);
        await _addColumn(m, vaultOutbox, vaultOutbox.stage);
        await _addColumn(m, vaultOutbox, vaultOutbox.expectedMessageId);
        await _addColumn(m, vaultOutbox, vaultOutbox.localId);
        await _addColumn(m, vaultOutbox, vaultOutbox.init);
      }
      if (from < 3) {
        await _addColumn(m, vaultMessages, vaultMessages.deletedForMe);
        await _addColumn(m, vaultMessages, vaultMessages.editedAt);
        await _addColumn(m, vaultMessages, vaultMessages.expiresAt);
        await _addColumn(m, vaultMessages, vaultMessages.deliveryState);
        await _addColumn(m, vaultMessages, vaultMessages.deliveredAt);
        await _addColumn(m, vaultMessages, vaultMessages.seenAt);
        await _addColumn(m, vaultMessages, vaultMessages.controlKind);
        await customStatement(
          'CREATE INDEX IF NOT EXISTS vault_messages_by_expires '
          'ON vault_messages (expires_at)',
        );
      }
      if (from < 4) {
        // Also runs on a file that is already at 4 but was opened by a
        // version 3 app since ([kVaultSqlVersion]).
        await _addColumn(m, vaultMessages, vaultMessages.targetMessageId);
        await _addColumn(m, vaultMessages, vaultMessages.controlSender);
        await _addColumn(m, vaultMessages, vaultMessages.controlState);
        await _addColumn(m, vaultMessages, vaultMessages.pendingUntil);
        await _addColumn(m, vaultMessages, vaultMessages.editSlot);
        await _addColumn(m, vaultMessages, vaultMessages.originalContent);
        for (final sql in const [
          kVaultMessagesByTargetSql,
          kVaultMessagesEditSlotSql,
          kVaultMessagesPendingSql,
          kVaultMessagesPendingUntilSql,
        ]) {
          await customStatement(sql);
        }
      }
      if (from < 5) {
        await m.createTable(vaultMedia);
        await m.createTable(vaultMediaSends);
        await customStatement(kVaultMediaByMessageSql);
        await _addTriggers(kVaultMediaTriggersSql);
      }
      if (from < 6) {
        await _addColumn(m, vaultMessages, vaultMessages.searchBlock);
        await m.createTable(vaultSearch);
        await customStatement(kVaultSearchByConversationSql);
        await customStatement(kVaultMessagesBySearchBlockSql);
        await customStatement(kVaultMessagesUnindexedSql);
        await _addTriggers(kVaultSearchTriggersSql);
      }
      if (from < 7) {
        await m.createTable(vaultTranscripts);
        await _addTriggers(kVaultTranscriptTriggersSql);
        await customStatement(_transcriptsUnseen);
      }
    },
    // Deleted rows are overwritten with zeros instead of lingering in free
    // pages (on Android it is also set by the connection's setup callback,
    // before the schema is created). Per connection, so set on every open.
    beforeOpen: (_) => customStatement('PRAGMA secure_delete = ON'),
  );

  Future<void> _addTriggers(List<String> triggers) async {
    for (final sql in triggers) {
      await customStatement(sql);
    }
  }

  /// `ALTER TABLE ... ADD COLUMN`, unless [column] is already there (a
  /// previous attempt added it and stopped before `user_version` moved).
  Future<void> _addColumn(
    Migrator m,
    TableInfo<Table, Object?> table,
    GeneratedColumn<Object> column,
  ) async {
    final info = await customSelect(
      'PRAGMA table_info(${table.actualTableName})',
    ).get();
    if (info.any((row) => row.read<String>('name') == column.$name)) return;
    await m.addColumn(table, column);
  }

  /// Rebuilds the file without free pages. Must run outside a transaction.
  Future<void> vacuum() => customStatement('VACUUM');

  /// The main database file path as sqlite reports it; empty or null for a
  /// database with no file (in memory, or a web storage).
  Future<String?> mainFilePath() async {
    final rows = await customSelect('PRAGMA database_list').get();
    for (final row in rows) {
      if (row.data['name'] == 'main') return row.data['file'] as String?;
    }
    return null;
  }

  /// Every vault table, the legacy `vault_groups` included (there are no
  /// foreign keys, so any order deletes).
  List<TableInfo<Table, Object?>> get vaultTables => [
    vaultMessages,
    vaultOutbox,
    vaultGroups,
    vaultGroupStates,
    vaultConversations,
    vaultMembers,
    vaultSent,
    vaultDevice,
    vaultSettings,
    vaultMedia,
    vaultMediaSends,
    vaultSearch,
    vaultTranscripts,
    vaultMeta,
  ];

  /// Deletes every row of every table in one transaction. Needs no key, so
  /// it works when the cipher is lost or unavailable. Follow with [vacuum].
  ///
  /// [halt] is asked INSIDE the transaction, after the (lazy) connection has
  /// opened, immediately before each table's delete: true throws
  /// [StateError] and the transaction rolls back, so a wipe its caller has
  /// abandoned deletes nothing even when it was stalled in the open.
  Future<void> deleteAllRows({bool Function()? halt}) => transaction(() async {
    for (final table in vaultTables) {
      if (halt?.call() ?? false) throw StateError('vault wipe stopped');
      await delete(table).go();
    }
  });

  /// Closes without throwing and without waiting more than 5 s: a failed or
  /// hung open can throw again, or never finish, on close.
  Future<void> closeQuietly() async {
    try {
      await close().timeout(const Duration(seconds: 5));
    } catch (_) {
      // Dropped either way.
    }
  }

  /// Whether any table other than `vault_meta` holds a row.
  Future<bool> hasDataRows() async {
    for (final table in vaultTables) {
      if (table == vaultMeta) continue;
      final row = await customSelect(
        'SELECT 1 FROM ${table.actualTableName} LIMIT 1',
        readsFrom: {table},
      ).getSingleOrNull();
      if (row != null) return true;
    }
    return false;
  }
}
