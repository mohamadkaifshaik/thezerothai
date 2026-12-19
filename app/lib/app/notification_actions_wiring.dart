import 'package:uuid/uuid.dart';

import '../features/messages/data/messaging_repository.dart';
import '../features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import '../features/notifications/data/notification_action_runner.dart';

/// The runner for Android message-notification actions (audit P0-2), over the
/// app's messaging. An inline reply goes through the encrypted pipeline only:
/// with no pipeline, or a conversation the pipeline does not know as
/// encrypted, the reply is refused rather than sent in the clear.
NotificationActionRunner notificationActionRunner({
  required EncryptedMessaging? encrypted,
  required MessagingRepository messaging,
  Uuid uuid = const Uuid(),
}) => NotificationActionRunner(
  reply: (conversationId, text) async {
    if (encrypted == null || !encrypted.hasLocal(conversationId)) return false;
    final outcome = await encrypted.send(
      to: ThreadRef.conversation(conversationId),
      localId: uuid.v4(),
      text: text,
    );
    return outcome.kind == SendOutcomeKind.queued;
  },
  markRead: (conversationId) => messaging.markConversationRead(
    idempotencyKey: uuid.v4(),
    conversationId: conversationId,
  ),
);
