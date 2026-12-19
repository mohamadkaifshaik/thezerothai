part of '../secure_vault.dart';

class _DriftVaultTx implements VaultTx {
  _DriftVaultTx(this._vault);

  final _DriftSecureVault _vault;
  bool _ended = false;

  VaultDatabase get _db => _vault._db;

  /// Refuses a call after the transaction ended, after the vault closed, or
  /// from outside the transaction body (where a write would land outside
  /// the transaction). Checked again after every seal, before writing.
  void _check() {
    _vault._checkOpen();
    if (_ended || !identical(Zone.current[_txZoneKey], this)) {
      throw StateError('VaultTx used outside its transaction.');
    }
  }

  @override
  Future<void> putDevice(Uint8List deviceId, Uint8List deviceState) async {
    _check();
    const key = [kVaultDeviceSlot];
    final id = await _vault._seal(_tDevice, 'device_id', key, deviceId);
    final state = await _vault._seal(
      _tDevice,
      'device_state',
      key,
      deviceState,
    );
    _check();
    await _db
        .into(_db.vaultDevice)
        .insertOnConflictUpdate(
          VaultDeviceCompanion.insert(
            slot: kVaultDeviceSlot,
            deviceId: id,
            deviceState: state,
          ),
        );
  }

  @override
  Future<void> putDeviceState(Uint8List deviceState) async {
    _check();
    final sealed = await _vault._seal(_tDevice, 'device_state', const [
      kVaultDeviceSlot,
    ], deviceState);
    _check();
    final updated =
        await (_db.update(_db.vaultDevice)
              ..where((t) => t.slot.equals(kVaultDeviceSlot)))
            .write(VaultDeviceCompanion(deviceState: Value(sealed)));
    if (updated == 0) {
      throw StateError('putDeviceState before putDevice.');
    }
  }

  @override
  Future<void> putGroup(GroupRecord record) async {
    _check();
    _requireComponents(record.generation, record.epoch);
    final createdAt = record.provisionalCreatedAtMicros;
    if (record.provisional && createdAt == null) {
      throw ArgumentError(
        'A provisional group needs provisionalCreatedAtMicros.',
      );
    }
    final pending = record.pending;
    if (pending != null) _requirePendingLimits(pending);
    // `clearProvisional` is the only way from provisional to final (it writes
    // the marks); nothing makes a final group provisional again.
    final stored = await _vault._groupRow(
      record.conversationId,
      record.generation,
    );
    if (stored != null && (stored.provisional == 1) != record.provisional) {
      throw StateError('putGroup never changes the provisional flag.');
    }
    final key = [record.conversationId, '${record.generation}'];
    final state = await _vault._seal(_tGroupStates, 'state', key, record.state);
    final sealedPending = pending == null
        ? null
        : await _vault._seal(_tGroupStates, 'pending', key, pending.encode());
    _check();
    // Only this table: the marks live in `vault_conversations` and are
    // written by clearProvisional, setAfterPair and setJoinHighWater alone.
    await _db
        .into(_db.vaultGroupStates)
        .insertOnConflictUpdate(
          VaultGroupStatesCompanion.insert(
            conversationId: record.conversationId,
            generation: record.generation,
            epoch: record.epoch,
            provisional: Value(record.provisional ? 1 : 0),
            provisionalCreatedAt: Value(record.provisional ? createdAt : null),
            state: state,
            pending: Value(sealedPending),
          ),
        );
  }

  @override
  Future<void> deleteGroup(String conversationId, int generation) async {
    _check();
    // The marks stay as they are: nothing wrote one for a provisional group.
    await (_db.delete(_db.vaultGroupStates)..where(
          (t) =>
              t.conversationId.equals(conversationId) &
              t.generation.equals(generation),
        ))
        .go();
  }

  /// The stored group of [generation] is provisional.
  Future<bool> _isProvisional(String conversationId, int generation) async {
    final row = await _vault._groupRow(conversationId, generation);
    return row != null && row.provisional == 1;
  }

  /// [StateError] unless [pair] is strictly above [mark] (an absent mark is
  /// below every pair), or when the stored group of its generation is
  /// provisional ([exceptGeneration]: a group being cleared right now).
  Future<void> _requireMarkable(
    String conversationId,
    MlsPair pair,
    MlsPair? mark, {
    int? exceptGeneration,
  }) async {
    _requirePair(pair);
    if (pair.generation != exceptGeneration &&
        await _isProvisional(conversationId, pair.generation)) {
      throw StateError('No mark is written for a provisional group.');
    }
    if (!MlsPair.above(pair, mark)) {
      throw StateError('A mark never moves back.');
    }
  }

  /// Makes sure a `vault_conversations` row exists (marks and sync NULL), so
  /// a later write can set only its own columns.
  Future<void> _ensureConversation(String conversationId) => _db
      .into(_db.vaultConversations)
      .insert(
        VaultConversationsCompanion.insert(conversationId: conversationId),
        mode: InsertMode.insertOrIgnore,
      );

  @override
  Future<void> clearProvisional(
    String conversationId,
    int generation, {
    required MlsPair afterPair,
    MlsPair? joinHighWater,
  }) async {
    _check();
    final group = await _vault._groupRow(conversationId, generation);
    if (group == null || group.provisional != 1) {
      throw StateError('There is no provisional group to clear.');
    }
    final stored = await _vault._conversationRow(conversationId);
    final storedAfter = stored == null
        ? null
        : _markOf(stored.afterGeneration, stored.afterEpoch);
    final storedJoin = stored == null
        ? null
        : _markOf(stored.joinGeneration, stored.joinEpoch);
    // Everything is checked before anything is written, so a refusal leaves
    // both the flag and the marks as they were.
    await _requireMarkable(
      conversationId,
      afterPair,
      storedAfter,
      exceptGeneration: generation,
    );
    if (joinHighWater != null) {
      await _requireMarkable(
        conversationId,
        joinHighWater,
        storedJoin,
        exceptGeneration: generation,
      );
    }
    // The marks of a cleared group are its own generation's: a pair of
    // another generation would move a mark past welcomes still to come.
    if (afterPair.generation != generation ||
        (joinHighWater != null && joinHighWater.generation != generation)) {
      throw ArgumentError('A mark is not of the cleared generation.');
    }
    await (_db.update(_db.vaultGroupStates)..where(
          (t) =>
              t.conversationId.equals(conversationId) &
              t.generation.equals(generation),
        ))
        .write(
          const VaultGroupStatesCompanion(
            provisional: Value(0),
            provisionalCreatedAt: Value(null),
          ),
        );
    await _ensureConversation(conversationId);
    await (_db.update(
      _db.vaultConversations,
    )..where((t) => t.conversationId.equals(conversationId))).write(
      VaultConversationsCompanion(
        afterGeneration: Value(afterPair.generation),
        afterEpoch: Value(afterPair.epoch),
        joinGeneration: joinHighWater == null
            ? const Value.absent()
            : Value(joinHighWater.generation),
        joinEpoch: joinHighWater == null
            ? const Value.absent()
            : Value(joinHighWater.epoch),
      ),
    );
  }

  @override
  Future<void> setAfterPair(String conversationId, MlsPair pair) async {
    _check();
    final stored = await _vault._conversationRow(conversationId);
    await _requireMarkable(
      conversationId,
      pair,
      stored == null
          ? null
          : _markOf(stored.afterGeneration, stored.afterEpoch),
    );
    await _ensureConversation(conversationId);
    await (_db.update(
      _db.vaultConversations,
    )..where((t) => t.conversationId.equals(conversationId))).write(
      VaultConversationsCompanion(
        afterGeneration: Value(pair.generation),
        afterEpoch: Value(pair.epoch),
      ),
    );
  }

  @override
  Future<void> setJoinHighWater(String conversationId, MlsPair pair) async {
    _check();
    final stored = await _vault._conversationRow(conversationId);
    await _requireMarkable(
      conversationId,
      pair,
      stored == null ? null : _markOf(stored.joinGeneration, stored.joinEpoch),
    );
    await _ensureConversation(conversationId);
    await (_db.update(
      _db.vaultConversations,
    )..where((t) => t.conversationId.equals(conversationId))).write(
      VaultConversationsCompanion(
        joinGeneration: Value(pair.generation),
        joinEpoch: Value(pair.epoch),
      ),
    );
  }

  @override
  Future<void> putConversationSync(
    String conversationId,
    ConversationSync sync,
  ) async {
    _check();
    _requireSync(sync);
    final sealed = await _vault._seal(_tConversations, 'sync', [
      conversationId,
    ], sync.encode());
    _check();
    await _ensureConversation(conversationId);
    // Only the sync column: never the marks.
    await (_db.update(_db.vaultConversations)
          ..where((t) => t.conversationId.equals(conversationId)))
        .write(VaultConversationsCompanion(sync: Value(sealed)));
  }

  @override
  Future<void> putMember(MemberRecord member) async {
    _check();
    if (member.side != MemberSide.mine &&
        member.side != MemberSide.theirs &&
        member.side != MemberSide.unattributed) {
      throw ArgumentError.value(member.side, 'side', 'unknown member side');
    }
    _requirePair(member.since);
    final hex = vaultDeviceIdHex(member.deviceId);
    final sealed = await _vault._seal(_tMembers, 'signature_key', [
      member.conversationId,
      hex,
    ], member.signatureKey);
    _check();
    await _db
        .into(_db.vaultMembers)
        .insertOnConflictUpdate(
          VaultMembersCompanion.insert(
            conversationId: member.conversationId,
            deviceId: hex,
            side: member.side,
            sinceGeneration: member.since.generation,
            sinceEpoch: member.since.epoch,
            signatureKey: sealed,
          ),
        );
  }

  @override
  Future<void> deleteMember(String conversationId, Uint8List deviceId) async {
    _check();
    await (_db.delete(_db.vaultMembers)..where(
          (t) =>
              t.conversationId.equals(conversationId) &
              t.deviceId.equals(vaultDeviceIdHex(deviceId)),
        ))
        .go();
  }

  @override
  Future<void> addSent(
    String conversationId,
    MlsPair pair,
    String digestHex,
  ) async {
    _check();
    _requirePair(pair);
    if (!_digestPattern.hasMatch(digestHex)) {
      throw ArgumentError.value(digestHex, 'digestHex', 'not 64 hex');
    }
    await _db
        .into(_db.vaultSent)
        .insert(
          VaultSentCompanion.insert(
            conversationId: conversationId,
            generation: pair.generation,
            epoch: pair.epoch,
            digest: digestHex,
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  @override
  Future<void> clearSentBefore(String conversationId, MlsPair pair) async {
    _check();
    _requirePair(pair);
    await (_db.delete(_db.vaultSent)..where(
          (t) =>
              t.conversationId.equals(conversationId) &
              (t.generation.isSmallerThanValue(pair.generation) |
                  (t.generation.equals(pair.generation) &
                      t.epoch.isSmallerThanValue(pair.epoch))),
        ))
        .go();
  }

  @override
  Future<void> putMessage(StoredMessage m) async {
    _check();
    if (!StoredMessageState.all.contains(m.state)) {
      throw ArgumentError.value(m.state, 'state', 'unknown message state');
    }
    final visible = m.state == StoredMessageState.visible;
    if (visible != (m.content != null)) {
      throw ArgumentError(
        'A visible message needs content; any other state has none.',
      );
    }
    if (!StoredMessageCheck.all.contains(m.check)) {
      throw ArgumentError.value(m.check, 'check', 'unknown message check');
    }
    if (!StoredMessageKind.all.contains(m.kind)) {
      throw ArgumentError.value(m.kind, 'kind', 'unknown message kind');
    }
    if (m.check != StoredMessageCheck.ok &&
        !(visible && m.kind == StoredMessageKind.message)) {
      throw ArgumentError(
        'A check other than ok belongs to a visible message row only.',
      );
    }
    final sortKey = vaultSortKey(m.createdAtMicros, m.messageId);
    final key = [m.conversationId, m.messageId];
    // The legacy sealed flag is always written equal to `mine`.
    final fromSelf = await _vault._seal(
      _tMessages,
      'from_self',
      key,
      _flag(m.mine),
    );
    final content = m.content;
    final sealedContent = content == null
        ? null
        : await _vault._seal(_tMessages, 'content', key, content);
    final sender = m.senderDeviceId;
    final sealedSender = sender == null
        ? null
        : await _vault._seal(_tMessages, 'sender_device_id', key, sender);
    _check();
    await _db
        .into(_db.vaultMessages)
        .insertOnConflictUpdate(
          VaultMessagesCompanion.insert(
            conversationId: m.conversationId,
            messageId: m.messageId,
            sortKey: sortKey,
            state: m.state,
            generation: m.generation,
            epoch: m.epoch,
            fromSelf: fromSelf,
            content: Value(sealedContent),
            checkState: Value(m.check),
            kind: Value(m.kind),
            mine: Value(m.mine ? 1 : 0),
            senderDeviceId: Value(sealedSender),
            deletedForMe: Value(m.deletedForMe ? 1 : 0),
            editedAt: Value(m.editedAtMicros),
            expiresAt: Value(m.expiresAtMicros),
            deliveryState: Value(m.deliveryState),
            deliveredAt: Value(m.deliveredAtMicros),
            seenAt: Value(m.seenAtMicros),
            controlKind: Value(m.controlKind),
          ),
        );
  }

  @override
  Future<void> setMessageState(
    String conversationId,
    String messageId,
    String state,
  ) async {
    _check();
    if (!StoredMessageState.all.contains(state) ||
        state == StoredMessageState.visible) {
      throw ArgumentError.value(state, 'state', 'not a tombstone state');
    }
    await (_db.update(_db.vaultMessages)..where(
          (t) =>
              t.conversationId.equals(conversationId) &
              t.messageId.equals(messageId),
        ))
        .write(
          VaultMessagesCompanion(
            state: Value(state),
            content: const Value(null),
            // A check other than ok belongs to a visible message only.
            checkState: const Value(StoredMessageCheck.ok),
            expiresAt: const Value(null),
          ),
        );
  }

  @override
  Future<void> deleteMessageForMe(
    String conversationId,
    String messageId,
  ) async {
    _check();
    await (_db.update(_db.vaultMessages)..where(
          (t) =>
              t.conversationId.equals(conversationId) &
              t.messageId.equals(messageId),
        ))
        .write(
          const VaultMessagesCompanion(
            deletedForMe: Value(1),
            state: Value(StoredMessageState.removed),
            content: Value(null),
            checkState: Value(StoredMessageCheck.ok),
            expiresAt: Value(null),
          ),
        );
  }

  @override
  Future<void> expireMessage(String conversationId, String messageId) async {
    _check();
    await (_db.update(_db.vaultMessages)..where(
          (t) =>
              t.conversationId.equals(conversationId) &
              t.messageId.equals(messageId),
        ))
        .write(
          const VaultMessagesCompanion(
            deletedForMe: Value(1),
            state: Value(StoredMessageState.removed),
            content: Value(null),
            checkState: Value(StoredMessageCheck.ok),
            expiresAt: Value(null),
          ),
        );
  }

  @override
  Future<void> advanceDeliveryState(
    String conversationId,
    String messageId, {
    required int deliveryState,
    int? timestampMicros,
  }) async {
    _check();
    if (deliveryState == StoredMessageDeliveryState.delivered) {
      await _db.customUpdate(
        'UPDATE vault_messages '
        'SET delivery_state = ?, delivered_at = COALESCE(delivered_at, ?) '
        'WHERE conversation_id = ? AND message_id = ? '
        'AND mine = 1 AND delivery_state < ?',
        variables: [
          Variable.withInt(deliveryState),
          Variable(timestampMicros),
          Variable.withString(conversationId),
          Variable.withString(messageId),
          Variable.withInt(deliveryState),
        ],
        updates: {_db.vaultMessages},
      );
    } else if (deliveryState == StoredMessageDeliveryState.seen) {
      await _db.customUpdate(
        'UPDATE vault_messages '
        'SET delivery_state = ?, '
        'delivered_at = COALESCE(delivered_at, ?), '
        'seen_at = COALESCE(seen_at, ?) '
        'WHERE conversation_id = ? AND message_id = ? '
        'AND mine = 1 AND delivery_state < ?',
        variables: [
          Variable.withInt(deliveryState),
          Variable(timestampMicros),
          Variable(timestampMicros),
          Variable.withString(conversationId),
          Variable.withString(messageId),
          Variable.withInt(deliveryState),
        ],
        updates: {_db.vaultMessages},
      );
    }
  }

  @override
  Future<void> advanceDeliveryStateUpTo(
    String conversationId, {
    required int upToCreatedAtMicros,
    required int deliveryState,
    int? timestampMicros,
  }) async {
    _check();
    if (upToCreatedAtMicros < 0) return;
    final bound = '${upToCreatedAtMicros.toString().padLeft(20, '0')}|}';
    if (deliveryState == StoredMessageDeliveryState.delivered) {
      await _db.customUpdate(
        'UPDATE vault_messages '
        'SET delivery_state = ?, delivered_at = COALESCE(delivered_at, ?) '
        'WHERE conversation_id = ? AND mine = 1 '
        'AND sort_key <= ? AND delivery_state < ?',
        variables: [
          Variable.withInt(deliveryState),
          Variable(timestampMicros),
          Variable.withString(conversationId),
          Variable.withString(bound),
          Variable.withInt(deliveryState),
        ],
        updates: {_db.vaultMessages},
      );
    } else if (deliveryState == StoredMessageDeliveryState.seen) {
      await _db.customUpdate(
        'UPDATE vault_messages '
        'SET delivery_state = ?, '
        'delivered_at = COALESCE(delivered_at, ?), '
        'seen_at = COALESCE(seen_at, ?) '
        'WHERE conversation_id = ? AND mine = 1 '
        'AND sort_key <= ? AND delivery_state < ?',
        variables: [
          Variable.withInt(deliveryState),
          Variable(timestampMicros),
          Variable(timestampMicros),
          Variable.withString(conversationId),
          Variable.withString(bound),
          Variable.withInt(deliveryState),
        ],
        updates: {_db.vaultMessages},
      );
    }
  }

  @override
  Future<void> deleteConversation(
    String conversationId, {
    int? upToCreatedAtMicros,
  }) async {
    _check();
    final query = _db.delete(_db.vaultMessages);
    if (upToCreatedAtMicros == null) {
      query.where((t) => t.conversationId.equals(conversationId));
    } else {
      // Inclusive: a message created at exactly the bound is deleted. Every
      // creation time is >= 0, so a negative bound deletes nothing. No
      // arithmetic on the bound (the largest int must not wrap): every key
      // of a message created at or before it starts with its 20 digits
      // followed by '|', which sorts below the same digits followed by '}';
      // any later time has a larger digit prefix.
      if (upToCreatedAtMicros < 0) return;
      final below = '${upToCreatedAtMicros.toString().padLeft(20, '0')}}';
      query.where(
        (t) =>
            t.conversationId.equals(conversationId) &
            t.sortKey.isSmallerThanValue(below),
      );
    }
    await query.go();
  }

  @override
  Future<void> putOutbox(OutboxItem item) async {
    _check();
    if (item.localId.isEmpty || item.expectedMessageId.isEmpty) {
      throw ArgumentError(
        'An outbox item needs a local id and an expected message id.',
      );
    }
    if ((item.conversationId == null) == (item.recipientUserId == null)) {
      throw ArgumentError(
        'An outbox item has a conversation id or a recipient, not both.',
      );
    }
    _requireComponents(item.generation, item.epoch);
    switch (item.stage) {
      case OutboxStage.plain:
        if (item.ciphertext.isNotEmpty ||
            item.reportCommitment.isNotEmpty ||
            item.generation != 0 ||
            item.epoch != 0 ||
            item.init != null) {
          throw ArgumentError(
            'A plain outbox item has no ciphertext, report commitment or '
            'init, and the pair (0, 0).',
          );
        }
      case OutboxStage.encrypted:
        if (item.ciphertext.isEmpty || item.ciphertext.length > 8192) {
          throw ArgumentError(
            'An encrypted outbox item needs a ciphertext of 1 to 8192 bytes.',
          );
        }
        if (item.reportCommitment.length != 32) {
          throw ArgumentError(
            'An encrypted outbox item needs a 32-byte report commitment.',
          );
        }
      default:
        throw ArgumentError.value(item.stage, 'stage', 'unknown outbox stage');
    }
    final key = [item.idempotencyKey];
    Future<Uint8List> seal(String column, Uint8List value) =>
        _vault._seal(_tOutbox, column, key, value);
    final recipient = item.recipientUserId;
    final lastError = item.lastError;
    final init = item.init;
    final companion = VaultOutboxCompanion.insert(
      idempotencyKey: item.idempotencyKey,
      stage: Value(item.stage),
      expectedMessageId: Value(item.expectedMessageId),
      localId: Value(item.localId),
      init: Value(init == null ? null : await seal('init', init)),
      conversationId: Value(item.conversationId),
      sortKey: vaultSortKey(item.createdAtMicros, item.idempotencyKey),
      generation: item.generation,
      epoch: item.epoch,
      recipientUserId: Value(
        recipient == null
            ? null
            : await seal('recipient_user_id', _text(recipient)),
      ),
      ciphertext: await seal('ciphertext', item.ciphertext),
      reportCommitment: await seal('report_commitment', item.reportCommitment),
      content: await seal('content', item.content),
      attempts: await seal('attempts', _text('${item.attempts}')),
      lastError: Value(
        lastError == null ? null : await seal('last_error', _text(lastError)),
      ),
    );
    _check();
    await _db.into(_db.vaultOutbox).insertOnConflictUpdate(companion);
    if (item.stage != OutboxStage.encrypted || item.lastError != null) {
      await _clearHold(item.idempotencyKey);
    }
  }

  @override
  Future<void> deleteOutbox(String idempotencyKey) async {
    _check();
    await (_db.delete(
      _db.vaultOutbox,
    )..where((t) => t.idempotencyKey.equals(idempotencyKey))).go();
    await _clearHold(idempotencyKey);
  }

  Future<void> _clearHold(String key) async {
    final holds = OutboxRetryHolds.decode(
      await _vault.setting(OutboxRetryHolds.settingKey),
    );
    if (holds.remove(key)) {
      await putSetting(OutboxRetryHolds.settingKey, holds.encode());
    }
  }

  @override
  Future<void> holdOutbox(String key, DateTime until, Duration delay) async {
    _check();
    final table = _db.vaultOutbox;
    final live =
        await (_db.selectOnly(table)
              ..addColumns([table.idempotencyKey])
              ..where(
                table.stage.equals(OutboxStage.encrypted) &
                    table.lastError.isNull(),
              ))
            .map((row) => row.read(table.idempotencyKey)!)
            .get();
    if (!live.contains(key)) return;
    final holds =
        OutboxRetryHolds.decode(
            await _vault.setting(OutboxRetryHolds.settingKey),
          )
          ..retain(live.toSet())
          ..hold(key, until, delay);
    await putSetting(OutboxRetryHolds.settingKey, holds.encode());
  }

  @override
  Future<void> putSetting(String key, Uint8List value) async {
    _check();
    final sealed = await _vault._seal(_tSettings, 'value', [key], value);
    _check();
    await _db
        .into(_db.vaultSettings)
        .insertOnConflictUpdate(
          VaultSettingsCompanion.insert(settingKey: key, value: sealed),
        );
  }
}
