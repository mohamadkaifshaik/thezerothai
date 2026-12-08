part of 'secure_vault.dart';

VaultStatus _statusFor(Object error) => switch (error) {
  VaultOpenException(:final status) => status,
  VaultRowException() => VaultStatus.keyLost,
  VaultKeyException(failure: VaultKeyFailure.keyLost) => VaultStatus.keyLost,
  // Key store, storage, worker, timeout or anything unexpected: fail closed
  // without touching the file.
  _ => VaultStatus.unavailable,
};

final _sentinelLabel = vaultSealLabel('vault_meta', 'sentinel');
final _sentinelRowKey = vaultRowKey([kVaultMetaKey]);

/// True when this claim created the vault (wrote the stamp and sentinel).
/// With [create] false it never creates one: no `vault_meta` row and no
/// rows is [VaultStatus.unavailable], before anything is sealed or written.
Future<bool> _claim(
  VaultDatabase db,
  String uid,
  VaultCipher cipher,
  bool create,
) async {
  // The first query opens the file (and, on the web, checks the storage).
  final meta = await (db.select(
    db.vaultMeta,
  )..where((t) => t.metaKey.equals(kVaultMetaKey))).getSingleOrNull();

  if (meta != null) {
    if (meta.schemaVersion > kVaultSchemaVersion) {
      // Written by a newer build (an app downgrade): leave it as it is.
      throw const VaultOpenException(VaultStatus.unavailable);
    }
    // Whatever the owner stamp says, only this user's key decides: a
    // sentinel that does not open is keyLost and nothing is touched.
    final opened = await cipher.open(
      _sentinelLabel,
      _sentinelRowKey,
      meta.sentinel,
    );
    if (utf8.decode(opened, allowMalformed: true) != kVaultSentinel) {
      throw const VaultOpenException(VaultStatus.keyLost);
    }
    if (meta.ownerUid != uid) {
      // The key opens it, so it is this user's vault with a damaged stamp.
      await db.transaction(() async {
        await (db.update(db.vaultMeta)
              ..where((t) => t.metaKey.equals(kVaultMetaKey)))
            .write(VaultMetaCompanion(ownerUid: Value(uid)));
      });
    }
    if (meta.schemaVersion < 2) {
      // The key opened the sentinel: the sealed part of the v1 -> v2 step.
      await _migrateSealedV1(db, uid, cipher);
    }
    if (meta.schemaVersion < kVaultSchemaVersion) {
      // v2 -> v3 is purely additive clear columns; stamp once opened.
      await db.transaction(() async {
        await (db.update(db.vaultMeta)
              ..where((t) => t.metaKey.equals(kVaultMetaKey)))
            .write(const VaultMetaCompanion(
              schemaVersion: Value(kVaultSchemaVersion),
            ));
      });
    }
    return false;
  }

  if (await db.hasDataRows()) {
    // Rows without a stamp and sentinel: inconsistent, treated as loss.
    throw const VaultOpenException(VaultStatus.keyLost);
  }

  // No vault here and the caller may not start one (the flag is not on):
  // nothing is sealed, stamped or written.
  if (!create) throw const VaultOpenException(VaultStatus.unavailable);

  final sentinel = await cipher.seal(
    _sentinelLabel,
    _sentinelRowKey,
    Uint8List.fromList(utf8.encode(kVaultSentinel)),
  );
  await db.transaction(() async {
    if (await db.hasDataRows()) {
      throw const VaultOpenException(VaultStatus.keyLost);
    }
    // A plain insert: it fails rather than replace a sentinel that appeared
    // meanwhile (which may be sealed under a key now lost).
    await db
        .into(db.vaultMeta)
        .insert(
          VaultMetaCompanion.insert(
            metaKey: kVaultMetaKey,
            ownerUid: uid,
            schemaVersion: kVaultSchemaVersion,
            sentinel: sentinel,
          ),
          mode: InsertMode.insert,
        );
  });
  return true;
}

/// The sealed part of the schema v1 -> v2 migration (the additive SQL ran
/// when drift opened the file). Called from the open path only after the
/// sentinel opened and only while the `vault_meta` stamp is below 2. ONE
/// transaction that ends by stamping `schema_version = 2`: it either applies
/// completely or not at all.
///
/// It never deletes a row. A row that does not authenticate
/// ([VaultRowException]) is left exactly as it is and skipped (the stamp
/// still moves); a [VaultRowException] never leaves this function, because
/// the open maps it to key loss. A cipher that cannot run
/// ([VaultKeyException]) propagates: the transaction rolls back, the stamp
/// stays 1 and the open reports unavailable.
///
/// - Each `vault_groups` row that opens is copied to `vault_group_states`
///   (same pair, `state` re-sealed under the new label and row key, no
///   pending commit, not provisional). The v1 row stays, sealed and unread.
/// - Each `vault_messages` row with `mine` NULL gets `mine` from its sealed
///   `from_self`.
/// - Each `vault_outbox` row gets `local_id` = its idempotency key and the
///   K3 `expected_message_id`.
Future<void> _migrateSealedV1(
  VaultDatabase db,
  String uid,
  VaultCipher cipher,
) => db.transaction(() async {
  // (a) groups.
  for (final row in await db.select(db.vaultGroups).get()) {
    final Uint8List state;
    try {
      state = await cipher.open(
        vaultSealLabel(_tGroups, 'state'),
        vaultRowKey([row.conversationId]),
        row.state,
      );
    } on VaultRowException {
      continue;
    }
    final resealed = await cipher.seal(
      vaultSealLabel(_tGroupStates, 'state'),
      vaultRowKey([row.conversationId, '${row.generation}']),
      state,
    );
    await db
        .into(db.vaultGroupStates)
        .insert(
          VaultGroupStatesCompanion.insert(
            conversationId: row.conversationId,
            generation: row.generation,
            epoch: row.epoch,
            state: resealed,
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  // (b) messages: only the columns the step needs are read.
  final messages = await db
      .customSelect(
        'SELECT conversation_id, message_id, from_self FROM vault_messages '
        'WHERE mine IS NULL',
        readsFrom: {db.vaultMessages},
      )
      .get();
  for (final row in messages) {
    final conversationId = row.read<String>('conversation_id');
    final messageId = row.read<String>('message_id');
    final Uint8List flag;
    try {
      flag = await cipher.open(
        vaultSealLabel(_tMessages, 'from_self'),
        vaultRowKey([conversationId, messageId]),
        row.read<Uint8List>('from_self'),
      );
    } on VaultRowException {
      continue;
    }
    await db.customUpdate(
      'UPDATE vault_messages SET mine = ? '
      'WHERE conversation_id = ? AND message_id = ? AND mine IS NULL',
      variables: [
        Variable.withInt(_readFlag(flag) ? 1 : 0),
        Variable.withString(conversationId),
        Variable.withString(messageId),
      ],
      updates: {db.vaultMessages},
    );
  }

  // (c) outbox: both ids are clear values derived from the clear idempotency
  // key, so EVERY row gets them (no sealed value is opened or changed, an
  // unreadable row included).
  for (final row in await db.select(db.vaultOutbox).get()) {
    if (row.localId != null && row.expectedMessageId != null) continue;
    await (db.update(
      db.vaultOutbox,
    )..where((t) => t.idempotencyKey.equals(row.idempotencyKey))).write(
      VaultOutboxCompanion(
        localId: Value(row.localId ?? row.idempotencyKey),
        expectedMessageId: Value(
          row.expectedMessageId ?? expectedMessageId(uid, row.idempotencyKey),
        ),
      ),
    );
  }

  // The stamp, in the same transaction.
  await (db.update(db.vaultMeta)..where((t) => t.metaKey.equals(kVaultMetaKey)))
      .write(const VaultMetaCompanion(schemaVersion: Value(2)));
});

/// The zone value that marks code running inside a vault transaction body.
const Symbol _txZoneKey = #dzerothVaultTransaction;

const String _tDevice = 'vault_device';
const String _tGroups = 'vault_groups';
const String _tGroupStates = 'vault_group_states';
const String _tConversations = 'vault_conversations';
const String _tMembers = 'vault_members';
const String _tMessages = 'vault_messages';
const String _tOutbox = 'vault_outbox';
const String _tSettings = 'vault_settings';

Uint8List _flag(bool value) => Uint8List.fromList([value ? 1 : 0]);
bool _readFlag(Uint8List bytes) => bytes.length == 1 && bytes[0] == 1;
Uint8List _text(String value) => Uint8List.fromList(utf8.encode(value));

/// [ArgumentError] unless [p] is within the wire limits: commit 1-16384
/// bytes; a welcome 1-65536 bytes with 1-10 device ids, and no device ids
/// without a welcome; `builtOn` within the pair range (the decoder refuses
/// anything else).
void _requirePendingLimits(PendingCommit p) {
  _requirePair(p.builtOn);
  final welcome = p.welcome;
  final ok =
      p.commit.isNotEmpty &&
      p.commit.length <= 16384 &&
      (welcome == null
          ? p.welcomeDeviceIds.isEmpty
          : welcome.isNotEmpty &&
                welcome.length <= 65536 &&
                p.welcomeDeviceIds.isNotEmpty &&
                p.welcomeDeviceIds.length <= 10);
  if (!ok) throw ArgumentError('A pending commit is outside its limits.');
}

bool _inPairRange(int v) => v >= 0 && v <= kMaxPairComponent;

/// [ArgumentError] unless every integer of [sync] is one its decoder accepts
/// (0..2^53 - 1), so a caller bug cannot store a record that never reads
/// back.
void _requireSync(ConversationSync sync) {
  for (final v in [
    sync.firstSawGeneration,
    sync.firstSawGenerationAtMicros,
    sync.lastSelfUpdateAtMicros,
    sync.clearedAtMicros,
    sync.localClearedAtMicros,
    sync.commitCallsToday,
  ]) {
    if (v != null && !_inPairRange(v)) {
      throw ArgumentError('A sync value is out of range.');
    }
  }
  for (final p in sync.completedEpochs) {
    _requirePair(p);
  }
}

/// [ArgumentError] unless both components are within 0..2^53 - 1 (the asserts
/// of [MlsPair] are off in release builds, and the web cannot hold more).
void _requirePair(MlsPair pair) =>
    _requireComponents(pair.generation, pair.epoch);

/// [_requirePair] for two numbers that are not a pair yet (building an
/// [MlsPair] out of range would fail its assert in debug builds).
void _requireComponents(int generation, int epoch) {
  if (!_inPairRange(generation) || !_inPairRange(epoch)) {
    throw ArgumentError('A generation or epoch is out of range.');
  }
}

/// A pair read from two clear columns; [VaultCorruptException] for a value
/// out of range.
MlsPair _pairOf(int generation, int epoch, String table) {
  if (!_inPairRange(generation) || !_inPairRange(epoch)) {
    throw VaultCorruptException(table);
  }
  return MlsPair(generation, epoch);
}

/// A mark read from its two nullable columns: both set, or neither.
MlsPair? _markOf(int? generation, int? epoch) {
  if (generation == null && epoch == null) return null;
  if (generation == null || epoch == null) {
    throw const VaultCorruptException(_tConversations);
  }
  return _pairOf(generation, epoch, _tConversations);
}

final RegExp _hexPattern = RegExp(r'^(?:[0-9a-f]{2})*$');
final RegExp _digestPattern = RegExp(r'^[0-9a-f]{64}$');

Uint8List _deviceIdFromHex(String hex) {
  if (!_hexPattern.hasMatch(hex)) throw const VaultCorruptException(_tMembers);
  return Uint8List.fromList([
    for (var i = 0; i < hex.length; i += 2)
      int.parse(hex.substring(i, i + 2), radix: 16),
  ]);
}

String _readText(Uint8List bytes) => utf8.decode(bytes, allowMalformed: true);

