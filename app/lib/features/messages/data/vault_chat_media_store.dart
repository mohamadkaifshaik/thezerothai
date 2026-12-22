import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;

import '../../../core/vault/secure_vault.dart';
import '../../../core/vault/vault_session.dart';
import '../domain/chat_images.dart' show ChatScope;
import '../domain/chat_media_store.dart';
import '../groups/data/vault_group_state_store.dart' show groupVaultId;

/// The most room the kept files take: the oldest go first. A browser gives a
/// site much less than a phone gives an app.
const int kMaxKeptChatMediaBytes = kIsWeb ? 128 << 20 : 512 << 20;

/// [ChatMediaStore] in the user's vault (`vault_media`).
class VaultChatMediaStore implements ChatMediaStore {
  VaultChatMediaStore(
    this._session, {
    DateTime Function() now = DateTime.now,
    this.maxBytes = kMaxKeptChatMediaBytes,
  }) : _now = now;

  final VaultSession _session;
  final DateTime Function() _now;
  final int maxBytes;

  static String _vaultId(ChatScope scope) =>
      scope.conversationId ?? groupVaultId(scope.groupId!);

  static ChatScope _scope(String vaultId) =>
      vaultId.startsWith(kVaultGroupChatPrefix)
      ? ChatScope.group(vaultId.substring(kVaultGroupChatPrefix.length))
      : ChatScope.conversation(vaultId);

  Future<void> _write(Future<void> Function(VaultTx tx) body) =>
      _session.runWrite((v) => v.transaction(body));

  @override
  Future<Uint8List?> read(String objectId, {int part = 0}) async =>
      _session.vault?.mediaPart(objectId, part);

  @override
  Future<void> keep(
    ChatScope scope,
    String messageId,
    String objectId,
    Uint8List sealed, {
    int part = 0,
  }) => _write(
    (tx) => tx.putMediaPart(
      _vaultId(scope),
      messageId,
      objectId,
      part: part,
      bytes: sealed,
      storedAtMicros: _now().microsecondsSinceEpoch,
    ),
  );

  @override
  Future<List<StoredChatMediaSend>> sends() async => [
    for (final s in await _session.vault?.mediaSends() ?? const [])
      StoredChatMediaSend(
        localId: s.localId,
        scope: _scope(s.conversationId),
        createdAt: DateTime.fromMicrosecondsSinceEpoch(s.createdAtMicros),
        content: s.content,
      ),
  ];

  @override
  Future<void> putSend(StoredChatMediaSend send, List<Uint8List> parts) =>
      _write(
        (tx) => tx.putMediaSend(
          StoredMediaSend(
            localId: send.localId,
            conversationId: _vaultId(send.scope),
            createdAtMicros: send.createdAt.microsecondsSinceEpoch,
            content: send.content,
          ),
          parts,
        ),
      );

  @override
  Future<void> nameSend(String localId, String objectId, Uint8List content) =>
      _write((tx) => tx.nameMediaSend(localId, objectId, content));

  @override
  Future<void> deleteSend(String localId) =>
      _write((tx) => tx.deleteMediaSend(localId));

  @override
  Future<void> sweep() => _write((tx) => tx.sweepMedia(maxBytes: maxBytes));
}
