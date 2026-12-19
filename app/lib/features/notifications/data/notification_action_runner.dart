import 'dart:async';

import '../../messages/domain/conversation_id.dart';
import 'local_message_notifier.dart';

/// Runs the Mark-as-read and Inline-reply actions taken on Android message
/// notifications (queued natively by `MessageNotificationActionReceiver`,
/// drained by `PushCubit.resume`). Audit P0-2: they were queued and never run.
///
/// - A reply is handed to [reply] (the encrypted pipeline): never sent in the
///   clear here. A reply [reply] refuses is lost with its notification, as
///   the native side already showed it as sent; [onFailed] is told.
/// - Mark as read calls [markRead] once per conversation (several taps of the
///   same notification are one read); the native side already cancelled the
///   notification.
/// - A malformed conversation id is dropped. Each action runs on its own: one
///   failure never stops the others. Never throws.
class NotificationActionRunner {
  NotificationActionRunner({
    required this.reply,
    required this.markRead,
    this.onFailed,
  });

  /// Sends [text] to [conversationId] through the encrypted pipeline; true
  /// when it was accepted (queued on this device).
  final Future<bool> Function(String conversationId, String text) reply;

  /// Marks [conversationId] read on the server.
  final Future<void> Function(String conversationId) markRead;

  /// Told about an action that could not run (no text or ids: the kind and
  /// the error only).
  final void Function(NotificationActionKind kind, Object? error)? onFailed;

  Future<void> run(List<PendingNotificationAction> actions) async {
    final read = <String>{};
    final ordered = [...actions]..sort((a, b) => a.atMs.compareTo(b.atMs));
    for (final action in ordered) {
      if (!isConversationId(action.conversationId)) continue;
      switch (action.kind) {
        case NotificationActionKind.inlineReply:
          final text = action.text.trim();
          if (text.isEmpty) continue;
          try {
            if (!await reply(action.conversationId, text)) {
              onFailed?.call(action.kind, null);
            }
          } catch (error) {
            onFailed?.call(action.kind, error);
          }
          // Replying from the notification also reads the conversation.
          read.add(action.conversationId);
        case NotificationActionKind.markRead:
          read.add(action.conversationId);
      }
    }
    for (final id in read) {
      try {
        await markRead(id);
      } catch (error) {
        onFailed?.call(NotificationActionKind.markRead, error);
      }
    }
  }
}
