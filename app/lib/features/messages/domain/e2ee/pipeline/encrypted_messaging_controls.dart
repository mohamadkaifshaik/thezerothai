part of 'encrypted_messaging_impl.dart';

/// The longest a message stays editable here (the plaintext server's window).
const Duration _kEditWindow = Duration(minutes: 15);

/// Message controls (edit, delete for everyone, delete for me, the
/// disappearing timer) of [EncryptedMessagingImpl]. An edit, a delete and a
/// timer go out as control messages through the sender's queue (in order
/// with the texts, inside the encryption); they apply on this device once
/// the server holds them, as on the peer's devices.
extension _Controls on EncryptedMessagingImpl {
  /// A local id for a control row (never shown), also the idempotency key of
  /// the server's own delete: the server takes only `[A-Za-z0-9_-]`, so the
  /// base64 padding is left out.
  String _controlLocalId() {
    final bytes = List<int>.generate(16, (_) => _handles.nextInt(256));
    return 'ctl-${base64Url.encode(bytes).replaceAll('=', '')}';
  }

  /// The caller's own delivered visible message [messageId], or null.
  Future<StoredMessage?> _ownDelivered(
    PipelineParts parts,
    String conversationId,
    String messageId,
  ) async {
    if (!isConversationId(conversationId) || !isConversationId(messageId)) {
      return null;
    }
    final row = await parts.vault.message(conversationId, messageId);
    if (row == null ||
        !row.mine ||
        row.kind != StoredMessageKind.message ||
        row.state != StoredMessageState.visible ||
        row.deletedForMe ||
        row.content == null) {
      return null;
    }
    return row;
  }

  /// Queues [control] for [conversationId] while the chat can be written to.
  Future<MessageControlResult> _enqueueControl(
    PipelineParts parts,
    String conversationId,
    pb.MessageContent control,
  ) async {
    if (_pipeline.deviceKeys.stopsPipeline) {
      return MessageControlResult.unavailable;
    }
    await parts.sender.enqueue(
      localId: _controlLocalId(),
      conversationId: conversationId,
      text: '',
      control: control,
    );
    return MessageControlResult.done;
  }

  Future<MessageControlResult> _react(
    String conversationId,
    String messageId,
    String emoji, {
    required bool remove,
  }) async => !remove && !validReactionEmoji(emoji)
      ? MessageControlResult.unavailable
      : _aboutShown(
          conversationId,
          messageId,
          MlsEnvelopeBuilder.reaction(
            targetMessageId: messageId,
            emoji: remove ? '' : emoji,
            remove: remove,
            reportKey: const [],
          ),
        );

  Future<MessageControlResult> _pin(
    String conversationId,
    String messageId, {
    required bool pinned,
  }) => _aboutShown(
    conversationId,
    messageId,
    MlsEnvelopeBuilder.pin(
      targetMessageId: messageId,
      pinned: pinned,
      reportKey: const [],
    ),
  );

  /// Queues [control] about [messageId] while that message is here to be seen.
  Future<MessageControlResult> _aboutShown(
    String conversationId,
    String messageId,
    pb.MessageContent control,
  ) async {
    final parts = _pipeline.parts;
    if (parts == null ||
        !isConversationId(conversationId) ||
        !isConversationId(messageId)) {
      return MessageControlResult.unavailable;
    }
    try {
      final row = await parts.vault.message(conversationId, messageId);
      if (row == null ||
          row.kind != StoredMessageKind.message ||
          row.controlKind != StoredMessageControlKind.none ||
          row.state != StoredMessageState.visible ||
          row.deletedForMe) {
        return MessageControlResult.unavailable;
      }
      return await _enqueueControl(parts, conversationId, control);
    } on Object catch (e, s) {
      if (EncryptedMessagingImpl._isBug(e)) {
        control.hasPin()
            ? _pipeline.reportPortError('port.pin', s)
            : _pipeline.reportPortError('port.react', s);
      }
      return MessageControlResult.unavailable;
    }
  }

  /// One batched receipt from [_receipts]: an encrypted RECEIPT control
  /// through the sender's queue. Never for a request the person has not
  /// accepted (no read or delivered signal to a stranger), nor while the
  /// pipeline is stopped.
  /// Whether the receipt needs no other try: its row is in the queue, or it is
  /// one that is never sent. False keeps it for later ([ReceiptCoordinator]).
  Future<bool> _sendReceipt(
    String conversationId,
    pb.MessageReceiptKind kind,
    List<String> messageIds,
    int watermarkUnixMs,
  ) async {
    final parts = _pipeline.parts;
    if (parts == null) return false;
    if (!isConversationId(conversationId)) return true;
    try {
      if (await parts.unacceptedIncoming(conversationId)) return true;
      await _enqueueControl(
        parts,
        conversationId,
        MlsEnvelopeBuilder.receipt(
          kind: kind,
          reportKey: const [],
          messageIds: messageIds,
          watermarkUnixMs: watermarkUnixMs,
        ),
      );
      return true;
    } on Object catch (e, s) {
      final bug = EncryptedMessagingImpl._isBug(e);
      if (bug) _pipeline.reportPortError('port.sendReceipt', s);
      return bug; // it would fail the same way every time
    }
  }

  Future<MessageControlResult> _editMessage(
    String conversationId,
    String messageId,
    String text,
  ) async {
    final next = text.trim();
    if (next.isEmpty) return MessageControlResult.unavailable;
    // Throws ArgumentError over the limit, as send does.
    encodeMessageContent(
      text: next,
      sharedPostId: '',
      reportKey: Uint8List(kReportKeyBytes),
    );
    final parts = _pipeline.parts;
    if (parts == null) return MessageControlResult.unavailable;
    try {
      final row = await _ownDelivered(parts, conversationId, messageId);
      if (row == null) return MessageControlResult.unavailable;
      final sent = DateTime.fromMicrosecondsSinceEpoch(
        row.createdAtMicros,
        isUtc: true,
      );
      if (_pipeline.now().difference(sent) >= _kEditWindow) {
        return MessageControlResult.tooLate;
      }
      if (await _editsOf(parts, conversationId, messageId) >=
          kMaxEditsPerMessage) {
        return MessageControlResult.editLimit;
      }
      return await _enqueueControl(
        parts,
        conversationId,
        MlsEnvelopeBuilder.edit(
          targetMessageId: messageId,
          newText: next,
          reportKey: const [],
        ),
      );
    } on Object catch (e, s) {
      if (EncryptedMessagingImpl._isBug(e)) {
        _pipeline.reportPortError('port.editMessage', s);
      }
      return MessageControlResult.unavailable;
    }
  }

  /// The edits of [messageId] that apply or are still on their way out.
  Future<int> _editsOf(
    PipelineParts parts,
    String conversationId,
    String messageId,
  ) async {
    final applied = await MessageEdits.applied(
      parts.vault,
      conversationId,
      messageId,
    );
    var count = applied.length;
    final read = await parts.vault.outbox(conversationId: conversationId);
    for (final item in read.items) {
      try {
        final edit = pb.MessageContent.fromBuffer(item.content).edit;
        if (edit.targetMessageId == messageId) count++;
      } on Object {
        // Not an edit this build wrote.
      }
    }
    return count;
  }

  Future<MessageControlResult> _deleteForEveryone(
    String conversationId,
    String messageId,
  ) async {
    final parts = _pipeline.parts;
    if (parts == null) return MessageControlResult.unavailable;
    try {
      final row = await _ownDelivered(parts, conversationId, messageId);
      if (row == null) return MessageControlResult.unavailable;
      final out = await _enqueueControl(
        parts,
        conversationId,
        MlsEnvelopeBuilder.deleteForEveryone(
          targetMessageId: messageId,
          reportKey: const [],
        ),
      );
      if (out != MessageControlResult.done) return out;
      // The server's copy goes too, so a device that has not fetched it
      // yet never reads it. Best effort: the delete control already
      // removes it on every device that did.
      try {
        await _pipeline.messaging.tombstoneOwnMessage(
          idempotencyKey: _controlLocalId(),
          conversationId: conversationId,
          messageId: messageId,
        );
      } on AppException {
        // The control still applies everywhere it is delivered.
      }
      return out;
    } on Object catch (e, s) {
      if (EncryptedMessagingImpl._isBug(e)) {
        _pipeline.reportPortError('port.deleteForEveryone', s);
      }
      return MessageControlResult.unavailable;
    }
  }

  Future<bool> _deleteForMe(String conversationId, String messageId) async {
    final parts = _pipeline.parts;
    if (parts == null || !isConversationId(conversationId)) return false;
    try {
      var done = false;
      await _session.runWrite((v) async {
        if (!identical(v, parts.vault)) return;
        final row = await v.message(conversationId, messageId);
        if (row == null || row.deletedForMe) return;
        await v.transaction(
          (tx) => tx.deleteMessageForMe(conversationId, messageId),
        );
        done = true;
      });
      if (done) _onChanged(conversationId);
      return done;
    } on Object catch (e, s) {
      if (EncryptedMessagingImpl._isBug(e)) {
        _pipeline.reportPortError('port.deleteForMe', s);
      }
      return false;
    }
  }

  Future<int> _disappearingTimer(String conversationId) async {
    final parts = _pipeline.parts;
    if (parts == null || !isConversationId(conversationId)) return 0;
    try {
      return (await parts.vault.conversation(conversationId))
              ?.sync
              .disappearingTtlSeconds ??
          0;
    } on Object catch (e, s) {
      if (EncryptedMessagingImpl._isBug(e)) {
        _pipeline.reportPortError('port.disappearingTimer', s);
      }
      return 0;
    }
  }

  Future<MessageControlResult> _setDisappearingTimer(
    String conversationId,
    int ttlSeconds,
  ) async {
    final parts = _pipeline.parts;
    if (parts == null ||
        !isConversationId(conversationId) ||
        ttlSeconds < 0 ||
        ttlSeconds > kMaxDisappearingTtlSeconds) {
      return MessageControlResult.unavailable;
    }
    try {
      return await _enqueueControl(
        parts,
        conversationId,
        MlsEnvelopeBuilder.ttlUpdate(
          ttlSeconds: ttlSeconds,
          reportKey: const [],
        ),
      );
    } on Object catch (e, s) {
      if (EncryptedMessagingImpl._isBug(e)) {
        _pipeline.reportPortError('port.setDisappearingTimer', s);
      }
      return MessageControlResult.unavailable;
    }
  }
}
