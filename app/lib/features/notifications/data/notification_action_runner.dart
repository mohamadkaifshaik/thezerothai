import 'dart:async';

import '../../messages/domain/conversation_id.dart';
import 'local_message_notifier.dart';

/// Runs the Mark-as-read actions taken on Android message notifications
/// (queued natively by `MessageNotificationActionReceiver`, drained by
/// `PushCubit.resume`). Audit P0-2: they were queued and never run.
///
/// - Calls [markRead] once per conversation (several taps of the same
///   notification are one read); the native side already cancelled the
///   notification.
/// - A malformed conversation id is dropped. Each action runs on its own: one
///   failure never stops the others. Never throws.
class NotificationActionRunner {
  NotificationActionRunner({required this.markRead, this.onFailed});

  /// Marks [conversationId] read on the server.
  final Future<void> Function(String conversationId) markRead;

  /// Told about an action that could not run (no ids: the kind and the error
  /// only).
  final void Function(NotificationActionKind kind, Object? error)? onFailed;

  Future<void> run(List<PendingNotificationAction> actions) async {
    final read = {
      for (final action in actions)
        if (isConversationId(action.conversationId)) action.conversationId,
    };
    for (final id in read) {
      try {
        await markRead(id);
      } catch (error) {
        onFailed?.call(NotificationActionKind.markRead, error);
      }
    }
  }
}
