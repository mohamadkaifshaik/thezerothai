import 'push_messaging.dart' show PushMessage;
import 'service_worker_push_stub.dart'
    if (dart.library.js_interop) 'service_worker_push_web.dart';

/// The silent nudges web/firebase-messaging-sw.js passes on to the open tabs
/// (`tellClients`): a sync or read of a chat, and a badge seen elsewhere.
/// Firebase's own foreground stream never has them, because the worker is
/// ours. Empty outside a browser.
Stream<PushMessage> serviceWorkerPushes() => serviceWorkerMessages()
    .map(pushFromServiceWorker)
    .where((m) => m != null)
    .cast<PushMessage>();

/// [data] as a push, or null when the worker did not send it as one.
PushMessage? pushFromServiceWorker(Object? data) {
  if (data is! Map || data['source'] != 'dzeroth-push') return null;
  final type = data['type'];
  if (type is! String || type.isEmpty) return null;
  final conversation = data['conversationId'];
  return PushMessage(
    type: type,
    conversationId: conversation is String ? conversation : '',
  );
}
