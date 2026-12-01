import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Kind of user action taken directly from an OS message notification.
enum NotificationActionKind { markRead, inlineReply }

/// One queued action captured natively by `MessageNotificationActionReceiver`
/// (Mark as Read or Inline Reply) waiting to be executed by Flutter.
@immutable
class PendingNotificationAction {
  const PendingNotificationAction({
    required this.kind,
    required this.conversationId,
    this.text = '',
    this.atMs = 0,
  });

  final NotificationActionKind kind;
  final String conversationId;
  final String text;
  final int atMs;

  static PendingNotificationAction? fromMap(Map<Object?, Object?> raw) {
    final action = raw['action'];
    final convId = raw['conversationId'];
    if (action is! String || convId is! String || convId.isEmpty) return null;
    final kind = switch (action) {
      'mark_read' => NotificationActionKind.markRead,
      'inline_reply' => NotificationActionKind.inlineReply,
      _ => null,
    };
    if (kind == null) return null;
    final text = raw['text'] is String ? raw['text'] as String : '';
    final atMs = raw['atMs'] is int ? raw['atMs'] as int : 0;
    return PendingNotificationAction(
      kind: kind,
      conversationId: convId,
      text: text,
      atMs: atMs,
    );
  }
}

/// Platform seam for posting and managing native per-conversation
/// MessagingStyle notifications. Behind an interface so tests never touch
/// platform channels.
abstract interface class LocalMessageNotifier {
  Future<void> showMessage({
    required String conversationId,
    required String senderName,
    required String preview,
    int? timestampMs,
  });

  Future<void> cancelConversation(String conversationId);

  Future<List<PendingNotificationAction>> takePendingActions();
}

/// [LocalMessageNotifier] over the native Android `dzeroth/local_notifications`
/// MethodChannel (`MessageNotificationChannel.kt`). No-op on non-Android.
class MethodChannelLocalMessageNotifier implements LocalMessageNotifier {
  const MethodChannelLocalMessageNotifier({
    MethodChannel channel = const MethodChannel('dzeroth/local_notifications'),
  }) : _channel = channel;

  final MethodChannel _channel;

  bool get _supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<void> showMessage({
    required String conversationId,
    required String senderName,
    required String preview,
    int? timestampMs,
  }) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>('showMessageNotification', {
        'conversationId': conversationId,
        'senderName': senderName,
        'preview': preview,
        'timestampMs': timestampMs ?? DateTime.now().millisecondsSinceEpoch,
      });
    } on MissingPluginException {
      // Background isolate without MainActivity channel attached.
    } on PlatformException {
      // Best-effort OS notification; never crash the background handler.
    }
  }

  @override
  Future<void> cancelConversation(String conversationId) async {
    if (!_supported) return;
    try {
      await _channel.invokeMethod<void>('cancelConversation', conversationId);
    } on MissingPluginException {
      // Ignore when channel is not registered.
    } on PlatformException {
      // Best effort.
    }
  }

  @override
  Future<List<PendingNotificationAction>> takePendingActions() async {
    if (!_supported) return const [];
    try {
      final raw = await _channel.invokeMethod<List<Object?>>(
        'takePendingActions',
      );
      if (raw == null || raw.isEmpty) return const [];
      return [
        for (final entry in raw)
          if (entry is Map<Object?, Object?>)
            ?PendingNotificationAction.fromMap(entry),
      ];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }
}
