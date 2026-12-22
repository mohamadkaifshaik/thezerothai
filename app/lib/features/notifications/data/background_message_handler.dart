import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../messages/domain/conversation_id.dart';
import 'local_message_notifier.dart';
import 'push_messaging.dart';

/// Decrypted sender name and preview text resolved locally for a background
/// direct-message push. Never logged.
@immutable
class DecryptedPushPreview {
  const DecryptedPushPreview({
    this.senderName = '',
    this.preview = '',
    this.timestampMs,
  });

  final String senderName;
  final String preview;
  final int? timestampMs;
}

/// What a push that arrives in the background does (`onBackgroundPush` in
/// lib/app/ calls it from the isolate Android starts for it). A direct-message
/// push is data-only on Android, so that this can show the message itself.
///
/// - A `badge_sync` (the inbox was seen on another device) clears this
///   device's posted activity notifications.
/// - Drops other non-`message` pushes (including silent `message_sync` /
///   `message_read`) and malformed conversation IDs.
/// - Invokes [decryptPreview] with a bounded [timeout] so a locked or slow
///   vault never blocks notification delivery; falls back to generic copy
///   ("New message") on timeout or error.
Future<void> handleBackgroundMessageData(
  Map<String, dynamic> data, {
  required LocalMessageNotifier notifier,
  Future<DecryptedPushPreview?> Function(
    String conversationId,
    String messageId,
  )?
  decryptPreview,
  Duration timeout = const Duration(seconds: 6),
}) async {
  final msg = PushMessage.fromData(data);
  if (msg.isBadgeSync) {
    await notifier.cancelSocial();
    return;
  }
  // Only visible direct-message pushes show an OS notification.
  if (!msg.isMessage) return;
  if (!isConversationId(msg.conversationId)) return;

  DecryptedPushPreview? resolved;
  // Messaging 3.8: only a push that names its message (32 hex) is resolved;
  // without it the notification stays generic.
  if (decryptPreview != null && isConversationId(msg.messageId)) {
    try {
      resolved = await decryptPreview(
        msg.conversationId,
        msg.messageId,
      ).timeout(timeout);
    } catch (_) {
      resolved = null;
    }
  }
  await notifier.showMessage(
    conversationId: msg.conversationId,
    senderName: resolved?.senderName ?? '',
    preview: resolved?.preview ?? '',
    timestampMs: resolved?.timestampMs,
  );
}
