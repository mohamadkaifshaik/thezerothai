import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../../../core/crypto/mls_pair.dart';
import '../../../../core/vault/secure_vault.dart';
import '../../../../core/vault/vault_session.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../domain/group_crypto.dart' show kGroupGeneration;
import '../../domain/e2ee/receiver/message_edits.dart';
import '../domain/group_crypto_ports.dart';

/// The prefix of a group chat's id in the device's encrypted storage. One-to-one
/// conversation ids are 32 lower-case hex, so the two never meet, and
/// `SecureVault.groupConversationIds` leaves these out: the one-to-one
/// pipeline never walks a group chat.
const String kGroupVaultPrefix = 'grp:';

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
    final rec = await v.group(id, kGroupGeneration);
    if (rec == null) return null;
    final conv = await v.conversation(id);
    final pending = rec.pending;
    return GroupLocal(
      groupId: groupId,
      epoch: rec.epoch,
      state: rec.state,
      afterEpoch: conv?.afterPair?.epoch ?? 0,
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
        generation: kGroupGeneration,
        epoch: group.epoch,
        state: group.state,
        pending: pending == null
            ? null
            : PendingCommit(
                kind: PendingKind.change,
                builtOn: MlsPair(kGroupGeneration, pending.builtOn),
                commit: pending.commit,
              ),
      ),
    );
    if (group.afterEpoch > 0) {
      await tx.setAfterPair(id, MlsPair(kGroupGeneration, group.afterEpoch));
    }
    final conv = await _vault.conversation(id);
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
  Future<void> deleteGroup(String groupId) =>
      _tx.deleteGroup(groupVaultId(groupId), kGroupGeneration);

  @override
  Future<bool> hasMessage(String groupId, String messageId) =>
      _vault.hasMessage(groupVaultId(groupId), messageId);

  @override
  Future<GroupStoredMessage?> message(String groupId, String messageId) async {
    final m = await _vault.message(groupVaultId(groupId), messageId);
    return m == null ? null : _fromStored(groupId, m);
  }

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
      generation: kGroupGeneration,
      epoch: m.epoch,
      content: m.state == GroupMessageLocalState.visible ? m.content : null,
      check: m.check,
      senderDeviceId: m.senderDeviceId,
      editedAtMicros: m.editedAtMicros,
      controlKind: m.isReaction
          ? StoredMessageControlKind.reaction
          : m.isTimer
          ? StoredMessageControlKind.ttlUpdate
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
      generation: kGroupGeneration,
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
  }) async => [
    for (final m in await _vault.messages(
      groupVaultId(groupId),
      limit: limit,
      onlyControlKind: StoredMessageControlKind.reaction,
    ))
      _fromStored(groupId, m),
  ];

  @override
  Future<List<GroupStoredMessage>> messages(
    String groupId, {
    int limit = 50,
  }) async => [
    for (final m in await _vault.messages(groupVaultId(groupId), limit: limit))
      _fromStored(groupId, m),
  ];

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

  GroupStoredMessage _fromStored(String groupId, StoredMessage m) =>
      GroupStoredMessage(
        groupId: groupId,
        messageId: m.messageId,
        createdAtMicros: m.createdAtMicros,
        mine: m.mine,
        epoch: m.epoch,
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
        isTimer: m.controlKind == StoredMessageControlKind.ttlUpdate,
        expiresAtMicros: m.expiresAtMicros,
        expired: m.deletedForMe,
      );
}
