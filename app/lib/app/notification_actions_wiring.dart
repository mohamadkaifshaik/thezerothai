import 'package:uuid/uuid.dart';

import '../features/messages/data/messaging_repository.dart';
import '../features/notifications/data/notification_action_runner.dart';

/// The runner for Android message-notification actions (audit P0-2), over the
/// app's messaging.
NotificationActionRunner notificationActionRunner({
  required MessagingRepository messaging,
  Uuid uuid = const Uuid(),
}) => NotificationActionRunner(
  markRead: (conversationId) => messaging.markConversationRead(
    idempotencyKey: uuid.v4(),
    conversationId: conversationId,
  ),
);
