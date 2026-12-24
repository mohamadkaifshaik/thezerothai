import 'package:material_ui/material_ui.dart';

import '../../../../core/session/user_ids.dart' show kUnavailableAccountName;
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../../profile/presentation/bloc/user_summary_cubit.dart';
import '../../domain/e2ee/pipeline/encrypted_messaging.dart'
    show ConversationPreview, PreviewKind;
import '../e2ee/encryption_copy.dart';
import 'chat_row_actions.dart';
import 'inbox_chat_row.dart';

/// Text shown for a last message that has no text (tombstones).
const kConversationDeletedSnippet = 'Message deleted';
const kConversationRemovedSnippet = 'This message was removed';

/// The preview of a message that shares a post and carries no caption.
const kConversationSharedPostSnippet = 'Shared a post';

/// The prefix of a snippet the caller sent.
const kConversationSelfPrefix = 'You: ';

/// The second line of a row: the preview text with the "You: " prefix for the
/// caller's own messages, or the tombstone text. Empty when there is no
/// preview yet.
///
/// An encrypted row (the server marks its last message encrypted, or
/// [knownEncrypted]: the vault or the sticky cached marker knows it) takes its
/// line ONLY from [preview], whatever snippet the server sent, and is never
/// blank: without a preview it is [kEncryptedPlaceholderText]. Any other row
/// ignores [preview].
String conversationSnippet(
  pb.Conversation conversation, {
  ConversationPreview? preview,
  bool knownEncrypted = false,
}) {
  if (knownEncrypted ||
      (conversation.hasLastMessage() && conversation.lastMessage.encrypted)) {
    return _encryptedSnippet(preview);
  }
  if (!conversation.hasLastMessage()) return '';
  final last = conversation.lastMessage;
  final text = switch (last.state) {
    MessageState.MESSAGE_STATE_DELETED_ACCOUNT => kConversationDeletedSnippet,
    // An unsent message's preview carries the server's own line ("Message
    // deleted"); a moderation removal has none.
    MessageState.MESSAGE_STATE_REMOVED =>
      last.snippet.isNotEmpty ? last.snippet : kConversationRemovedSnippet,
    // The snippet of a share is the sender's own text: a caption, or the post
    // link when there is none. The link is replaced; the post's text is never
    // in the preview (it must not outlive a delete or a protect).
    _ when last.sharedPost && _isBareLink(last.snippet) =>
      kConversationSharedPostSnippet,
    _ => last.snippet,
  };
  if (text.isEmpty) return '';
  return last.fromSelf ? '$kConversationSelfPrefix$text' : text;
}

/// The line of an encrypted row from the port's [preview] (memory only). The
/// "You: " prefix is added when the preview is the caller's own, never for
/// `generic` and never for `undecryptable` (the pipeline gives an undecryptable
/// row a side only for a lost own send, so the side is not relied on there).
String _encryptedSnippet(ConversationPreview? preview) {
  if (preview == null) return kEncryptedPlaceholderText;
  final text = switch (preview.kind) {
    PreviewKind.text =>
      preview.text.isEmpty ? kEncryptedPlaceholderText : preview.text,
    PreviewKind.sharedPost => kConversationSharedPostSnippet,
    PreviewKind.removed => kConversationRemovedSnippet,
    PreviewKind.deletedAccount => kConversationDeletedSnippet,
    PreviewKind.undecryptable => kCouldNotDecryptText,
    PreviewKind.unverified => kCouldNotVerifyText,
    PreviewKind.undecodable => kCannotDisplayText,
    PreviewKind.generic => kEncryptedPlaceholderText,
  };
  final prefixed =
      preview.mine &&
      preview.kind != PreviewKind.generic &&
      preview.kind != PreviewKind.undecryptable &&
      text != kEncryptedPlaceholderText;
  return prefixed ? '$kConversationSelfPrefix$text' : text;
}

/// Whether [text] is empty or a single link (no spaces): what a share
/// without a caption carries, possibly cut short by the server's preview.
bool _isBareLink(String text) {
  final t = text.trim();
  return t.isEmpty || (!t.contains(RegExp(r'\s')) && t.startsWith('http'));
}

/// One conversation row of the inbox: [InboxChatRow] (the row groups use
/// too) over a [pb.Conversation].
///
/// - Unread: an emphasized preview, the teal count pill, and "N unread" in
///   the spoken label.
/// - [pb.Conversation.silent]: the muted marker.
/// - [selected] marks the open conversation in a band B list pane.
class ConversationRow extends StatelessWidget {
  const ConversationRow({
    super.key,
    required this.conversation,
    required this.now,
    this.onTap,
    this.selected = false,
    this.phoneInbox = false,
    this.preview,
    this.knownEncrypted = false,
    this.menu,
    this.lines = 1,
    this.note,
  });

  /// See [InboxChatRow.lines] and [InboxChatRow.note].
  final int lines;
  final String? note;

  /// With `inbox_organize`: what the person set for this chat, and its menu.
  final ChatRowMenu? menu;
  final pb.Conversation conversation;
  final bool phoneInbox;

  /// The port's preview of an encrypted row (memory only, never cached).
  final ConversationPreview? preview;

  /// The vault or the sticky cached marker knows this conversation as
  /// encrypted, whatever the server's flag says.
  final bool knownEncrypted;

  /// The clock the time is drawn against (injected, never read here).
  final DateTime now;
  final VoidCallback? onTap;

  /// The conversation open beside the list (band B).
  final bool selected;

  /// Key of the unread count pill of an unread row.
  static const unreadDotKey = InboxChatRow.unreadBadgeKey;

  /// Key of the muted marker of a `silent` row.
  static const silentMarkerKey = InboxChatRow.mutedMarkerKey;

  @override
  Widget build(BuildContext context) {
    final peer = applyUserSummaryOverlay(
      conversation.peer,
      watchUserSummary(context, conversation.peer.userId),
    );
    // A peer with no handle (a deleted or inactive account) never reads as a
    // bare "@": the name falls back to [kUnavailableAccountName].
    final handle = peer.handle.isEmpty ? '' : '@${peer.handle}';
    final name = peer.displayName.isNotEmpty
        ? peer.displayName
        : handle.isNotEmpty
        ? handle
        : kUnavailableAccountName;
    return InboxChatRow(
      title: name,
      avatarUrl: peer.avatarUrl,
      verified: verifiedKindOf(
        brand: peer.verified,
        subscriber: peer.subscriptionVerified,
      ),
      spokenParts: [
        if (peer.displayName.isNotEmpty && handle.isNotEmpty) handle,
      ],
      now: now,
      time: conversationActivityTime(conversation),
      subtitle: conversationSnippet(
        conversation,
        preview: preview,
        knownEncrypted: knownEncrypted,
      ),
      lines: lines,
      note: note,
      unreadCount: conversation.unreadCount.toInt(),
      muted: conversation.silent || (menu?.muted ?? false),
      pinned: menu?.settings.pinned ?? false,
      menu: menu,
      selected: selected,
      phoneInbox: phoneInbox,
      onTap: onTap,
    );
  }
}

/// The time a conversation row shows and sorts by: the last message's, else
/// the entry's last activity.
DateTime? conversationActivityTime(pb.Conversation conversation) {
  if (conversation.hasLastMessage() &&
      conversation.lastMessage.hasCreatedAt()) {
    return conversation.lastMessage.createdAt.toDateTime();
  }
  return conversation.hasUpdatedAt()
      ? conversation.updatedAt.toDateTime()
      : null;
}
