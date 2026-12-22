import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/receiver/message_edits.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';

/// Maximum allowed disappearing-message TTL (90 days, the longest timer offered).
const int kMaxDisappearingTtlSeconds = 90 * 24 * 60 * 60;

/// The settings a version 3 app kept early deletes in, one per message and
/// never removed. Version 4 keeps them as waiting control rows; `ControlRepair`
/// removes what a version 3 app wrote.
const String kLegacyPendingDeletePrefix = 'messages.e2ee.pending_delete.';

/// Outcome of applying an encrypted MLS control message inside a [VaultTx].
class ControlApplyResult {
  const ControlApplyResult({
    required this.applied,
    required this.controlKind,
    this.rejectedReason,
  });

  /// True when the control message mutated local vault state (or stored a
  /// deferred tombstone).
  final bool applied;

  /// One of [StoredMessageControlKind].
  final int controlKind;

  /// Non-null when rejected (e.g., author mismatch on DELETE/EDIT).
  final String? rejectedReason;
}

/// Zero-trust processor for decrypted E2EE MLS control messages (`DELETE`,
/// `EDIT`, `RECEIPT`, `TTL_UPDATE`) running inside a single [VaultTx].
abstract final class MlsControlProcessor {
  /// Applies the control [row], stored in [tx] already: [content] is its
  /// content, and `row.mine` the side MLS authenticated it as coming from. An
  /// edit or a delete waits in its row while its message is not here, an edit
  /// keeps its own text there, and a refused edit leaves none.
  static Future<ControlApplyResult> apply({
    required SecureVault vault,
    required VaultTx tx,
    required StoredMessage row,
    required pb.MessageContent content,
  }) async {
    final type = resolveEnvelopeType(content);
    switch (type) {
      case pb.MessageContentType.MESSAGE_CONTENT_TYPE_DELETE:
        return _applyDelete(
          vault: vault,
          tx: tx,
          row: row,
          delete: content.delete,
        );
      case pb.MessageContentType.MESSAGE_CONTENT_TYPE_RECEIPT:
        return _applyReceipt(
          tx: tx,
          conversationId: row.conversationId,
          createdAtMicros: row.createdAtMicros,
          senderMine: row.mine,
          receipt: content.receipt,
        );
      case pb.MessageContentType.MESSAGE_CONTENT_TYPE_TTL_UPDATE:
        return _applyTtlUpdate(
          vault: vault,
          tx: tx,
          row: row,
          ttlUpdate: content.ttlUpdate,
        );
      case pb.MessageContentType.MESSAGE_CONTENT_TYPE_EDIT:
        return _applyEdit(vault: vault, tx: tx, row: row, edit: content.edit);
      default:
        return const ControlApplyResult(
          applied: false,
          controlKind: StoredMessageControlKind.none,
        );
    }
  }

  /// Applies the controls that waited for the just stored [message]: a delete
  /// of its author's first (nothing else then matters), else its edits, oldest
  /// first. One that may not touch it is dropped.
  static Future<void> applyWaiting({
    required SecureVault vault,
    required VaultTx tx,
    required StoredMessage message,
  }) async {
    final id = message.conversationId;
    final waiting = await vault.controlsOf(
      id,
      message.messageId,
      state: StoredControlState.waiting,
    );
    if (waiting.isEmpty) return;
    for (final w in waiting) {
      if (w.controlKind != StoredMessageControlKind.delete) continue;
      await tx.markControl(id, w.messageId, targetMessageId: message.messageId);
      if (w.mine == message.mine &&
          message.state != StoredMessageState.removed) {
        await tx.setMessageState(
          id,
          message.messageId,
          StoredMessageState.removed,
        );
        return;
      }
    }
    for (final w in waiting) {
      if (w.controlKind != StoredMessageControlKind.edit) continue;
      final target = await vault.message(id, message.messageId);
      if (_editRefusal(target, w) != null) {
        await tx.wipeControl(id, w.messageId);
      } else {
        await MessageEdits.apply(vault, tx, target: target!, edit: w);
      }
    }
  }

  static Future<ControlApplyResult> _applyDelete({
    required SecureVault vault,
    required VaultTx tx,
    required StoredMessage row,
    required pb.MessageDelete delete,
  }) async {
    ControlApplyResult answer(bool applied, [String? reason]) =>
        ControlApplyResult(
          applied: applied,
          controlKind: StoredMessageControlKind.delete,
          rejectedReason: reason,
        );
    final targetId = delete.targetMessageId;
    if (targetId.isEmpty) return answer(false, 'empty_target_id');
    final target = await vault.message(row.conversationId, targetId);
    if (target == null) {
      await MessageEdits.hold(tx, row, targetId);
      return answer(true);
    }
    await tx.markControl(
      row.conversationId,
      row.messageId,
      targetMessageId: targetId,
      controlSender: MessageEdits.senderKey(row.senderDeviceId),
    );
    // Zero-trust author verification: MLS-authenticated side must match original author.
    if (target.mine != row.mine) return answer(false, 'author_mismatch');
    if (target.state == StoredMessageState.removed) return answer(false);
    await tx.setMessageState(
      row.conversationId,
      targetId,
      StoredMessageState.removed,
    );
    return answer(true);
  }

  static Future<ControlApplyResult> _applyReceipt({
    required VaultTx tx,
    required String conversationId,
    required int createdAtMicros,
    required bool senderMine,
    required pb.MessageReceipt receipt,
  }) async {
    // Only peer receipts advance our outgoing messages' delivery/read status.
    if (senderMine) {
      return const ControlApplyResult(
        applied: false,
        controlKind: StoredMessageControlKind.receipt,
      );
    }
    final int targetState;
    if (receipt.kind == pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_DELIVERED) {
      targetState = StoredMessageDeliveryState.delivered;
    } else if (receipt.kind ==
        pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_READ) {
      targetState = StoredMessageDeliveryState.seen;
    } else {
      return const ControlApplyResult(
        applied: false,
        controlKind: StoredMessageControlKind.receipt,
        rejectedReason: 'unknown_receipt_kind',
      );
    }
    var any = false;
    for (final id in receipt.messageIds) {
      if (id.isEmpty) continue;
      await tx.advanceDeliveryState(
        conversationId,
        id,
        deliveryState: targetState,
        timestampMicros: createdAtMicros,
      );
      any = true;
    }
    if (receipt.watermarkUnixMs > Int64.ZERO) {
      await tx.advanceDeliveryStateUpTo(
        conversationId,
        upToCreatedAtMicros: receipt.watermarkUnixMs.toInt() * 1000,
        deliveryState: targetState,
        timestampMicros: createdAtMicros,
      );
      any = true;
    }
    return ControlApplyResult(
      applied: any,
      controlKind: StoredMessageControlKind.receipt,
    );
  }

  static Future<ControlApplyResult> _applyTtlUpdate({
    required SecureVault vault,
    required VaultTx tx,
    required StoredMessage row,
    required pb.MessageTtlUpdate ttlUpdate,
  }) async {
    final conversationId = row.conversationId;
    final rawTtl = ttlUpdate.ttlSeconds.toInt();
    final clamped = rawTtl <= 0
        ? 0
        : (rawTtl > kMaxDisappearingTtlSeconds
              ? kMaxDisappearingTtlSeconds
              : rawTtl);
    // The newest change wins, whatever order they arrive in ([row] itself is
    // stored already).
    final newest = await vault.messages(
      conversationId,
      limit: 1,
      onlyControlKind: StoredMessageControlKind.ttlUpdate,
    );
    if (newest.isEmpty || newest.single.sortKey.compareTo(row.sortKey) <= 0) {
      final existing = await vault.conversation(conversationId);
      final sync = existing?.sync ?? const ConversationSync();
      await tx.putConversationSync(
        conversationId,
        sync.copyWith(disappearingTtlSeconds: clamped),
      );
    }
    // Insert a visible system notice so both peers see the disappearing timer change.
    final sysContent = SystemLineContent(
      line: SystemLine.disappearingTimerChanged,
      side: row.mine ? MemberSide.mine : MemberSide.theirs,
    ).encode();
    await tx.putMessage(
      StoredMessage(
        conversationId: conversationId,
        messageId: 'sys_ttl_${row.messageId}',
        createdAtMicros: row.createdAtMicros,
        mine: row.mine,
        state: StoredMessageState.visible,
        generation: 0,
        epoch: 0,
        content: sysContent,
        kind: StoredMessageKind.system,
      ),
    );
    return const ControlApplyResult(
      applied: true,
      controlKind: StoredMessageControlKind.ttlUpdate,
    );
  }

  static Future<ControlApplyResult> _applyEdit({
    required SecureVault vault,
    required VaultTx tx,
    required StoredMessage row,
    required pb.MessageEdit edit,
  }) async {
    ControlApplyResult answer(bool applied, [String? reason]) =>
        ControlApplyResult(
          applied: applied,
          controlKind: StoredMessageControlKind.edit,
          rejectedReason: reason,
        );
    Future<ControlApplyResult> refuse(String reason) async {
      await tx.wipeControl(row.conversationId, row.messageId);
      return answer(false, reason);
    }

    final targetId = edit.targetMessageId;
    if (targetId.isEmpty) return refuse('empty_target_id');
    // An edit that does not match its own commitment could not be reported.
    if (row.check != StoredMessageCheck.ok) return refuse('unverified');
    final target = await vault.message(row.conversationId, targetId);
    if (target == null) {
      await MessageEdits.hold(tx, row, targetId);
      return answer(false, 'target_missing');
    }
    final reason = _editRefusal(target, row);
    if (reason != null) return refuse(reason);
    return await MessageEdits.apply(vault, tx, target: target, edit: row)
        ? answer(true)
        : answer(false, 'edit_limit');
  }

  /// Why the stored [edit] may not change [target], or null when it may.
  static String? _editRefusal(StoredMessage? target, StoredMessage edit) {
    if (target == null ||
        target.state != StoredMessageState.visible ||
        target.kind != StoredMessageKind.message ||
        target.controlKind != StoredMessageControlKind.none) {
      return 'target_missing';
    }
    if (target.mine != edit.mine) return 'author_mismatch';
    // The sender offers an edit for 15 minutes; a later one (a changed
    // client, a long delay in flight) is not applied. Five minutes of slack
    // for clocks and queues.
    if (edit.createdAtMicros - target.createdAtMicros > kMaxEditAgeMicros) {
      return 'edit_window';
    }
    if (target.content == null) return 'empty_content';
    return null;
  }
}

/// The oldest message an edit still applies to: the 15-minute edit window
/// plus five minutes of slack.
const int kMaxEditAgeMicros = 20 * 60 * 1000000;

/// Applies MLS control payloads (`DELETE`, `EDIT`, `RECEIPT`, `TTL_UPDATE`)
/// and disappearing-message expiration metadata before persisting [row] in [tx].
/// Shared by the receiver (every decrypted row) and the sender (the own row
/// the server just accepted), so an own control applies on this device too.
Future<void> putMessageApplyingControls(
  SecureVault vault,
  VaultTx tx,
  String conversationId,
  StoredMessage row,
) async {
  final raw = row.content;
  if (row.kind != StoredMessageKind.message) {
    await tx.putMessage(row);
    return;
  }
  pb.MessageContent? parsed;
  if (row.state == StoredMessageState.visible &&
      raw != null &&
      row.check != StoredMessageCheck.undecodable) {
    try {
      parsed = pb.MessageContent.fromBuffer(raw);
    } catch (_) {
      parsed = null;
    }
  }
  if (parsed != null && isControlEnvelope(parsed)) {
    final controlKind = controlKindForEnvelope(parsed);
    final known = controlKind != StoredMessageControlKind.unknown;
    final control = StoredMessage(
      conversationId: row.conversationId,
      messageId: row.messageId,
      createdAtMicros: row.createdAtMicros,
      mine: row.mine,
      // A control of a type this build does not know is only remembered, so it
      // is not fetched again.
      state: known ? row.state : StoredMessageState.removed,
      generation: row.generation,
      epoch: row.epoch,
      content: known ? raw : null,
      check: known ? row.check : StoredMessageCheck.ok,
      kind: row.kind,
      senderDeviceId: row.senderDeviceId,
      controlKind: controlKind,
    );
    await tx.putMessage(control);
    if (!known) return;
    await MlsControlProcessor.apply(
      vault: vault,
      tx: tx,
      row: control,
      content: parsed,
    );
    return;
  }
  final expiresAtMicros = parsed == null
      ? null
      : resolveExpiresAtMicros(parsed, createdAtMicros: row.createdAtMicros);
  final stored = expiresAtMicros == null
      ? row
      : StoredMessage(
          conversationId: row.conversationId,
          messageId: row.messageId,
          createdAtMicros: row.createdAtMicros,
          mine: row.mine,
          state: row.state,
          generation: row.generation,
          epoch: row.epoch,
          content: row.content,
          check: row.check,
          kind: row.kind,
          senderDeviceId: row.senderDeviceId,
          deletedForMe: row.deletedForMe,
          editedAtMicros: row.editedAtMicros,
          expiresAtMicros: expiresAtMicros,
          deliveryState: row.deliveryState,
          deliveredAtMicros: row.deliveredAtMicros,
          seenAtMicros: row.seenAtMicros,
          controlKind: row.controlKind,
        );
  await tx.putMessage(stored);
  await MlsControlProcessor.applyWaiting(vault: vault, tx: tx, message: stored);
}
