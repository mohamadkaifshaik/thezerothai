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
    final original = visible ? m.originalContent : null;
    final sealedOriginal = original == null
        ? null
        : await _vault._seal(_tMessages, 'original_content', key, original);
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
            targetMessageId: Value(m.targetMessageId),
            controlSender: Value(m.controlSender),
            controlState: Value(m.controlState),
            pendingUntil: Value(m.pendingUntilMicros),
            editSlot: Value(m.editSlot),
            // Null keeps the stored original: callers that copy a row do not
            // carry it.
            originalContent: visible && original == null
                ? const Value.absent()
                : Value(sealedOriginal),
          ),
        );
    if (!visible) await _wipeEditsOf(m.conversationId, m.messageId);
  }

  /// The text of every edit of [messageId], waiting ones included.
  Future<void> _wipeEditsOf(String conversationId, String messageId) =>
      _db.customUpdate(
        'UPDATE vault_messages SET $_kWipedControl, '
        'control_state = CASE control_state WHEN 1 THEN 2 '
        'ELSE control_state END '
        'WHERE conversation_id = ? AND target_message_id = ? '
        'AND control_kind = ${StoredMessageControlKind.edit}',
        variables: [
          Variable.withString(conversationId),
          Variable.withString(messageId),
        ],
        updates: {_db.vaultMessages},
      );

  /// What a control row loses when its content goes.
  static const String _kWipedControl =
      "content = NULL, original_content = NULL, state = 'removed', "
      "check_state = 'ok', expires_at = NULL, pending_until = NULL";

  @override
  Future<void> markControl(
    String conversationId,
    String messageId, {
    required String targetMessageId,
    String? controlSender,
    int controlState = StoredControlState.done,
    int? pendingUntilMicros,
    int? editSlot,
    int? expiresAtMicros,
  }) async {
    _check();
    if ((controlState == StoredControlState.waiting) !=
        (pendingUntilMicros != null)) {
      throw ArgumentError('A waiting control, and only one, has an end.');
    }
    await (_db.update(_db.vaultMessages)..where(
          (t) =>
              t.conversationId.equals(conversationId) &
              t.messageId.equals(messageId),
        ))
        .write(
          VaultMessagesCompanion(
            targetMessageId: Value(targetMessageId),
            controlSender: controlSender == null
                ? const Value.absent()
                : Value(controlSender),
            controlState: Value(controlState),
            pendingUntil: Value(pendingUntilMicros),
            editSlot: Value(editSlot),
            expiresAt: Value(expiresAtMicros),
          ),
        );
  }

  @override
  Future<void> wipeControl(
    String conversationId,
    String messageId, {
    int controlState = StoredControlState.done,
  }) async {
    _check();
    await _db.customUpdate(
      'UPDATE vault_messages SET $_kWipedControl, edit_slot = NULL, '
      'control_state = ? WHERE conversation_id = ? AND message_id = ? '
      'AND control_kind <> 0',
      variables: [
        Variable.withInt(controlState),
        Variable.withString(conversationId),
        Variable.withString(messageId),
      ],
      updates: {_db.vaultMessages},
    );
  }

  @override
  Future<void> capWaiting(
    String conversationId,
    String sender, {
    required int perSender,
    required int perConversation,
  }) async {
    _check();
    Future<void> dropOldest(String who, int count) async {
      final rows = await _db
          .customSelect(
            'SELECT message_id FROM vault_messages WHERE conversation_id = ? '
            'AND control_state = 1 AND control_sender = ? '
            'ORDER BY sort_key LIMIT ?',
            variables: [
              Variable.withString(conversationId),
              Variable.withString(who),
              Variable.withInt(count),
            ],
            readsFrom: {_db.vaultMessages},
          )
          .get();
      for (final r in rows) {
        await wipeControl(
          conversationId,
          r.read<String>('message_id'),
          controlState: StoredControlState.dropped,
        );
      }
    }

    // Per sender, most waiting first, then the longest waiting.
    Future<List<(String, int)>> counts() async => [
      for (final r
          in await _db
              .customSelect(
                'SELECT control_sender, COUNT(*) AS n FROM vault_messages '
                'WHERE conversation_id = ? AND control_state = 1 '
                'GROUP BY control_sender ORDER BY n DESC, MIN(sort_key)',
                variables: [Variable.withString(conversationId)],
                readsFrom: {_db.vaultMessages},
              )
              .get())
        (r.read<String>('control_sender'), r.read<int>('n')),
    ];

    for (final (who, n) in await counts()) {
      if (who == sender && n > perSender) await dropOldest(who, n - perSender);
    }
    while (true) {
      final now = await counts();
      final total = now.fold(0, (sum, c) => sum + c.$2);
      if (total <= perConversation) return;
      await dropOldest(now.first.$1, 1);
    }
  }

  @override
  Future<int> wipeLeftoverEdits() async {
    _check();
    final originals = await _db.customUpdate(
      'UPDATE vault_messages SET original_content = NULL '
      "WHERE original_content IS NOT NULL AND state <> 'visible'",
      updates: {_db.vaultMessages},
    );
    final edits = await _db.customUpdate(
      'UPDATE vault_messages SET $_kWipedControl '
      'WHERE target_message_id IS NOT NULL AND content IS NOT NULL '
      'AND control_kind = ${StoredMessageControlKind.edit} '
      'AND control_state <> 1 AND NOT EXISTS ('
      'SELECT 1 FROM vault_messages AS t '
      'WHERE t.conversation_id = vault_messages.conversation_id '
      'AND t.message_id = vault_messages.target_message_id '
      "AND t.state = 'visible')",
      updates: {_db.vaultMessages},
    );
    return originals + edits;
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
            originalContent: const Value(null),
            // A check other than ok belongs to a visible message only.
            checkState: const Value(StoredMessageCheck.ok),
            expiresAt: const Value(null),
          ),
        );
    await _wipeEditsOf(conversationId, messageId);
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
            originalContent: Value(null),
            checkState: Value(StoredMessageCheck.ok),
            expiresAt: Value(null),
          ),
        );
    await _wipeEditsOf(conversationId, messageId);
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
            originalContent: Value(null),
            checkState: Value(StoredMessageCheck.ok),
            expiresAt: Value(null),
          ),
        );
    await _wipeEditsOf(conversationId, messageId);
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
    await (_db.delete(_db.vaultMediaSends)..where(
          (t) => upToCreatedAtMicros == null
              ? t.conversationId.equals(conversationId)
              : t.conversationId.equals(conversationId) &
                    t.sortKey.isSmallerThanValue(
                      '${upToCreatedAtMicros.toString().padLeft(20, '0')}}',
                    ),
        ))
        .go();
    // An edit sent after the bound whose message was before it.
    if (upToCreatedAtMicros != null) await wipeLeftoverEdits();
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
    final group = item.conversationId?.startsWith(kVaultGroupChatPrefix);
    if ((group ?? false) != item.stage.startsWith('group-') ||
        ((group ?? false) && item.init != null)) {
      throw ArgumentError('An outbox item of another kind of chat.');
    }
    _requireComponents(item.generation, item.epoch);
    switch (item.stage) {
      case OutboxStage.plain || OutboxStage.groupPlain:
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
      case OutboxStage.encrypted || OutboxStage.groupEncrypted:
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
    if (!OutboxStage.isEncrypted(item.stage) || item.lastError != null) {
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
                table.stage.isIn([
                      OutboxStage.encrypted,
                      OutboxStage.groupEncrypted,
                    ]) &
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
  Future<void> deleteSettings(String prefix) async {
    _check();
    if (prefix.isEmpty) throw ArgumentError.value(prefix, 'prefix', 'empty');
    await _db.customUpdate(
      'DELETE FROM vault_settings WHERE substr(setting_key, 1, ?) = ?',
      variables: [Variable.withInt(prefix.length), Variable.withString(prefix)],
      updates: {_db.vaultSettings},
      updateKind: UpdateKind.delete,
    );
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

  @override
  Future<bool> putMediaPart(
    String conversationId,
    String messageId,
    String objectId, {
    required Uint8List bytes,
    required int storedAtMicros,
    int part = 0,
  }) async {
    _check();
    final kept = await _db.customUpdate(
      'INSERT OR REPLACE INTO vault_media '
      '(object_id, part, conversation_id, message_id, stored_at, bytes) '
      'SELECT ?, ?, ?, ?, ?, ? WHERE EXISTS (SELECT 1 FROM vault_messages '
      'WHERE conversation_id = ? AND message_id = ? AND content IS NOT NULL)',
      variables: [
        Variable.withString(objectId),
        Variable.withInt(part),
        Variable.withString(conversationId),
        Variable.withString(messageId),
        Variable.withInt(storedAtMicros),
        Variable.withBlob(bytes),
        Variable.withString(conversationId),
        Variable.withString(messageId),
      ],
      updates: {_db.vaultMedia},
      updateKind: UpdateKind.insert,
    );
    return kept > 0;
  }

  @override
  Future<bool> putTranscript(
    String conversationId,
    String messageId, {
    required Uint8List payload,
    required int storedAtMicros,
    bool sameWords = false,
  }) async {
    _check();
    final sealed = await _vault._seal(_tTranscripts, 'payload', [
      conversationId,
      messageId,
    ], payload);
    _check();
    final message = [
      Variable.withString(conversationId),
      Variable.withString(messageId),
    ];
    final kept = await _db.customUpdate(
      'INSERT OR REPLACE INTO vault_transcripts '
      '(conversation_id, message_id, stored_at, payload) '
      'SELECT ?, ?, ?, ? WHERE EXISTS (SELECT 1 FROM vault_messages '
      'WHERE conversation_id = ? AND message_id = ? AND content IS NOT NULL)',
      variables: [
        ...message,
        Variable.withInt(storedAtMicros),
        Variable.withBlob(sealed),
        ...message,
      ],
      updates: {_db.vaultTranscripts},
      updateKind: UpdateKind.insert,
    );
    if (kept == 0) return false;
    if (sameWords) return true;
    // Its block has the old words, or none. The others in it go into a new one
    // as well, or they would not be found any more.
    const block =
        '(SELECT search_block FROM vault_messages '
        'WHERE conversation_id = ? AND message_id = ? AND search_block > 0)';
    await _db.customUpdate(
      'DELETE FROM vault_search WHERE block = $block',
      variables: message,
      updates: {_db.vaultSearch},
      updateKind: UpdateKind.delete,
    );
    await _db.customUpdate(
      'UPDATE vault_messages SET search_block = NULL WHERE search_block = '
      '$block OR (conversation_id = ? AND message_id = ?)',
      variables: [...message, ...message],
      updates: {_db.vaultMessages},
      updateKind: UpdateKind.update,
    );
    return true;
  }

  @override
  Future<void> putMediaSend(StoredMediaSend send, List<Uint8List> parts) async {
    _check();
    if (send.localId.isEmpty || parts.isEmpty) {
      throw ArgumentError('A file to send needs a local id and its bytes.');
    }
    final content = await _vault._seal(_tMediaSends, 'content', [
      send.localId,
    ], send.content);
    _check();
    await _db
        .into(_db.vaultMediaSends)
        .insert(
          VaultMediaSendsCompanion.insert(
            localId: send.localId,
            conversationId: send.conversationId,
            sortKey: vaultSortKey(send.createdAtMicros, send.localId),
            content: content,
          ),
        );
    for (final (part, bytes) in parts.indexed) {
      await _db
          .into(_db.vaultMedia)
          .insert(
            VaultMediaCompanion.insert(
              objectId: send.localId,
              part: part,
              conversationId: send.conversationId,
              messageId: send.localId,
              localId: Value(send.localId),
              storedAt: send.createdAtMicros,
              bytes: bytes,
            ),
          );
    }
  }

  @override
  Future<void> nameMediaSend(
    String localId,
    String objectId,
    Uint8List content,
  ) async {
    _check();
    final sealed = await _vault._seal(_tMediaSends, 'content', [
      localId,
    ], content);
    _check();
    final found =
        await (_db.update(_db.vaultMediaSends)
              ..where((t) => t.localId.equals(localId)))
            .write(VaultMediaSendsCompanion(content: Value(sealed)));
    if (found == 0) return;
    await (_db.update(_db.vaultMedia)..where((t) => t.localId.equals(localId)))
        .write(VaultMediaCompanion(objectId: Value(objectId)));
  }

  @override
  Future<void> deleteMediaSend(String localId) async {
    _check();
    await (_db.delete(
      _db.vaultMediaSends,
    )..where((t) => t.localId.equals(localId))).go();
  }

  @override
  Future<void> sweepMedia({required int maxBytes}) async {
    _check();
    await _db.customUpdate(
      'DELETE FROM vault_media WHERE NOT EXISTS (SELECT 1 FROM vault_messages m '
      'WHERE m.conversation_id = vault_media.conversation_id '
      'AND m.message_id = vault_media.message_id AND m.content IS NOT NULL) '
      'AND NOT EXISTS (SELECT 1 FROM vault_outbox o '
      'WHERE o.local_id = vault_media.local_id) '
      'AND NOT EXISTS (SELECT 1 FROM vault_media_sends s '
      'WHERE s.local_id = vault_media.local_id)',
      updates: {_db.vaultMedia},
      updateKind: UpdateKind.delete,
    );
    // A length is read from the row's header, not from the file.
    final files = await _db
        .customSelect(
          'SELECT object_id, message_id, sum(length(bytes)) AS size '
          'FROM vault_media WHERE NOT EXISTS (SELECT 1 FROM vault_media_sends s '
          'WHERE s.local_id = vault_media.local_id) '
          'GROUP BY object_id ORDER BY max(stored_at) DESC',
          readsFrom: {_db.vaultMedia},
        )
        .get();
    var total = 0;
    for (final file in files) {
      total += file.read<int>('size');
      if (total <= maxBytes) continue;
      await (_db.delete(
        _db.vaultMedia,
      )..where((t) => t.objectId.equals(file.read<String>('object_id')))).go();
    }
  }

  @override
  Future<int> indexMessages(
    String conversationId, {
    required String? Function(StoredMessage message, Uint8List? transcript)
    textOf,
    int limit = 200,
  }) async {
    _check();
    final rows = await _db
        .customSelect(
          'SELECT * FROM vault_messages '
          'WHERE conversation_id = ? AND $kVaultUnindexed '
          'ORDER BY sort_key DESC LIMIT ?',
          variables: [
            Variable.withString(conversationId),
            Variable.withInt(limit),
          ],
          readsFrom: {_db.vaultMessages},
        )
        .get();
    if (rows.isEmpty) return 0;
    final messages = await _vault._messages([
      for (final r in rows) _db.vaultMessages.map(r.data),
    ], null);
    final transcripts = await _vault.transcripts(conversationId, [
      for (final m in messages) m.messageId,
    ]);
    final found = <String>[];
    final silent = <String>[];
    final entries = <Object>[];
    var length = 0;
    for (final m in messages) {
      // A block is one sealed value: the rest goes into the next one.
      if (length >= _maxBlockText) break;
      final text = textOf(m, transcripts[m.messageId])?.toLowerCase() ?? '';
      if (text.trim().isEmpty) {
        silent.add(m.messageId);
      } else {
        found.add(m.messageId);
        entries.add([m.messageId, m.createdAtMicros, text]);
        length += text.length;
      }
    }
    _check();
    await _mark(conversationId, silent, 0);
    final seen = silent.length + found.length;
    if (found.isEmpty) return seen;
    final block = await _db
        .into(_db.vaultSearch)
        .insert(
          VaultSearchCompanion.insert(
            conversationId: conversationId,
            entries: Uint8List(0),
          ),
        );
    final sealed = await _vault._seal(_tSearch, 'entries', [
      conversationId,
      '$block',
    ], _padded(utf8.encode(jsonEncode(entries))));
    _check();
    await (_db.update(_db.vaultSearch)..where((t) => t.block.equals(block)))
        .write(VaultSearchCompanion(entries: Value(sealed)));
    await _mark(conversationId, found, block);
    return seen;
  }

  /// The UTF-16 length a block stops at. The last message in it may go beyond:
  /// a typed one by 4 KiB, a transcript by 40,000 characters
  /// (`VoiceTranscript.maxText`). JSON needs at most six bytes for each, so a
  /// block stays under the 1 MiB of a sealed value.
  static const _maxBlockText = 64 * 1024;

  Future<void> _mark(String conversationId, List<String> ids, int block) =>
      (_db.update(_db.vaultMessages)..where(
            (t) =>
                t.conversationId.equals(conversationId) & t.messageId.isIn(ids),
          ))
          .write(VaultMessagesCompanion(searchBlock: Value(block)));

  /// [json] with spaces up to whole KiB: the file shows how many blocks there
  /// are, not how much was written in them.
  static Uint8List _padded(List<int> json) {
    final size = (json.length + 1023) ~/ 1024 * 1024;
    return Uint8List(size)
      ..setAll(0, json)
      ..fillRange(json.length, size, 0x20);
  }
}
