import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';

/// Pinned chats a person can have, conversations and groups together: the
/// server's own limit, which also decides.
const int kMaxPinnedChats = 5;

/// A change to what a person keeps for themselves about one chat
/// (`UpdateChatSettings`); a null field is kept.
class ChatSettingsChange {
  const ChatSettingsChange({this.pinned, this.archived, this.mute});

  final bool? pinned;
  final bool? archived;
  final ChatMute? mute;

  /// The request, for a conversation or a group.
  pb.UpdateChatSettingsRequest request({
    required String idempotencyKey,
    String conversationId = '',
    String groupId = '',
  }) {
    final out = pb.UpdateChatSettingsRequest(
      idempotencyKey: idempotencyKey,
      conversationId: conversationId,
      groupId: groupId,
    );
    if (pinned != null) out.pinned = pinned!;
    if (archived != null) out.archived = archived!;
    if (mute != null) out.mute = mute!;
    return out;
  }

  /// [old] as the server will answer it, to show before it does. Pinning takes
  /// a chat out of the archive and archiving unpins it, as on the server.
  pb.ChatSettings applied(pb.ChatSettings old) {
    final out = old.deepCopy();
    if (pinned != null) out.pinned = pinned!;
    if (archived != null) out.archived = archived!;
    if (pinned ?? false) out.archived = false;
    if (archived ?? false) out.pinned = false;
    if (mute != null) {
      // The end of a timed mute is the server's to say.
      out
        ..muted = mute != ChatMute.CHAT_MUTE_OFF
        ..clearMutedUntil();
    }
    return out;
  }
}

/// Whether [settings] mute the chat at [now].
bool chatMuted(pb.ChatSettings settings, DateTime now) =>
    settings.muted &&
    (!settings.hasMutedUntil() ||
        settings.mutedUntil.toDateTime().isAfter(now));
