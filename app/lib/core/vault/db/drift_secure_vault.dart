part of '../secure_vault.dart';

class _DriftSecureVault implements SecureVault {
  _DriftSecureVault(
    this._db,
    this.uid,
    this._cipher,
    this._registeredAs, {
    required this.storageName,
    required this.createdThisOpen,
  });

  @override
  final String storageName;

  @override
  final bool createdThisOpen;

  final VaultDatabase _db;
  final VaultCipher _cipher;
  String? _registeredAs;
  bool _closed = false;

  /// Releases the registry entry (once). Called only after the connection
  /// has finished closing, so `wipeVaultFile` started without awaiting
  /// [close] or [wipe] still sees the vault as open and refuses.
  void _releaseRegistration() {
    final name = _registeredAs;
    _registeredAs = null;
    if (name != null) _releaseVaultName(name);
  }

  bool _wiping = false;

  @override
  final String uid;

  void _checkOpen() {
    if (_closed) throw StateError('The vault is closed.');
    if (_wiping) throw StateError('The vault is being wiped.');
  }

  Future<Uint8List> _seal(
    String table,
    String column,
    List<String> key,
    Uint8List value,
  ) => _cipher.seal(vaultSealLabel(table, column), vaultRowKey(key), value);

  Future<Uint8List> _open(
    String table,
    String column,
    List<String> key,
    Uint8List value,
  ) => _cipher.open(vaultSealLabel(table, column), vaultRowKey(key), value);

  /// Opens a value of a table whose rows are not recoverable one by one: a
  /// row that does not authenticate is [VaultCorruptException]. A cipher
  /// that cannot run ([VaultKeyException]) propagates as it is.
  Future<Uint8List> _openOrCorrupt(
    String table,
    String column,
    List<String> key,
    Uint8List value,
  ) async {
    try {
      return await _open(table, column, key, value);
    } on VaultRowException {
      throw VaultCorruptException(table);
    }
  }

  @override
  Future<T> transaction<T>(Future<T> Function(VaultTx tx) body) async {
    _checkOpen();
    if (Zone.current[_txZoneKey] != null) {
      throw StateError('Vault transactions do not nest.');
    }
    final tx = _DriftVaultTx(this);
    try {
      return await _db.transaction(
        () => runZoned(() => body(tx), zoneValues: {_txZoneKey: tx}),
      );
    } finally {
      tx._ended = true;
    }
  }

  @override
  Future<Uint8List?> deviceId() async {
    _checkOpen();
    final row = await _deviceRow();
    if (row == null) return null;
    return _openOrCorrupt(_tDevice, 'device_id', [
      kVaultDeviceSlot,
    ], row.deviceId);
  }

  @override
  Future<Uint8List?> deviceState() async {
    _checkOpen();
    final row = await _deviceRow();
    if (row == null) return null;
    return _openOrCorrupt(_tDevice, 'device_state', [
      kVaultDeviceSlot,
    ], row.deviceState);
  }

  Future<VaultDeviceRow?> _deviceRow() => (_db.select(
    _db.vaultDevice,
  )..where((t) => t.slot.equals(kVaultDeviceSlot))).getSingleOrNull();

  @override
  Future<GroupRecord?> group(String conversationId, int generation) async {
    _checkOpen();
    final row = await _groupRow(conversationId, generation);
    return row == null ? null : _groupRecord(row);
  }

  Future<VaultGroupStateRow?> _groupRow(
    String conversationId,
    int generation,
  ) =>
      (_db.select(_db.vaultGroupStates)..where(
            (t) =>
                t.conversationId.equals(conversationId) &
                t.generation.equals(generation),
          ))
          .getSingleOrNull();

  Future<GroupRecord> _groupRecord(VaultGroupStateRow row) async {
    final key = [row.conversationId, '${row.generation}'];
    final state = await _openOrCorrupt(_tGroupStates, 'state', key, row.state);
    final sealedPending = row.pending;
    final pending = sealedPending == null
        ? null
        : PendingCommit.decode(
            await _openOrCorrupt(_tGroupStates, 'pending', key, sealedPending),
          );
    return GroupRecord(
      conversationId: row.conversationId,
      generation: row.generation,
      epoch: row.epoch,
      state: state,
      pending: pending,
      provisional: row.provisional == 1,
      provisionalCreatedAtMicros: row.provisionalCreatedAt,
    );
  }

  @override
  Future<List<GroupRecord>> groups(String conversationId) async {
    _checkOpen();
    final rows =
        await (_db.select(_db.vaultGroupStates)
              ..where((t) => t.conversationId.equals(conversationId))
              ..orderBy([(t) => OrderingTerm.asc(t.generation)]))
            .get();
    return [for (final row in rows) await _groupRecord(row)];
  }

  @override
  Future<List<String>> groupConversationIds() async {
    _checkOpen();
    final rows = await _db
        .customSelect(
          'SELECT DISTINCT conversation_id FROM vault_group_states '
          "WHERE conversation_id NOT LIKE 'grp:%' "
          'ORDER BY conversation_id',
          readsFrom: {_db.vaultGroupStates},
        )
        .get();
    return [for (final row in rows) row.read<String>('conversation_id')];
  }

  @override
  Future<ConversationRecord?> conversation(String conversationId) async {
    _checkOpen();
    final row = await _conversationRow(conversationId);
    if (row == null) return null;
    final sealed = row.sync;
    return ConversationRecord(
      conversationId: row.conversationId,
      afterPair: _markOf(row.afterGeneration, row.afterEpoch),
      joinHighWater: _markOf(row.joinGeneration, row.joinEpoch),
      sync: sealed == null
          ? const ConversationSync()
          : ConversationSync.decode(
              await _openOrCorrupt(_tConversations, 'sync', [
                conversationId,
              ], sealed),
            ),
    );
  }

  Future<VaultConversationRow?> _conversationRow(String conversationId) =>
      (_db.select(_db.vaultConversations)
            ..where((t) => t.conversationId.equals(conversationId)))
          .getSingleOrNull();

  @override
  Future<List<MemberRecord>> members(String conversationId) async {
    _checkOpen();
    final rows =
        await (_db.select(_db.vaultMembers)
              ..where((t) => t.conversationId.equals(conversationId))
              ..orderBy([(t) => OrderingTerm.asc(t.deviceId)]))
            .get();
    return [
      for (final row in rows)
        MemberRecord(
          conversationId: row.conversationId,
          deviceId: _deviceIdFromHex(row.deviceId),
          signatureKey: await _openOrCorrupt(_tMembers, 'signature_key', [
            row.conversationId,
            row.deviceId,
          ], row.signatureKey),
          side: row.side,
          since: _pairOf(row.sinceGeneration, row.sinceEpoch, _tMembers),
        ),
    ];
  }

  @override
  Future<bool> hasOutboxExpecting(String expectedMessageId) async {
    _checkOpen();
    final row = await _db
        .customSelect(
          'SELECT 1 FROM vault_outbox WHERE expected_message_id = ? LIMIT 1',
          variables: [Variable.withString(expectedMessageId)],
          readsFrom: {_db.vaultOutbox},
        )
        .getSingleOrNull();
    return row != null;
  }

  @override
  Future<bool> hasSent(
    String conversationId,
    MlsPair pair,
    String digestHex,
  ) async {
    _checkOpen();
    _requirePair(pair);
    final row = await _db
        .customSelect(
          'SELECT 1 FROM vault_sent WHERE conversation_id = ? '
          'AND generation = ? AND epoch = ? AND digest = ?',
          variables: [
            Variable.withString(conversationId),
            Variable.withInt(pair.generation),
            Variable.withInt(pair.epoch),
            Variable.withString(digestHex),
          ],
          readsFrom: {_db.vaultSent},
        )
        .getSingleOrNull();
    return row != null;
  }

  @override
  Future<List<StoredMessage>> messages(
    String conversationId, {
    int limit = 50,
    String? beforeSortKey,
    bool includeControl = false,
    bool includeDeletedForMe = false,
    int? onlyControlKind,
    String? onlyKind,
    MessageRowCache? cache,
  }) async {
    _checkOpen();
    if (limit < 1) throw ArgumentError.value(limit, 'limit', 'must be >= 1');
    final query = _db.select(_db.vaultMessages)
      ..where((t) {
        Expression<bool> pred = t.conversationId.equals(conversationId);
        if (beforeSortKey != null) {
          pred = pred & t.sortKey.isSmallerThanValue(beforeSortKey);
        }
        if (onlyControlKind != null) {
          pred = pred & t.controlKind.equals(onlyControlKind);
        } else if (!includeControl) {
          pred = pred & t.controlKind.equals(StoredMessageControlKind.none);
        }
        if (!includeDeletedForMe) {
          pred = pred & t.deletedForMe.equals(0);
        }
        if (onlyKind != null) pred = pred & t.kind.equals(onlyKind);
        return pred;
      })
      ..orderBy([(t) => OrderingTerm.desc(t.sortKey)])
      ..limit(limit);
    return _messages(await query.get(), cache);
  }

  @override
  Future<List<StoredMessage>> messagesById(
    String conversationId,
    Iterable<String> messageIds, {
    Set<int>? controlKinds,
    MessageRowCache? cache,
  }) async {
    _checkOpen();
    final ids = {...messageIds}.toList();
    final out = <StoredMessage>[];
    for (var from = 0; from < ids.length; from += 500) {
      final some = ids.skip(from).take(500);
      final rows =
          await (_db.select(_db.vaultMessages)..where(
                (t) =>
                    t.conversationId.equals(conversationId) &
                    t.messageId.isIn(some) &
                    (controlKinds == null
                        ? const Constant(true)
                        : t.controlKind.isIn(controlKinds)),
              ))
              .get();
      out.addAll(await _messages(rows, cache));
    }
    return out;
  }

  Future<List<StoredMessage>> _messages(
    List<VaultMessageRow> rows,
    MessageRowCache? cache,
  ) => Future.wait([
    for (final row in rows)
      if (cache?._of(row) case final known?)
        Future.value(known)
      else
        _message(row).then((m) {
          cache?._put(row, m);
          return m;
        }),
  ]);

  @override
  Future<List<String>> messageConversations() async {
    _checkOpen();
    final rows = await _db
        .customSelect(
          'SELECT DISTINCT conversation_id FROM vault_messages '
          'ORDER BY conversation_id',
          readsFrom: {_db.vaultMessages},
        )
        .get();
    return [for (final r in rows) r.read<String>('conversation_id')];
  }

  @override
  Future<List<String>> conversationsToIndex() async {
    _checkOpen();
    final rows = await _db
        .customSelect(
          'SELECT DISTINCT conversation_id FROM vault_messages '
          'WHERE $kVaultUnindexed',
          readsFrom: {_db.vaultMessages},
        )
        .get();
    return [for (final r in rows) r.read<String>('conversation_id')];
  }

  @override
  Future<List<int>> searchBlocks(String conversationId) async {
    _checkOpen();
    final rows = await _db
        .customSelect(
          'SELECT block FROM vault_search WHERE conversation_id = ?',
          variables: [Variable.withString(conversationId)],
          readsFrom: {_db.vaultSearch},
        )
        .get();
    return [for (final r in rows) r.read<int>('block')];
  }

  @override
  Future<List<SearchEntry>> searchBlock(
    String conversationId,
    int block,
  ) async {
    _checkOpen();
    final row = await (_db.select(
      _db.vaultSearch,
    )..where((t) => t.block.equals(block))).getSingleOrNull();
    if (row == null || row.conversationId != conversationId) return const [];
    try {
      final entries = jsonDecode(
        utf8.decode(
          await _openOrCorrupt(_tSearch, 'entries', [
            conversationId,
            '$block',
          ], row.entries),
        ),
      );
      return [
        for (final e in entries as List)
          if (e case [final String id, final num at, final String text])
            SearchEntry(id, at.toInt(), text),
      ];
    } on VaultCorruptException {
      return const [];
    } on FormatException {
      return const [];
    }
  }

  @override
  Future<Map<String, Uint8List>> transcripts(
    String conversationId,
    Iterable<String> messageIds,
  ) async {
    _checkOpen();
    final ids = {...messageIds}.toList();
    final out = <String, Uint8List>{};
    for (var from = 0; from < ids.length; from += 500) {
      final rows =
          await (_db.select(_db.vaultTranscripts)..where(
                (t) =>
                    t.conversationId.equals(conversationId) &
                    t.messageId.isIn(ids.skip(from).take(500)),
              ))
              .get();
      for (final row in rows) {
        try {
          out[row.messageId] = await _openOrCorrupt(_tTranscripts, 'payload', [
            conversationId,
            row.messageId,
          ], row.payload);
        } on VaultCorruptException {
          // It can be written down again.
        }
      }
    }
    return out;
  }

  @override
  Future<Uint8List?> mediaPart(String objectId, int part) async {
    _checkOpen();
    final row =
        await (_db.select(_db.vaultMedia)
              ..where((t) => t.objectId.equals(objectId) & t.part.equals(part)))
            .getSingleOrNull();
    return row?.bytes;
  }

  @override
  Future<List<StoredMediaSend>> mediaSends() async {
    _checkOpen();
    final rows = await (_db.select(
      _db.vaultMediaSends,
    )..orderBy([(t) => OrderingTerm.asc(t.sortKey)])).get();
    final out = <StoredMediaSend>[];
    for (final row in rows) {
      try {
        out.add(
          StoredMediaSend(
            localId: row.localId,
            conversationId: row.conversationId,
            createdAtMicros: vaultSortKeyMicrosOrNull(row.sortKey) ?? 0,
            content: await _openOrCorrupt(_tMediaSends, 'content', [
              row.localId,
            ], row.content),
          ),
        );
      } on VaultCorruptException {
        continue;
      }
    }
    return out;
  }

  @override
  Future<List<({String conversationId, String messageId})>> expiredMessages(
    int nowMicros, {
    int limit = 100,
  }) async {
    _checkOpen();
    if (limit < 1) throw ArgumentError.value(limit, 'limit', 'must be >= 1');
    final rows = await _db
        .customSelect(
          'SELECT conversation_id, message_id FROM vault_messages '
          'WHERE expires_at IS NOT NULL AND expires_at <= ? '
          'ORDER BY expires_at ASC LIMIT ?',
          variables: [Variable.withInt(nowMicros), Variable.withInt(limit)],
          readsFrom: {_db.vaultMessages},
        )
        .get();
    return [
      for (final r in rows)
        (
          conversationId: r.read<String>('conversation_id'),
          messageId: r.read<String>('message_id'),
        ),
    ];
  }

  @override
  Future<int?> nextExpirationMicros() async {
    _checkOpen();
    final row = await _db
        .customSelect(
          'SELECT MIN(t) AS next_exp FROM ('
          'SELECT MIN(expires_at) AS t FROM vault_messages '
          'WHERE expires_at IS NOT NULL UNION ALL '
          'SELECT MIN(pending_until) FROM vault_messages '
          'WHERE pending_until IS NOT NULL)',
          readsFrom: {_db.vaultMessages},
        )
        .getSingleOrNull();
    return row?.readNullable<int>('next_exp');
  }

  @override
  Future<List<({String conversationId, String messageId})>> expiredWaiting(
    int nowMicros, {
    int limit = 100,
  }) async {
    _checkOpen();
    final rows = await _db
        .customSelect(
          'SELECT conversation_id, message_id FROM vault_messages '
          'WHERE pending_until IS NOT NULL AND pending_until <= ? '
          'ORDER BY pending_until ASC LIMIT ?',
          variables: [Variable.withInt(nowMicros), Variable.withInt(limit)],
          readsFrom: {_db.vaultMessages},
        )
        .get();
    return [
      for (final r in rows)
        (
          conversationId: r.read<String>('conversation_id'),
          messageId: r.read<String>('message_id'),
        ),
    ];
  }

  @override
  Future<List<StoredMessage>> controlsOf(
    String conversationId,
    String targetMessageId, {
    required int state,
  }) async {
    _checkOpen();
    final rows =
        await (_db.select(_db.vaultMessages)
              ..where(
                (t) =>
                    t.conversationId.equals(conversationId) &
                    t.targetMessageId.equals(targetMessageId) &
                    t.controlState.equals(state),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.sortKey)]))
            .get();
    return Future.wait(rows.map(_message));
  }

  @override
  Future<List<StoredMessage>> unlinkedControls({int limit = 100}) async {
    _checkOpen();
    final rows =
        await (_db.select(_db.vaultMessages)
              ..where(
                (t) =>
                    t.controlKind.isIn(const [
                      StoredMessageControlKind.delete,
                      StoredMessageControlKind.edit,
                    ]) &
                    t.targetMessageId.isNull() &
                    t.content.isNotNull(),
              )
              ..orderBy([(t) => OrderingTerm.asc(t.sortKey)])
              ..limit(limit))
            .get();
    return Future.wait(rows.map(_message));
  }

  @override
  Future<List<({String conversationId, String messageId})>>
  waitingWithTarget() async {
    _checkOpen();
    final rows = await _db
        .customSelect(
          'SELECT DISTINCT c.conversation_id AS conversation_id, '
          'c.target_message_id AS message_id FROM vault_messages c '
          'JOIN vault_messages t ON t.conversation_id = c.conversation_id '
          'AND t.message_id = c.target_message_id '
          'WHERE c.control_state = 1 AND c.target_message_id IS NOT NULL',
          readsFrom: {_db.vaultMessages},
        )
        .get();
    return [
      for (final r in rows)
        (
          conversationId: r.read<String>('conversation_id'),
          messageId: r.read<String>('message_id'),
        ),
    ];
  }

  @override
  Future<StoredMessage?> message(
    String conversationId,
    String messageId,
  ) async {
    _checkOpen();
    final row = await _messageRow(conversationId, messageId);
    return row == null ? null : _message(row);
  }

  Future<VaultMessageRow?> _messageRow(
    String conversationId,
    String messageId,
  ) =>
      (_db.select(_db.vaultMessages)..where(
            (t) =>
                t.conversationId.equals(conversationId) &
                t.messageId.equals(messageId),
          ))
          .getSingleOrNull();

  /// A row that no longer authenticates is returned as undecryptable, with
  /// no content, and left in place. A cipher that cannot run propagates: an
  /// outage must not turn a page into "undecryptable".
  Future<StoredMessage> _message(VaultMessageRow row) async {
    final key = [row.conversationId, row.messageId];
    var state = row.state;
    var mine = false;
    var check = row.checkState;
    var kind = row.kind;
    Uint8List? content;
    Uint8List? originalContent;
    Uint8List? senderDeviceId;
    try {
      // `mine` is clear; it is NULL only for a version 1 row the migration
      // could not read, so the sealed legacy flag decides (and, when it does
      // not authenticate either, the row is undecryptable below).
      final stored = row.mine;
      mine = stored != null
          ? stored == 1
          : _readFlag(await _open(_tMessages, 'from_self', key, row.fromSelf));
      final sealed = row.content;
      if (sealed != null) {
        content = await _open(_tMessages, 'content', key, sealed);
      }
      final sealedOriginal = row.originalContent;
      if (sealedOriginal != null && content != null) {
        originalContent = await _open(
          _tMessages,
          'original_content',
          key,
          sealedOriginal,
        );
      }
      final sealedSender = row.senderDeviceId;
      if (sealedSender != null) {
        senderDeviceId = await _open(
          _tMessages,
          'sender_device_id',
          key,
          sealedSender,
        );
      }
    } on VaultRowException {
      state = StoredMessageState.undecryptable;
      mine = false;
      content = null;
      senderDeviceId = null;
    }
    final createdAt = vaultSortKeyMicrosOrNull(row.sortKey);
    if (createdAt == null ||
        !StoredMessageCheck.all.contains(check) ||
        !StoredMessageKind.all.contains(kind)) {
      // A damaged clear sort key or marker: the row is kept and shown, not
      // trusted.
      state = StoredMessageState.undecryptable;
      mine = false;
      content = null;
      senderDeviceId = null;
    }
    if (state == StoredMessageState.undecryptable) {
      // A non-ok check belongs to a readable message only.
      check = StoredMessageCheck.ok;
      if (!StoredMessageKind.all.contains(kind)) {
        kind = StoredMessageKind.message;
      }
    }
    return StoredMessage._read(
      conversationId: row.conversationId,
      messageId: row.messageId,
      createdAtMicros: createdAt ?? 0,
      mine: mine,
      state: state,
      generation: row.generation,
      epoch: row.epoch,
      content: content,
      check: check,
      kind: kind,
      senderDeviceId: senderDeviceId,
      deletedForMe: row.deletedForMe == 1,
      editedAtMicros: row.editedAt,
      expiresAtMicros: row.expiresAt,
      deliveryState: row.deliveryState,
      deliveredAtMicros: row.deliveredAt,
      seenAtMicros: row.seenAt,
      controlKind: row.controlKind,
      targetMessageId: row.targetMessageId,
      controlSender: row.controlSender,
      controlState: row.controlState,
      pendingUntilMicros: row.pendingUntil,
      editSlot: row.editSlot,
      originalContent: content == null ? null : originalContent,
      storedSortKey: row.sortKey,
    );
  }

  @override
  Future<bool> hasMessage(String conversationId, String messageId) async {
    _checkOpen();
    final row = await _db
        .customSelect(
          'SELECT 1 FROM vault_messages '
          'WHERE conversation_id = ? AND message_id = ?',
          variables: [
            Variable.withString(conversationId),
            Variable.withString(messageId),
          ],
          readsFrom: {_db.vaultMessages},
        )
        .getSingleOrNull();
    return row != null;
  }

  @override
  Future<OutboxRead> outbox({String? conversationId}) async {
    _checkOpen();
    final query = _db.select(_db.vaultOutbox)
      ..orderBy([(t) => OrderingTerm.asc(t.sortKey)]);
    query.where(
      (t) => conversationId != null
          ? t.conversationId.equals(conversationId)
          : t.conversationId.isNull() |
                t.conversationId.like('$kVaultGroupChatPrefix%').not(),
    );
    final rows = await query.get();
    final items = <OutboxItem>[];
    final unreadable = <UnreadableOutboxRow>[];
    for (final row in rows) {
      try {
        items.add(await _outboxItem(row));
      } on VaultCorruptException {
        unreadable.add(
          UnreadableOutboxRow(
            key: row.idempotencyKey,
            conversationId: row.conversationId,
            recipientUserId: await _recipientOf(row),
            expectedMessageId: row.expectedMessageId,
            hasInit: row.init != null,
            newer: !OutboxStage.all.contains(row.stage),
          ),
        );
      }
    }
    return OutboxRead(items, unreadable);
  }

  @override
  Future<List<String>> outboxGroupChats() async {
    _checkOpen();
    final rows = await _db
        .customSelect(
          'SELECT DISTINCT conversation_id FROM vault_outbox '
          "WHERE conversation_id LIKE '$kVaultGroupChatPrefix%' "
          'ORDER BY conversation_id',
          readsFrom: {_db.vaultOutbox},
        )
        .get();
    return [for (final r in rows) r.read<String>('conversation_id')];
  }

  @override
  Future<bool> checkKey() async {
    _checkOpen();
    final meta = await (_db.select(
      _db.vaultMeta,
    )..where((t) => t.metaKey.equals(kVaultMetaKey))).getSingleOrNull();
    if (meta == null) return false;
    try {
      final opened = await _cipher.open(
        _sentinelLabel,
        _sentinelRowKey,
        meta.sentinel,
      );
      return utf8.decode(opened, allowMalformed: true) == kVaultSentinel;
    } on VaultRowException {
      return false;
    }
  }

  Future<String?> _recipientOf(VaultOutboxRow row) async {
    final sealed = row.recipientUserId;
    if (sealed == null) return null;
    try {
      return _readText(
        await _openOrCorrupt(_tOutbox, 'recipient_user_id', [
          row.idempotencyKey,
        ], sealed),
      );
    } on VaultCorruptException {
      return null;
    }
  }

  /// One outbox row; [VaultCorruptException] when a value does not open or
  /// is malformed (the exception names the table only, never the value).
  Future<OutboxItem> _outboxItem(VaultOutboxRow row) async {
    final key = [row.idempotencyKey];
    Future<Uint8List> open(String column, Uint8List value) =>
        _openOrCorrupt(_tOutbox, column, key, value);
    final recipient = row.recipientUserId;
    final lastError = row.lastError;
    final createdAt = vaultSortKeyMicrosOrNull(row.sortKey);
    if (createdAt == null) throw const VaultCorruptException(_tOutbox);
    final attempts = int.tryParse(
      _readText(await open('attempts', row.attempts)),
    );
    if (attempts == null) throw const VaultCorruptException(_tOutbox);
    final stage = row.stage;
    if (!OutboxStage.all.contains(stage)) {
      throw const VaultCorruptException(_tOutbox);
    }
    final sealedInit = row.init;
    return OutboxItem(
      idempotencyKey: row.idempotencyKey,
      // A row the sealed migration left alone (it did not authenticate) has
      // neither id; both are derived from the key, as the migration does.
      localId: row.localId ?? row.idempotencyKey,
      expectedMessageId:
          row.expectedMessageId ?? expectedMessageId(uid, row.idempotencyKey),
      stage: stage,
      init: sealedInit == null ? null : await open('init', sealedInit),
      conversationId: row.conversationId,
      recipientUserId: recipient == null
          ? null
          : _readText(await open('recipient_user_id', recipient)),
      generation: row.generation,
      epoch: row.epoch,
      ciphertext: await open('ciphertext', row.ciphertext),
      reportCommitment: await open('report_commitment', row.reportCommitment),
      content: await open('content', row.content),
      createdAtMicros: createdAt,
      attempts: attempts,
      lastError: lastError == null
          ? null
          : _readText(await open('last_error', lastError)),
    );
  }

  @override
  Future<Uint8List?> setting(String key) async {
    _checkOpen();
    final row = await (_db.select(
      _db.vaultSettings,
    )..where((t) => t.settingKey.equals(key))).getSingleOrNull();
    if (row == null) return null;
    return _openOrCorrupt(_tSettings, 'value', [key], row.value);
  }

  @override
  Future<Map<String, Uint8List>> settings(String prefix) async {
    _checkOpen();
    if (prefix.isEmpty) throw ArgumentError.value(prefix, 'prefix', 'empty');
    final rows = await _db
        .customSelect(
          'SELECT setting_key, value FROM vault_settings '
          'WHERE substr(setting_key, 1, ?) = ?',
          variables: [
            Variable.withInt(prefix.length),
            Variable.withString(prefix),
          ],
          readsFrom: {_db.vaultSettings},
        )
        .get();
    final out = <String, Uint8List>{};
    for (final row in rows) {
      final key = row.read<String>('setting_key');
      try {
        out[key] = await _openOrCorrupt(_tSettings, 'value', [
          key,
        ], row.read<Uint8List>('value'));
      } on VaultCorruptException {
        continue;
      }
    }
    return out;
  }

  @override
  Future<bool> confirmStored(String idempotencyKey) async {
    _checkOpen();
    final row = await _db
        .customSelect(
          'SELECT stage FROM vault_outbox WHERE idempotency_key = ?',
          variables: [Variable.withString(idempotencyKey)],
          readsFrom: {_db.vaultOutbox},
        )
        .getSingleOrNull();
    return row != null && OutboxStage.isEncrypted(row.read<String>('stage'));
  }

  @override
  Future<void> wipe() async {
    _checkOpen();
    if (Zone.current[_txZoneKey] != null) {
      throw StateError('wipe() inside a vault transaction.');
    }
    // Refuse every other call from now on, so no transaction can commit
    // rows under the key that is about to be destroyed.
    _wiping = true;
    try {
      // Rows first; if that fails the key stays, so nothing is half-gone.
      await _db.deleteAllRows();
    } catch (_) {
      _wiping = false;
      rethrow;
    }
    _closed = true;
    try {
      // Rebuild the file so no freed page keeps old ids or sealed bytes.
      // A failed VACUUM does not keep the key: the rows are already gone
      // and secure_delete zeroed their cells.
      try {
        await _db.vacuum();
      } catch (_) {}
      await _cipher.destroy();
    } finally {
      await _db.closeQuietly();
      _releaseRegistration();
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _db.close();
    } finally {
      try {
        // Ends the cipher, zeroing its in-memory key; the stored key stays
        // (only wipe() destroys it).
        await _cipher.close();
      } finally {
        _releaseRegistration();
      }
    }
  }
}
