import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/core/vault/vault_session.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;

import '../conversation/conversation_locks.dart';
import '../receiver/mls_control_processor.dart';

/// Puts right what a version 3 app left in the vault. Runs at every open: the
/// app can be rolled back to version 3 and come forward again at any time
/// (`kVaultSchemaVersion`).
///
/// A version 3 app stores an edit or a delete without saying which message it
/// is about, forgets an edit that came before its message, keeps early deletes
/// in settings that are never removed, and leaves the original text and the
/// edits of a message behind when the message expires or is deleted. So:
///
/// 1. every such edit and delete is linked to its message and applied by
///    today's rules (or waits, or is dropped);
/// 2. a control that waited for a message a version 3 app stored is applied;
/// 3. leftover text and the old settings are wiped.
///
/// Each step can be interrupted: the next open goes on. With nothing to do it
/// only reads clear columns.
class ControlRepair {
  ControlRepair({
    required VaultSession session,
    required ConversationLocks locks,
    required void Function(String conversationId) onChanged,
  }) : _session = session,
       _locks = locks,
       _onChanged = onChanged;

  final VaultSession _session;
  final ConversationLocks _locks;
  final void Function(String conversationId) _onChanged;

  static const int _batch = 100;

  /// Repairs [vault] while it is the open one and [live].
  Future<void> run(SecureVault vault, {required bool Function() live}) async {
    bool stopped() => !live() || !identical(_session.vault, vault);

    // 1. Unlinked rows. Every pass links or wipes each row it read, so the
    // read empties; [seen] stops it if one ever did not.
    final seen = <String>{};
    while (!stopped()) {
      final rows = [
        for (final r in await vault.unlinkedControls(limit: _batch))
          if (seen.add('${r.conversationId}/${r.messageId}')) r,
      ];
      if (rows.isEmpty) break;
      for (final row in rows) {
        if (stopped()) return;
        await _write(vault, row.conversationId, (tx) => _link(vault, tx, row));
      }
    }

    // 2. Waiting for a message that is here.
    if (stopped()) return;
    for (final t in await vault.waitingWithTarget()) {
      if (stopped()) return;
      // A group's edits are bound to its members' devices, which only the
      // group's own sync knows: they run out with their time.
      if (t.conversationId.startsWith('grp:')) continue;
      await _write(vault, t.conversationId, (tx) async {
        final message = await vault.message(t.conversationId, t.messageId);
        if (message == null) return;
        await MlsControlProcessor.applyWaiting(
          vault: vault,
          tx: tx,
          message: message,
        );
      });
    }

    // 3. Leftovers.
    if (stopped()) return;
    await _session.runWrite((v) async {
      if (!identical(v, vault)) return;
      await v.transaction((tx) async {
        await tx.wipeLeftoverEdits();
        await tx.deleteSettings(kLegacyPendingDeletePrefix);
      });
    });
  }

  Future<void> _write(
    SecureVault vault,
    String conversationId,
    Future<void> Function(VaultTx tx) body,
  ) async {
    await _locks.run(conversationId, () async {
      await _session.runWrite((v) async {
        if (!identical(v, vault)) return;
        await v.transaction(body);
      });
    });
    _onChanged(conversationId);
  }

  /// A row that cannot be read as an edit or a delete says nothing about any
  /// message: it keeps no content.
  Future<void> _link(SecureVault vault, VaultTx tx, StoredMessage row) async {
    pb.MessageContent? content;
    final raw = row.content;
    if (raw != null) {
      try {
        content = pb.MessageContent.fromBuffer(raw);
      } on Object {
        content = null;
      }
    }
    final target = switch (row.controlKind) {
      StoredMessageControlKind.edit => content?.edit.targetMessageId,
      _ => content?.delete.targetMessageId,
    };
    if (content == null || target == null || target.isEmpty) {
      await tx.wipeControl(row.conversationId, row.messageId);
      return;
    }
    await MlsControlProcessor.apply(
      vault: vault,
      tx: tx,
      row: row,
      content: content,
    );
  }
}
