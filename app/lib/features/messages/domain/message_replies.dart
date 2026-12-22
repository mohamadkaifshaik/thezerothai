import 'conversation_id.dart';
import 'e2ee/pipeline/encrypted_messaging.dart';
import 'e2ee/sender/message_content_codec.dart' show MessageCheck;

/// Server feature flag for replies in encrypted one-to-one chats, per caller:
/// whether the app offers to start one. A received reply shows what it replies
/// to whatever the flag says.
const kFeatureDmReplies = 'dm_replies';

const kReplyLabel = 'Reply';
const kReplyingToYourself = 'Replying to yourself';
String replyingTo(String name) => 'Replying to $name';

/// The two lines of a quote whose original can't be shown.
const kReplyOriginal = 'Original message';
const kReplyOriginalGone = 'No longer in this chat';

/// Said when the original is further up than one tap loads.
const kReplyTooFarBack = 'That message is too far back. Scroll up to find it.';

/// Said when the chat turned out not to be encrypted: a plaintext message has
/// no place for what it replies to.
const kRepliesEncryptedOnly = 'Replies can be sent only in encrypted chats.';

/// Whether [message] can be replied to: a readable message both sides have.
bool canReplyTo(DecryptedMessage message) =>
    message.state == EncryptedMessageState.visible &&
    message.check == MessageCheck.ok &&
    message.progress == SendProgress.delivered &&
    isConversationId(message.id);

/// The message of [entries] a reply to [messageId] is about, or null when it
/// is not there to reply to (any more).
DecryptedMessage? replyTarget(Iterable<ThreadEntry> entries, String messageId) {
  if (messageId.isEmpty) return null;
  for (final e in entries) {
    if (e is DecryptedMessage && e.id == messageId) {
      return canReplyTo(e) ? e : null;
    }
  }
  return null;
}
