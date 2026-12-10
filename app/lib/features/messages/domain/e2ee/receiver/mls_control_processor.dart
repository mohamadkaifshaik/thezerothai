import 'dart:convert';
import 'dart:typed_data';

import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';

/// Maximum allowed disappearing-message TTL (90 days, the longest timer offered).
const int kMaxDisappearingTtlSeconds = 90 * 24 * 60 * 60;

/// Setting key prefix for out-of-order DELETE control messages whose target
/// message has not yet been decrypted/stored.
String pendingDeleteSettingKey(String conversationId, String targetMessageId) =>
    'messages.e2ee.pending_delete.$conversationId.$targetMessageId';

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
  /// Applies [content] (authenticated by MLS as coming from [senderMine]) to
  /// [vault]/[tx] for [conversationId]. Returns [ControlApplyResult].
  ///
  /// Also checks whether a regular incoming visible message has a pending
  /// out-of-order delete tombstone via [consumePendingDeleteIfAuthorized].
  static Future<ControlApplyResult> apply({
    required SecureVault vault,
    required VaultTx tx,
    required String conversationId,
    required String messageId,
    required int createdAtMicros,
    required bool senderMine,
    required pb.MessageContent content,
  }) async {
    final type = resolveEnvelopeType(content);
    switch (type) {
      case pb.MessageContentType.MESSAGE_CONTENT_TYPE_DELETE:
        return _applyDelete(
          vault: vault,
          tx: tx,
          conversationId: conversationId,
          senderMine: senderMine,
          delete: content.delete,
        );
      case pb.MessageContentType.MESSAGE_CONTENT_TYPE_RECEIPT:
        return _applyReceipt(
          tx: tx,
          conversationId: conversationId,
          createdAtMicros: createdAtMicros,
          senderMine: senderMine,
          receipt: content.receipt,
        );
      case pb.MessageContentType.MESSAGE_CONTENT_TYPE_TTL_UPDATE:
        return _applyTtlUpdate(
          vault: vault,
          tx: tx,
          conversationId: conversationId,
          messageId: messageId,
          createdAtMicros: createdAtMicros,
          senderMine: senderMine,
          ttlUpdate: content.ttlUpdate,
        );
      case pb.MessageContentType.MESSAGE_CONTENT_TYPE_EDIT:
        return _applyEdit(
          vault: vault,
          tx: tx,
          conversationId: conversationId,
          createdAtMicros: createdAtMicros,
          senderMine: senderMine,
          edit: content.edit,
        );
      default:
        return const ControlApplyResult(
          applied: false,
          controlKind: StoredMessageControlKind.none,
        );
    }
  }

  /// Checks if an out-of-order `DELETE` control message previously arrived for
  /// [messageId] from the same side ([messageMine]). If so, returns true so the
  /// caller stores a `removed` tombstone instead of visible plaintext.
  static Future<bool> consumePendingDeleteIfAuthorized({
    required SecureVault vault,
    required String conversationId,
    required String messageId,
    required bool messageMine,
  }) async {
    final key = pendingDeleteSettingKey(conversationId, messageId);
    final raw = await vault.setting(key);
    if (raw == null || raw.isEmpty) return false;
    try {
      final decoded = jsonDecode(utf8.decode(raw)) as Map<String, Object?>;
      final pendingMine = decoded['mine'] as bool?;
      if (pendingMine == null) return false;
      return pendingMine == messageMine;
    } catch (_) {
      return false;
    }
  }

  static Future<ControlApplyResult> _applyDelete({
    required SecureVault vault,
    required VaultTx tx,
    required String conversationId,
    required bool senderMine,
    required pb.MessageDelete delete,
  }) async {
    final targetId = delete.targetMessageId;
    if (targetId.isEmpty) {
      return const ControlApplyResult(
        applied: false,
        controlKind: StoredMessageControlKind.delete,
        rejectedReason: 'empty_target_id',
      );
    }
    final target = await vault.message(conversationId, targetId);
    if (target == null) {
      // Out-of-order delete: record sealed pending tombstone bound to sender side.
      final payload = Uint8List.fromList(
        utf8.encode(jsonEncode({'mine': senderMine})),
      );
      await tx.putSetting(
        pendingDeleteSettingKey(conversationId, targetId),
        payload,
      );
      return const ControlApplyResult(
        applied: true,
        controlKind: StoredMessageControlKind.delete,
      );
    }
    // Zero-trust author verification: MLS-authenticated side must match original author.
    if (target.mine != senderMine) {
      return const ControlApplyResult(
        applied: false,
        controlKind: StoredMessageControlKind.delete,
        rejectedReason: 'author_mismatch',
      );
    }
    if (target.state == StoredMessageState.removed) {
      return const ControlApplyResult(
        applied: false,
        controlKind: StoredMessageControlKind.delete,
      );
    }
    await tx.setMessageState(
      conversationId,
      targetId,
      StoredMessageState.removed,
    );
    return const ControlApplyResult(
      applied: true,
      controlKind: StoredMessageControlKind.delete,
    );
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
    required String conversationId,
    required String messageId,
    required int createdAtMicros,
    required bool senderMine,
    required pb.MessageTtlUpdate ttlUpdate,
  }) async {
    final rawTtl = ttlUpdate.ttlSeconds.toInt();
    final clamped = rawTtl <= 0
        ? 0
        : (rawTtl > kMaxDisappearingTtlSeconds
              ? kMaxDisappearingTtlSeconds
              : rawTtl);
    final existing = await vault.conversation(conversationId);
    final sync = existing?.sync ?? const ConversationSync();
    await tx.putConversationSync(
      conversationId,
      sync.copyWith(disappearingTtlSeconds: clamped),
    );
    // Insert a visible system notice so both peers see the disappearing timer change.
    final sysContent = SystemLineContent(
      line: SystemLine.disappearingTimerChanged,
      side: senderMine ? MemberSide.mine : MemberSide.theirs,
    ).encode();
    await tx.putMessage(
      StoredMessage(
        conversationId: conversationId,
        messageId: 'sys_ttl_$messageId',
        createdAtMicros: createdAtMicros,
        mine: senderMine,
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
    required String conversationId,
    required int createdAtMicros,
    required bool senderMine,
    required pb.MessageEdit edit,
  }) async {
    final targetId = edit.targetMessageId;
    if (targetId.isEmpty) {
      return const ControlApplyResult(
        applied: false,
        controlKind: StoredMessageControlKind.edit,
        rejectedReason: 'empty_target_id',
      );
    }
    final target = await vault.message(conversationId, targetId);
    if (target == null || target.state != StoredMessageState.visible) {
      return const ControlApplyResult(
        applied: false,
        controlKind: StoredMessageControlKind.edit,
        rejectedReason: 'target_missing',
      );
    }
    if (target.mine != senderMine) {
      return const ControlApplyResult(
        applied: false,
        controlKind: StoredMessageControlKind.edit,
        rejectedReason: 'author_mismatch',
      );
    }
    // The sender offers an edit for 15 minutes; a later one (a changed
    // client, a long delay in flight) is not applied. Five minutes of slack
    // for clocks and queues.
    if (createdAtMicros - target.createdAtMicros > kMaxEditAgeMicros) {
      return const ControlApplyResult(
        applied: false,
        controlKind: StoredMessageControlKind.edit,
        rejectedReason: 'edit_window',
      );
    }
    final rawBytes = target.content;
    if (rawBytes == null) {
      return const ControlApplyResult(
        applied: false,
        controlKind: StoredMessageControlKind.edit,
        rejectedReason: 'empty_content',
      );
    }
    final parsed = pb.MessageContent.fromBuffer(rawBytes);
    final updated = pb.MessageContent(
      text: edit.newText,
      sharedPostId: parsed.sharedPostId,
      reportKey: parsed.reportKey,
      replyToMessageId: parsed.replyToMessageId,
      schemaVersion: parsed.schemaVersion,
      type: parsed.type,
      ttlSeconds: parsed.ttlSeconds,
      expiresAtUnixMs: parsed.expiresAtUnixMs,
      media: parsed.hasMedia() ? parsed.media : null,
    );
    await tx.putMessage(
      StoredMessage(
        conversationId: target.conversationId,
        messageId: target.messageId,
        createdAtMicros: target.createdAtMicros,
        mine: target.mine,
        state: StoredMessageState.visible,
        generation: target.generation,
        epoch: target.epoch,
        content: Uint8List.fromList(updated.writeToBuffer()),
        check: target.check,
        kind: target.kind,
        senderDeviceId: target.senderDeviceId,
        deletedForMe: target.deletedForMe,
        editedAtMicros: createdAtMicros,
        expiresAtMicros: target.expiresAtMicros,
        deliveryState: target.deliveryState,
        deliveredAtMicros: target.deliveredAtMicros,
        seenAtMicros: target.seenAtMicros,
      ),
    );
    return const ControlApplyResult(
      applied: true,
      controlKind: StoredMessageControlKind.edit,
    );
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
  if (row.state != StoredMessageState.visible ||
      row.kind != StoredMessageKind.message ||
      raw == null ||
      row.check == StoredMessageCheck.undecodable) {
    await tx.putMessage(row);
    return;
  }
  pb.MessageContent parsed;
  try {
    parsed = pb.MessageContent.fromBuffer(raw);
  } catch (_) {
    await tx.putMessage(row);
    return;
  }
  if (isControlEnvelope(parsed)) {
    final controlKind = controlKindForEnvelope(parsed);
    await MlsControlProcessor.apply(
      vault: vault,
      tx: tx,
      conversationId: conversationId,
      messageId: row.messageId,
      createdAtMicros: row.createdAtMicros,
      senderMine: row.mine,
      content: parsed,
    );
    await tx.putMessage(
      StoredMessage(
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
        controlKind: controlKind,
      ),
    );
    return;
  }
  final pendingDelete =
      await MlsControlProcessor.consumePendingDeleteIfAuthorized(
        vault: vault,
        conversationId: conversationId,
        messageId: row.messageId,
        messageMine: row.mine,
      );
  if (pendingDelete) {
    await tx.putMessage(
      StoredMessage(
        conversationId: row.conversationId,
        messageId: row.messageId,
        createdAtMicros: row.createdAtMicros,
        mine: row.mine,
        state: StoredMessageState.removed,
        generation: row.generation,
        epoch: row.epoch,
        content: null,
        kind: row.kind,
        senderDeviceId: row.senderDeviceId,
      ),
    );
    return;
  }
  final expiresAtMicros = resolveExpiresAtMicros(
    parsed,
    createdAtMicros: row.createdAtMicros,
  );
  if (expiresAtMicros == null && row.expiresAtMicros == null) {
    await tx.putMessage(row);
    return;
  }
  await tx.putMessage(
    StoredMessage(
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
      expiresAtMicros: expiresAtMicros ?? row.expiresAtMicros,
      deliveryState: row.deliveryState,
      deliveredAtMicros: row.deliveredAtMicros,
      seenAtMicros: row.seenAtMicros,
      controlKind: row.controlKind,
    ),
  );
}
