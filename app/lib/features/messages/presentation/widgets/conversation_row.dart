import 'package:material_ui/material_ui.dart';

import '../../../../core/session/user_ids.dart' show kUnavailableAccountName;
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/display/app_badge.dart'
    show AppUnreadDot;
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../../profile/presentation/bloc/user_summary_cubit.dart';
import '../../domain/e2ee/pipeline/encrypted_messaging.dart'
    show ConversationPreview, PreviewKind;
import '../e2ee/encryption_copy.dart';
import 'phone_inbox_controls.dart' show InboxCountBadge;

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

/// One conversation with an avatar, name, relative time and preview.
/// The phone inbox shows a numeric unread badge beside the preview.
///
/// - Unread: an emphasized preview, an indicator, and "unread" in the spoken label.
/// - [pb.Conversation.silent]: a muted-bell marker.
/// - The row is one reader stop ("Name, @handle, snippet, 5 minutes ago,
///   unread, muted"). The inbox wraps it in a `listItem` semantics node
///   inside its `list` (Flutter has no listbox role).
/// - With no [onTap] the row is drawn but not a button.
/// - [selected] marks the open conversation in a band B list pane (tablet
///   layout): the selected-row background and `selected` in semantics. With
///   the default false the tree is unchanged.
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
  });

  final pb.Conversation conversation;
  final bool phoneInbox;

  static const _inboxAvatarTints = [
    AppPalette.communityAvatarPurple,
    AppPalette.communityAvatarBlue,
    AppPalette.navy,
    AppPalette.tealText,
  ];

  /// The port's preview of an encrypted row (memory only, never cached).
  final ConversationPreview? preview;

  /// The vault or the sticky cached marker knows this conversation as
  /// encrypted, whatever the server's flag says.
  final bool knownEncrypted;

  /// The clock the relative time is drawn against (injected, never read here).
  final DateTime now;
  final VoidCallback? onTap;

  /// The conversation open beside the list (band B).
  final bool selected;

  /// Key of the accent dot of an unread row.
  static const unreadDotKey = ValueKey('conversation-unread-dot');

  /// Key of the muted marker of a `silent` row.
  static const silentMarkerKey = ValueKey('conversation-silent-marker');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final peer = applyUserSummaryOverlay(
      conversation.peer,
      watchUserSummary(context, conversation.peer.userId),
    );
    // FU1 review nit (#1133): a peer with no handle (a deleted or inactive
    // account) never reads as a bare "@", seen or spoken: the name falls
    // back to [kUnavailableAccountName] and the label carries no handle. An
    // empty handle with an empty name reads as "Deleted account", the app's
    // existing word for an account with no name of its own (as in
    // `user_list_row.dart`).
    final handle = peer.handle.isEmpty ? '' : '@${peer.handle}';
    final name = peer.displayName.isNotEmpty
        ? peer.displayName
        : handle.isNotEmpty
        ? handle
        : kUnavailableAccountName;
    final verified = verifiedKindOf(
      brand: peer.verified,
      subscriber: peer.subscriptionVerified,
    );
    final unread = conversation.unreadCount > 0;
    final silent = conversation.silent;
    final snippet = conversationSnippet(
      conversation,
      preview: preview,
      knownEncrypted: knownEncrypted,
    );
    final activity = _activityTime();
    final shortTime = activity == null ? '' : formatRelativeTime(activity, now);
    final spokenTime = activity == null
        ? ''
        : formatRelativeTimeSpoken(activity, now);
    final label = [
      name,
      // The tick's own node is excluded with the rest: it is said here.
      ?verified?.label,
      if (peer.displayName.isNotEmpty && handle.isNotEmpty) handle,
      if (snippet.isNotEmpty) snippet,
      if (spokenTime.isNotEmpty) spokenTime,
      if (unread) phoneInbox ? '${conversation.unreadCount} unread' : 'unread',
      if (silent) 'muted',
    ].join(', ');
    final lightInbox = phoneInbox && theme.brightness == Brightness.light;
    final ink = lightInbox ? AppPalette.navy : colors.onSurface;
    final secondary = lightInbox
        ? AppPalette.mutedOnLight
        : colors.onSurfaceVariant;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: phoneInbox && unread ? context.appColors.accentText : secondary,
      fontSize: phoneInbox ? 13 : null,
      fontWeight: phoneInbox
          ? (unread ? FontWeight.w700 : FontWeight.w500)
          : null,
    );
    final gutter = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
        ? AppMessagesLayout.phoneGutter
        : AppMessagesLayout.wideGutter;

    final row = InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSize.listRow),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: phoneInbox ? 16 : gutter,
            vertical: phoneInbox ? 10 : AppMessagesLayout.rowPaddingV,
          ),
          child: Row(
            children: [
              AppAvatar(
                url: peer.avatarUrl,
                radius: phoneInbox ? 26 : AppMessagesLayout.avatar / 2,
                fallbackFontSize: phoneInbox ? 17 : null,
                fallbackTint: phoneInbox
                    ? _inboxAvatarTints[avatarTintIndex(
                        name,
                        tintCount: _inboxAvatarTints.length,
                      )]
                    : null,
                name: name,
              ),
              SizedBox(width: phoneInbox ? 14 : AppMessagesLayout.rowGap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      crossAxisAlignment: phoneInbox
                          ? CrossAxisAlignment.baseline
                          : CrossAxisAlignment.center,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        // The name gives way first; the tick after it stays.
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: phoneInbox
                                      ? theme.textTheme.bodyLarge?.copyWith(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: ink,
                                        )
                                      : theme.textTheme.titleSmall,
                                ),
                              ),
                              if (verified != null) ...[
                                const SizedBox(width: AppSpacing.xs),
                                VerifiedBadge(kind: verified),
                              ],
                            ],
                          ),
                        ),
                        if (shortTime.isNotEmpty) ...[
                          const SizedBox(width: AppSpacing.sm),
                          Text(shortTime, maxLines: 1, style: muted),
                        ],
                      ],
                    ),
                    if (phoneInbox) const SizedBox(height: 2),
                    if (snippet.isNotEmpty || silent || (phoneInbox && unread))
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              snippet,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: unread ? ink : secondary,
                                fontSize: phoneInbox ? 14 : null,
                                fontWeight: unread
                                    ? (phoneInbox
                                          ? FontWeight.w600
                                          : FontWeight.w700)
                                    : (phoneInbox ? FontWeight.w400 : null),
                              ),
                            ),
                          ),
                          if (phoneInbox && unread) ...[
                            const SizedBox(width: 8),
                            InboxCountBadge(
                              count: conversation.unreadCount.toInt(),
                              size: 20,
                              fill: theme.brightness == Brightness.light
                                  ? AppPalette.tealText
                                  : colors.primary,
                              ink: theme.brightness == Brightness.light
                                  ? AppPalette.white
                                  : colors.onPrimary,
                            ),
                          ],
                          if (silent) ...[
                            const SizedBox(width: AppSpacing.sm),
                            Icon(
                              Icons.notifications_off_outlined,
                              key: silentMarkerKey,
                              size: AppIconSize.sm,
                              color: colors.onSurfaceVariant,
                            ),
                          ],
                        ],
                      ),
                  ],
                ),
              ),
              if (unread && !phoneInbox) ...[
                const SizedBox(width: AppSpacing.sm),
                // Not by colour alone: the bold snippet and the spoken
                // "unread" say it too.
                const AppUnreadDot(key: unreadDotKey, semanticsLabel: 'Unread'),
              ],
            ],
          ),
        ),
      ),
    );
    return Semantics(
      button: onTap != null,
      selected: selected ? true : null,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: selected
          ? Material(color: context.appColors.selectedRow, child: row)
          : row,
    );
  }

  /// The time shown: the last message's, else the entry's last activity.
  DateTime? _activityTime() {
    if (conversation.hasLastMessage() &&
        conversation.lastMessage.hasCreatedAt()) {
      return conversation.lastMessage.createdAt.toDateTime();
    }
    return conversation.hasUpdatedAt()
        ? conversation.updatedAt.toDateTime()
        : null;
  }
}
