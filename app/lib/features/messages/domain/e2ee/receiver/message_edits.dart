import 'dart:typed_data';

import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;

/// Edits and deletes that wait for their message: at most this many from one
/// device in one conversation, and this many in one conversation.
const int kMaxWaitingControlsPerSender = 64;
const int kMaxWaitingControlsPerConversation = 256;

/// How long one waits, from the server's time of the control: the server keeps
/// ciphertext 30 days, so a message that has not come by then never will.
const Duration kWaitingControlTtl = Duration(days: 30);

/// What one-to-one and group chats share about edits: the message as first
/// received is kept beside the shown text, at most [kMaxEditsPerMessage] edits
/// apply (the first by the server's time, then by message id), and a control
/// that arrives before its message waits, within limits. Who may edit what is
/// the caller's to decide. Everything runs in the caller's transaction, on
/// rows already stored with [VaultTx.putMessage].
abstract final class MessageEdits {
  /// The clear id a control is counted under ('' when the device is unknown).
  static String senderKey(Uint8List? deviceId) =>
      deviceId == null ? '' : vaultDeviceIdHex(deviceId);

  /// Keeps the stored [control] until [targetMessageId] arrives.
  static Future<void> hold(
    VaultTx tx,
    StoredMessage control,
    String targetMessageId,
  ) async {
    final sender = senderKey(control.senderDeviceId);
    await tx.markControl(
      control.conversationId,
      control.messageId,
      targetMessageId: targetMessageId,
      controlSender: sender,
      controlState: StoredControlState.waiting,
      pendingUntilMicros:
          control.createdAtMicros + kWaitingControlTtl.inMicroseconds,
    );
    await tx.capWaiting(
      control.conversationId,
      sender,
      perSender: kMaxWaitingControlsPerSender,
      perConversation: kMaxWaitingControlsPerConversation,
    );
  }

  /// The edits that apply to [messageId], oldest first.
  static Future<List<StoredMessage>> applied(
    SecureVault vault,
    String conversationId,
    String messageId,
  ) async => [
    for (final c in await vault.controlsOf(
      conversationId,
      messageId,
      state: StoredControlState.done,
    ))
      if (c.editSlot != null) c,
  ];

  /// Applies the stored [edit] to the stored visible [target], which its
  /// sender may edit. False when five earlier edits already apply: the row
  /// then keeps no text.
  ///
  /// The outcome does not depend on the order edits arrive in: the first five
  /// by [StoredMessage.sortKey] apply and the last of those is shown.
  static Future<bool> apply(
    SecureVault vault,
    VaultTx tx, {
    required StoredMessage target,
    required StoredMessage edit,
  }) async {
    final conversationId = target.conversationId;
    final before = await applied(vault, conversationId, target.messageId);
    if (before.any((e) => e.messageId == edit.messageId)) return true;
    final all = [...before, edit]
      ..sort((a, b) => a.sortKey.compareTo(b.sortKey));
    final freed = <int>{};
    if (all.length > kMaxEditsPerMessage) {
      final last = all.removeLast();
      await tx.wipeControl(conversationId, last.messageId);
      if (last.messageId == edit.messageId) {
        // A version 3 app, which had no limit, may be showing it.
        if (target.editedAtMicros == edit.createdAtMicros) {
          await _show(tx, target, all.last);
        }
        return false;
      }
      freed.add(last.editSlot!);
    }
    final taken = {
      for (final e in before)
        if (!freed.contains(e.editSlot)) e.editSlot,
    };
    var slot = 1;
    while (taken.contains(slot)) {
      slot++;
    }
    await tx.markControl(
      conversationId,
      edit.messageId,
      targetMessageId: target.messageId,
      controlSender: senderKey(edit.senderDeviceId),
      editSlot: slot,
      expiresAtMicros: target.expiresAtMicros,
    );

    // A version 3 app applied a later edit that is not linked yet
    // (`ControlRepair` goes oldest first): what it shows stays.
    final showing = target.editedAtMicros;
    final later =
        showing != null &&
        showing > all.last.createdAtMicros &&
        !before.any((e) => e.createdAtMicros == showing);
    if (!later) await _show(tx, target, all.last);
    return true;
  }

  /// Makes [target] show the text of [edit].
  static Future<void> _show(
    VaultTx tx,
    StoredMessage target,
    StoredMessage edit,
  ) async {
    final text = editTextOf(edit.content);
    final base = target.originalContent ?? target.content;
    if (text == null || base == null) return;
    // Only the text changes: every other field stays, one this build does not
    // know included.
    final updated = pb.MessageContent.fromBuffer(base)
      ..mergeFromMessage(pb.MessageContent(text: text));
    await tx.putMessage(
      StoredMessage(
        conversationId: target.conversationId,
        messageId: target.messageId,
        createdAtMicros: target.createdAtMicros,
        mine: target.mine,
        state: target.state,
        generation: target.generation,
        epoch: target.epoch,
        content: updated.writeToBuffer(),
        check: target.check,
        kind: target.kind,
        senderDeviceId: target.senderDeviceId,
        deletedForMe: target.deletedForMe,
        editedAtMicros: edit.createdAtMicros,
        expiresAtMicros: target.expiresAtMicros,
        deliveryState: target.deliveryState,
        deliveredAtMicros: target.deliveredAtMicros,
        seenAtMicros: target.seenAtMicros,
        // Not when a version 3 app edited it: what it first said is lost, and
        // an edited text must never pass for it.
        originalContent:
            target.originalContent ??
            (target.editedAtMicros == null ? target.content : null),
      ),
    );
  }

  /// The new text an edit's stored [content] carries, or null.
  static String? editTextOf(Uint8List? content) {
    if (content == null) return null;
    try {
      final c = pb.MessageContent.fromBuffer(content);
      return c.hasEdit() ? c.edit.newText : null;
    } on Object {
      return null;
    }
  }
}
