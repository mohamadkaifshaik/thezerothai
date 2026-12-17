import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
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

/// Top-level FCM background message handler registered via
/// `FirebaseMessaging.onBackgroundMessage`.
///
/// On Android, `TypeMessage` pushes arrive data-only (`Notification == null`)
/// so this isolate wakes to resolve sender/preview from the local vault and
/// post a native `MessagingStyle` notification with per-chat stacking,
/// Mark-as-Read, and Inline-Reply actions. Silent `message_sync` and
/// `message_read` nudges never display a banner.
/// Optional background vault preview resolver registered by the app shell
/// (acquires OS-level [VaultFileLock] with bounded timeout before reading or
/// advancing MLS state so foreground and background isolates never race).
///
/// It is asked for the pushed message itself ([messageId], 32 hex) and must
/// answer that message's text or null: never an older message's.
Future<DecryptedPushPreview?> Function(String conversationId, String messageId)?
backgroundPushPreviewResolver;

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // Firebase may already be initialized or unavailable in test/emulator runs.
  }
  await handleBackgroundMessageData(
    message.data,
    notifier: const MethodChannelLocalMessageNotifier(),
    decryptPreview: backgroundPushPreviewResolver,
  );
}

/// Pure, testable core of [firebaseMessagingBackgroundHandler].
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
