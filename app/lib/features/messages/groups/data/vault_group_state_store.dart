import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../../../core/crypto/mls_derivations.dart'
    show expectedGroupMessageId;
import '../../../../core/crypto/mls_pair.dart';
import '../../../../core/vault/secure_vault.dart';
import '../../../../core/vault/vault_session.dart';
import '../../../../core/vault/vault_status.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../domain/e2ee/receiver/message_edits.dart';
import '../../domain/e2ee/sender/outbox_quarantine.dart';
import '../domain/group_crypto_ports.dart';

/// The prefix of a group chat's id in the device's encrypted storage. One-to-one
/// conversation ids are 32 lower-case hex, so the two never meet, and
/// `SecureVault.groupConversationIds` leaves these out: the one-to-one
/// pipeline never walks a group chat.
const String kGroupVaultPrefix = kVaultGroupChatPrefix;

/// The vault id of group [groupId].
String groupVaultId(String groupId) => '$kGroupVaultPrefix$groupId';

/// Vault setting holding a create this device sent and has not seen answered
/// (sealed `{"v":1,"request":b64,"state":b64}`; the key holds no id).
const String kVaultSettingGroupPendingCreate = 'messages.groups.pendingCreate';

/// Prefix of the per-group vault setting holding pending sends whose MLS
/// ratchet already advanced locally.
const String kVaultSettingGroupPendingSendsPrefix =
    'messages.groups.pendingSends.';

const int _kMaxPendingSendsPerGroup = 32;

/// Prefixes of the per-group vault settings of a stopped group: the commit
/// this device cannot apply, the failures it will try again, and a reset it
/// sent without an answer.
const String kVaultSettingGroupRepairPrefix = 'messages.groups.repair.';
const String kVaultSettingGroupRetriesPrefix = 'messages.groups.retries.';
const String kVaultSettingGroupPendingResetPrefix =
    'messages.groups.pendingReset.';

/// Prefix of the per-group vault setting (sealed) with the newest page of its
/// thread as last read, so that it is drawn before the server answers.
const String kVaultSettingGroupPagePrefix = 'messages.groups.page.';

/// Retry counts kept per group; past it the oldest go (their next failure
/// counts from one again).
const int _kMaxRetriesPerGroup = 100;

/// [GroupStateStore] over the device's encrypted vault. [write] runs under the
/// vault session's write mutex (shared with the one-to-one pipeline) in one
/// vault transaction; every put must happen inside it.
class VaultGroupStateStore implements GroupStateStore {
  VaultGroupStateStore(this._session);

  final VaultSession _session;
  final Object _txKey = Object();

  SecureVault get _vault {
    final v = _session.vault;
    if (v == null) throw StateError('The vault is not ready.');
    return v;
  }

  VaultTx get _tx {
    final tx = Zone.current[_txKey];
    if (tx is! VaultTx) {
      throw StateError('A group store write outside write().');
    }
    return tx;
  }

  @override
  Future<T> write<T>(Future<T> Function() body) => _session.runWrite(
    (v) => v.transaction((tx) => runZoned(body, zoneValues: {_txKey: tx})),
  );

  @override
  Future<GroupDevice?> device() async {
    final v = _session.vault;
    if (v == null) return null;
    final id = await v.deviceId();
    final state = await v.deviceState();
    if (id == null || state == null) return null;
    return GroupDevice(id: id, state: state);
  }

  @override
  Future<void> putDeviceState(Uint8List state) => _tx.putDeviceState(state);

  @override
  Future<GroupLocal?> group(String groupId) async {
    final v = _vault;
    final id = groupVaultId(groupId);
    GroupRecord? rec;
    for (final g in await v.groups(id)) {
      if (rec == null || g.generation > rec.generation) rec = g;
    }
    if (rec == null) return null;
    final conv = await v.conversation(id);
    final pending = rec.pending;
    final after = conv?.afterPair;
    return GroupLocal(
      groupId: groupId,
      generation: rec.generation,
      epoch: rec.epoch,
      state: rec.state,
      // A mark of an older generation says nothing about this one.
      afterEpoch: after?.generation == rec.generation ? after!.epoch : 0,
      sinceToken: conv?.sync.sinceToken ?? '',
      pending: pending == null
          ? null
          : GroupPendingCommit(
              builtOn: pending.builtOn.epoch,
              commit: pending.commit,
            ),
    );
  }

  @override
  Future<void> putGroup(GroupLocal group) async {
    final tx = _tx;
    final id = groupVaultId(group.groupId);
    final pending = group.pending;
    await tx.putGroup(
      GroupRecord(
        conversationId: id,
        generation: group.generation,
        epoch: group.epoch,
        state: group.state,
        pending: pending == null
            ? null
            : PendingCommit(
                kind: PendingKind.change,
                builtOn: MlsPair(group.generation, pending.builtOn),
                commit: pending.commit,
              ),
      ),
    );
    for (final old in await _vault.groups(id)) {
      if (old.generation < group.generation) {
        await tx.deleteGroup(id, old.generation);
      }
    }
    final conv = await _vault.conversation(id);
    // The mark only ever moves on: writing the same one again is an error, and
    // most writes (every message) keep it.
    final after = MlsPair(group.generation, group.afterEpoch);
    if (group.afterEpoch > 0 && MlsPair.above(after, conv?.afterPair)) {
      await tx.setAfterPair(id, after);
    }
    final sync = conv?.sync ?? const ConversationSync();
    if (sync.sinceToken != group.sinceToken) {
      await tx.putConversationSync(
        id,
        sync.copyWith(sinceToken: group.sinceToken),
      );
    }
  }

  /// Only the MLS state goes: the decrypted history stays readable after a
  /// leave or a removal.
  @override
  Future<void> deleteGroup(String groupId) async {
    final tx = _tx;
    final id = groupVaultId(groupId);
    for (final g in await _vault.groups(id)) {
      await tx.deleteGroup(id, g.generation);
    }
    await putRepair(groupId, null);
    await putRetries(groupId, const {});
  }

  /// A setting's JSON object, or null when it is absent or unreadable.
  Future<Map<String, Object?>?> _json(String key) async {
    final raw = await _vault.setting(key);
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = jsonDecode(utf8.decode(raw)) as Map<String, Object?>;
      return m['v'] == 1 ? m : null;
    } on Object {
      return null;
    }
  }

  /// Writes [value] (null: nothing kept). An absent setting is not written.
  Future<void> _putJson(String key, Map<String, Object?>? value) async {
    if (value == null && ((await _vault.setting(key))?.isEmpty ?? true)) return;
    await _tx.putSetting(
      key,
      value == null
          ? Uint8List(0)
          : Uint8List.fromList(utf8.encode(jsonEncode({'v': 1, ...value}))),
    );
  }

  @override
  Future<GroupRepair?> repair(String groupId) async {
    final m = await _json('$kVaultSettingGroupRepairPrefix$groupId');
    final generation = m?['generation'];
    final epoch = m?['epoch'];
    if (m == null || generation is! int || epoch is! int) return null;
    return GroupRepair(
      generation: generation,
      epoch: epoch,
      senderId: m['sender'] as String? ?? '',
      senderDeviceId: m['device'] as String? ?? '',
      senderDeviceCode: m['code'] as String?,
      reported: m['reported'] == true,
    );
  }

  @override
  Future<void> putRepair(String groupId, GroupRepair? repair) => _putJson(
    '$kVaultSettingGroupRepairPrefix$groupId',
    repair == null
        ? null
        : {
            'generation': repair.generation,
            'epoch': repair.epoch,
            'sender': repair.senderId,
            'device': repair.senderDeviceId,
            'code': ?repair.senderDeviceCode,
            'reported': repair.reported,
          },
  );

  @override
  Future<Map<String, GroupRetry>> retries(String groupId) async {
    final items = (await _json(
      '$kVaultSettingGroupRetriesPrefix$groupId',
    ))?['items'];
    if (items is! Map<String, Object?>) return const {};
    return {
      for (final MapEntry(:key, :value) in items.entries)
        if (value case [final int count, final int at])
          key: GroupRetry(count: count, atMicros: at),
    };
  }

  @override
  Future<void> putRetries(
    String groupId,
    Map<String, GroupRetry> retries,
  ) async {
    final newest = retries.entries.toList()
      ..sort((a, b) => b.value.atMicros.compareTo(a.value.atMicros));
    await _putJson(
      '$kVaultSettingGroupRetriesPrefix$groupId',
      retries.isEmpty
          ? null
          : {
              'items': {
                for (final e in newest.take(_kMaxRetriesPerGroup))
                  e.key: [e.value.count, e.value.atMicros],
              },
            },
    );
  }

  @override
  Future<GroupPendingReset?> pendingReset(String groupId) async {
    final m = await _json('$kVaultSettingGroupPendingResetPrefix$groupId');
    if (m == null) return null;
    try {
      return GroupPendingReset(
        request: pb.ResetGroupEncryptionRequest.fromBuffer(
          base64Decode(m['request']! as String),
        ),
        state: base64Decode(m['state']! as String),
      );
    } on Object {
      return null; // unreadable: dropped, as an unreadable pending create
    }
  }

  @override
  Future<void> putPendingReset(String groupId, GroupPendingReset? pending) =>
      _putJson(
        '$kVaultSettingGroupPendingResetPrefix$groupId',
        pending == null
            ? null
            : {
                'request': base64Encode(pending.request.writeToBuffer()),
                'state': base64Encode(pending.state),
              },
      );

  @override
  Future<bool> hasMessage(String groupId, String messageId) =>
      _vault.hasMessage(groupVaultId(groupId), messageId);

  @override
  Future<GroupStoredMessage?> message(String groupId, String messageId) async {
    final m = await _vault.message(groupVaultId(groupId), messageId);
    return m == null ? null : _fromStored(groupId, m);
  }

  @override
  Future<void> deleteForMe(String groupId, String messageId) =>
      _tx.deleteMessageForMe(groupVaultId(groupId), messageId);

  @override
  Future<void> putMessage(GroupStoredMessage m) => _tx.putMessage(
    StoredMessage(
      conversationId: groupVaultId(m.groupId),
      messageId: m.messageId,
      createdAtMicros: m.createdAtMicros,
      mine: m.mine,
      state: switch (m.state) {
        GroupMessageLocalState.visible => StoredMessageState.visible,
        GroupMessageLocalState.removed => StoredMessageState.removed,
        GroupMessageLocalState.undecryptable =>
          StoredMessageState.undecryptable,
      },
      generation: m.generation,
      epoch: m.epoch,
      content: m.state == GroupMessageLocalState.visible ? m.content : null,
      check: m.check,
      senderDeviceId: m.senderDeviceId,
      editedAtMicros: m.editedAtMicros,
      controlKind: m.isReaction
          ? StoredMessageControlKind.reaction
          : m.isTimer
          ? StoredMessageControlKind.ttlUpdate
          : m.isPin
          ? StoredMessageControlKind.pin
          : StoredMessageControlKind.none,
      expiresAtMicros: m.state == GroupMessageLocalState.visible
          ? m.expiresAtMicros
          : null,
    ),
  );

  @override
  Future<void> putEdit(
    GroupEdit edit, {
    required bool Function(GroupStoredMessage target) allowed,
  }) async {
    final tx = _tx;
    final v = _vault;
    final id = groupVaultId(edit.groupId);
    final row = StoredMessage(
      conversationId: id,
      messageId: edit.messageId,
      createdAtMicros: edit.createdAtMicros,
      mine: edit.mine,
      state: StoredMessageState.visible,
      generation: edit.generation,
      epoch: edit.epoch,
      content: edit.content,
      senderDeviceId: edit.senderDeviceId,
      controlKind: StoredMessageControlKind.edit,
    );
    await tx.putMessage(row);
    final target = await v.message(id, edit.targetMessageId);
    if (target == null) {
      await MessageEdits.hold(tx, row, edit.targetMessageId);
    } else if (_editable(target) &&
        allowed(_fromStored(edit.groupId, target))) {
      await MessageEdits.apply(v, tx, target: target, edit: row);
    } else {
      await tx.wipeControl(id, edit.messageId);
    }
  }

  @override
  Future<void> applyWaitingEdits(
    String groupId,
    String messageId, {
    required bool Function(GroupStoredMessage target, GroupEdit edit) allowed,
  }) async {
    final tx = _tx;
    final v = _vault;
    final id = groupVaultId(groupId);
    for (final row in await v.controlsOf(
      id,
      messageId,
      state: StoredControlState.waiting,
    )) {
      final target = await v.message(id, messageId);
      if (target == null) return;
      final edit = _editOf(groupId, row);
      if (edit != null &&
          _editable(target) &&
          allowed(_fromStored(groupId, target), edit)) {
        await MessageEdits.apply(v, tx, target: target, edit: row);
      } else {
        await tx.wipeControl(id, row.messageId);
      }
    }
  }

  @override
  Future<List<GroupEdit>> edits(String groupId, String messageId) async => [
    for (final row in await MessageEdits.applied(
      _vault,
      groupVaultId(groupId),
      messageId,
    ))
      ?_editOf(groupId, row),
  ];

  @override
  Future<GroupStoredMessage?> newestTimer(String groupId) async {
    final rows = await _vault.messages(
      groupVaultId(groupId),
      limit: 1,
      onlyControlKind: StoredMessageControlKind.ttlUpdate,
    );
    return rows.isEmpty ? null : _fromStored(groupId, rows.single);
  }

  static bool _editable(StoredMessage m) =>
      m.state == StoredMessageState.visible &&
      m.kind == StoredMessageKind.message &&
      m.controlKind == StoredMessageControlKind.none;

  static GroupEdit? _editOf(String groupId, StoredMessage row) {
    final content = row.content;
    final target = row.targetMessageId;
    if (content == null || target == null) return null;
    return GroupEdit(
      groupId: groupId,
      messageId: row.messageId,
      targetMessageId: target,
      createdAtMicros: row.createdAtMicros,
      mine: row.mine,
      epoch: row.epoch,
      generation: row.generation,
      content: content,
      senderDeviceId: row.senderDeviceId,
    );
  }

  @override
  Future<int?> lastSelfUpdate(String groupId) async =>
      (await _vault.conversation(groupVaultId(groupId)))
          ?.sync
          .lastSelfUpdateAtMicros;

  @override
  Future<void> putLastSelfUpdate(String groupId, int micros) async {
    final id = groupVaultId(groupId);
    final sync =
        (await _vault.conversation(id))?.sync ?? const ConversationSync();
    await _tx.putConversationSync(
      id,
      sync.copyWith(lastSelfUpdateAtMicros: micros),
    );
  }

  @override
  Future<int> disappearingTtl(String groupId) async =>
      (await _vault.conversation(groupVaultId(groupId)))
          ?.sync
          .disappearingTtlSeconds ??
      0;

  @override
  Future<void> putDisappearingTtl(String groupId, int ttlSeconds) async {
    final id = groupVaultId(groupId);
    final sync =
        (await _vault.conversation(id))?.sync ?? const ConversationSync();
    if (sync.disappearingTtlSeconds == ttlSeconds) return;
    await _tx.putConversationSync(
      id,
      sync.copyWith(disappearingTtlSeconds: ttlSeconds),
    );
  }

  @override
  Future<List<GroupStoredMessage>> reactions(
    String groupId, {
    int limit = 500,
    MessageRowCache? cache,
  }) async => [
    for (final m in await _vault.messages(
      groupVaultId(groupId),
      limit: limit,
      onlyControlKind: StoredMessageControlKind.reaction,
      cache: cache,
    ))
      _fromStored(groupId, m),
  ];

  @override
  Future<List<GroupStoredMessage>> pins(
    String groupId, {
    int limit = 200,
  }) async => [
    for (final m in await _vault.messages(
      groupVaultId(groupId),
      limit: limit,
      onlyControlKind: StoredMessageControlKind.pin,
    ))
      _fromStored(groupId, m),
  ];

  @override
  Future<List<GroupStoredMessage>> messages(
    String groupId, {
    int limit = 50,
    MessageRowCache? cache,
  }) async => [
    for (final m in await _vault.messages(
      groupVaultId(groupId),
      limit: limit,
      cache: cache,
    ))
      _fromStored(groupId, m),
  ];

  @override
  Future<Map<String, GroupStoredMessage>> feedRows(
    String groupId,
    Iterable<String> messageIds, {
    MessageRowCache? cache,
  }) async => {
    for (final m in await _vault.messagesById(
      groupVaultId(groupId),
      messageIds,
      controlKinds: const {
        StoredMessageControlKind.none,
        StoredMessageControlKind.ttlUpdate,
      },
      cache: cache,
    ))
      m.messageId: _fromStored(groupId, m),
  };

  @override
  Future<Set<String>> editTargets(
    String groupId,
    Iterable<String> messageIds,
  ) async => {
    for (final m in await _vault.messagesById(
      groupVaultId(groupId),
      messageIds,
      controlKinds: const {StoredMessageControlKind.edit},
    ))
      ?m.targetMessageId,
  };

  @override
  Future<GroupPendingCreate?> pendingCreate() async {
    final raw = await _vault.setting(kVaultSettingGroupPendingCreate);
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = jsonDecode(utf8.decode(raw)) as Map<String, Object?>;
      if (m['v'] != 1) return null;
      return GroupPendingCreate(
        request: pb.CreateGroupRequest.fromBuffer(
          base64Decode(m['request']! as String),
        ),
        state: base64Decode(m['state']! as String),
      );
    } on Object {
      return null; // unreadable: dropped (the create is lost, never half-applied)
    }
  }

  @override
  Future<void> putPendingCreate(GroupPendingCreate? pending) => _tx.putSetting(
    kVaultSettingGroupPendingCreate,
    pending == null
        ? Uint8List(0)
        : Uint8List.fromList(
            utf8.encode(
              jsonEncode({
                'v': 1,
                'request': base64Encode(pending.request.writeToBuffer()),
                'state': base64Encode(pending.state),
              }),
            ),
          ),
  );

  String _pendingSendsKey(String groupId) =>
      '$kVaultSettingGroupPendingSendsPrefix$groupId';

  @override
  Future<List<GroupPendingSend>> pendingSends(String groupId) async {
    final raw = await _vault.setting(_pendingSendsKey(groupId));
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(utf8.decode(raw));
      if (decoded is! List) return const [];
      final out = <GroupPendingSend>[];
      for (final item in decoded) {
        if (item is! Map<String, Object?> || item['v'] != 1) continue;
        out.add(
          GroupPendingSend(
            idempotencyKey: item['key']! as String,
            ciphertextDigest: item['digest']! as String,
            content: base64Decode(item['content']! as String),
            epoch: (item['epoch']! as num).toInt(),
            senderDeviceId: base64Decode(item['device']! as String),
            control: item['control'] as bool? ?? false,
          ),
        );
      }
      return out;
    } on Object {
      return const [];
    }
  }

  Future<void> _writePendingSends(
    String groupId,
    List<GroupPendingSend> items,
  ) => _tx.putSetting(
    _pendingSendsKey(groupId),
    items.isEmpty
        ? Uint8List(0)
        : Uint8List.fromList(
            utf8.encode(
              jsonEncode([
                for (final s in items)
                  {
                    'v': 1,
                    'key': s.idempotencyKey,
                    'digest': s.ciphertextDigest,
                    'content': base64Encode(s.content),
                    'epoch': s.epoch,
                    'device': base64Encode(s.senderDeviceId),
                    'control': s.control,
                  },
              ]),
            ),
          ),
  );

  @override
  Future<void> putPendingSend(String groupId, GroupPendingSend send) async {
    final existing = await pendingSends(groupId);
    final next = [
      for (final s in existing)
        if (s.idempotencyKey != send.idempotencyKey) s,
      send,
    ];
    final trimmed = next.length > _kMaxPendingSendsPerGroup
        ? next.sublist(next.length - _kMaxPendingSendsPerGroup)
        : next;
    await _writePendingSends(groupId, trimmed);
  }

  @override
  Future<void> deletePendingSend(String groupId, String idempotencyKey) async {
    final existing = await pendingSends(groupId);
    final next = [
      for (final s in existing)
        if (s.idempotencyKey != idempotencyKey) s,
    ];
    if (next.length == existing.length) return;
    await _writePendingSends(groupId, next);
  }

  late final OutboxQuarantine _quarantine = OutboxQuarantine(session: _session);

  @override
  Future<GroupOutboxRead> outbox(String groupId) async {
    final v = _vault;
    final read = await v.outbox(conversationId: groupVaultId(groupId));
    final aside = read.unreadable.isEmpty
        ? const <String>{}
        : await _quarantine.setAside(v);
    return GroupOutboxRead(
      [
        for (final r in read.items)
          GroupOutboxRow(
            key: r.idempotencyKey,
            localId: r.localId,
            content: r.content,
            createdAtMicros: r.createdAtMicros,
            generation: r.generation,
            epoch: r.epoch,
            ciphertext: r.stage == OutboxStage.groupEncrypted
                ? r.ciphertext
                : null,
            reportCommitment: r.stage == OutboxStage.groupEncrypted
                ? r.reportCommitment
                : null,
            attempts: r.attempts,
            lastError: r.lastError,
          ),
      ],
      [
        for (final r in read.unreadable)
          (key: r.key, aside: aside.contains(r.key)),
      ],
    );
  }

  @override
  Future<void> reviewOutbox(String groupId) async {
    final v = _vault;
    final id = groupVaultId(groupId);
    final read = await v.outbox(conversationId: id);
    if (read.unreadable.isEmpty) return;
    await _quarantine.review(v, id, read.unreadable);
  }

  @override
  Future<List<String>> outboxGroups() async => [
    for (final id in await _vault.outboxGroupChats())
      id.substring(kGroupVaultPrefix.length),
  ];

  @override
  Future<void> putOutbox(String groupId, GroupOutboxRow row) => _tx.putOutbox(
    OutboxItem(
      idempotencyKey: row.key,
      localId: row.localId,
      expectedMessageId: expectedGroupMessageId(_vault.uid, groupId, row.key),
      conversationId: groupVaultId(groupId),
      generation: row.generation,
      epoch: row.epoch,
      ciphertext: row.ciphertext ?? Uint8List(0),
      reportCommitment: row.reportCommitment ?? Uint8List(0),
      content: row.content,
      createdAtMicros: row.createdAtMicros,
      stage: row.encrypted
          ? OutboxStage.groupEncrypted
          : OutboxStage.groupPlain,
      attempts: row.attempts,
      lastError: row.lastError,
    ),
  );

  @override
  Future<void> deleteOutbox(String key) async {
    await _tx.deleteOutbox(key);
    await OutboxQuarantine.forgetIn(_vault, _tx, key);
  }

  @override
  Future<void> clearOutbox(String groupId) async {
    final read = await _vault.outbox(conversationId: groupVaultId(groupId));
    for (final r in read.items) {
      await deleteOutbox(r.idempotencyKey);
    }
    for (final r in read.unreadable) {
      await deleteOutbox(r.key);
    }
  }

  @override
  Future<bool> confirmStored(String key) => _vault.confirmStored(key);

  @override
  Future<void> holdOutbox(String key, DateTime until, Duration delay) =>
      _tx.holdOutbox(key, until, delay);

  @override
  Future<Duration?> outboxHold(String key, DateTime now) async =>
      OutboxRetryHolds.decode(await _vault.setting(OutboxRetryHolds.settingKey))
          .remaining(key, now);

  static pb.ListGroupMessagesResponse? _pageOf(Uint8List? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final page = pb.ListGroupMessagesResponse.fromBuffer(raw);
      return page.hasGroup() && page.group.id.isNotEmpty ? page : null;
    } on Object {
      return null;
    }
  }

  @override
  Future<pb.ListGroupMessagesResponse?> page(String groupId) async {
    try {
      return _pageOf(
        await _vault.setting('$kVaultSettingGroupPagePrefix$groupId'),
      );
    } on VaultCorruptException {
      return null; // the next open reads it from the server
    }
  }

  @override
  Future<List<pb.Group>> pagedGroups() async => [
    for (final raw in (await _vault.settings(
      kVaultSettingGroupPagePrefix,
    )).values)
      ?_pageOf(raw)?.group,
  ];

  @override
  Future<void> putPage(pb.ListGroupMessagesResponse page) => _tx.putSetting(
    '$kVaultSettingGroupPagePrefix${page.group.id}',
    page.writeToBuffer(),
  );

  @override
  Future<void> deletePage(String groupId) =>
      _tx.deleteSettings('$kVaultSettingGroupPagePrefix$groupId');

  GroupStoredMessage _fromStored(String groupId, StoredMessage m) =>
      GroupStoredMessage(
        groupId: groupId,
        messageId: m.messageId,
        createdAtMicros: m.createdAtMicros,
        mine: m.mine,
        epoch: m.epoch,
        generation: m.generation,
        content: m.content,
        state: switch (m.state) {
          StoredMessageState.visible => GroupMessageLocalState.visible,
          StoredMessageState.undecryptable =>
            GroupMessageLocalState.undecryptable,
          _ => GroupMessageLocalState.removed,
        },
        check: m.check,
        senderDeviceId: m.senderDeviceId,
        editedAtMicros: m.editedAtMicros,
        originalContent: m.originalContent,
        isReaction: m.controlKind == StoredMessageControlKind.reaction,
        isPin: m.controlKind == StoredMessageControlKind.pin,
        isTimer: m.controlKind == StoredMessageControlKind.ttlUpdate,
        expiresAtMicros: m.expiresAtMicros,
        expired: m.deletedForMe,
      );
}
