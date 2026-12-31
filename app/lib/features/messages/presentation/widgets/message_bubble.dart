import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/share/share_links.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../../../gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/format/scheduled_time.dart';
import '../../../../shared/widgets/post/card/embedded_post_card.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/overlays/browser_context_menu_guard.dart';
import '../../../../shared/widgets/user/verified_badge.dart';
import '../../../posts/domain/post_text_parser.dart';
import '../../../../core/network/app_exception.dart';
import '../../../beacons/presentation/widgets/cards/plan_view_builder.dart'
    show plansOn;
import '../../domain/plan_link.dart';
import 'plan_message_card.dart';
import '../../domain/e2ee/pipeline/encrypted_messaging.dart';
import '../../domain/message_replies.dart' show kReplyLabel;
import '../../domain/message_controls.dart';
import '../e2ee/encrypted_thread_items.dart';
import '../e2ee/encryption_copy.dart';
import '../e2ee/encryption_error_messages.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import 'conversation_row.dart';
import 'message_reactions.dart';

part 'message_bubble_text.dart';

/// The words of a tombstone bubble, shared with the inbox row.
const kMessageDeletedText = kConversationDeletedSnippet;
const kMessageRemovedText = kConversationRemovedSnippet;

/// The words of a plaintext message whose text the server deleted at the
/// plaintext cut-over (`text_removed`, Plan 6 PR 6-5) when this device holds
/// no copy of it. Drawn like a tombstone.
const kMessageNoLongerStoredText = 'This message is no longer stored';

/// Whether [message] is a purged plaintext message this device has no text
/// for: `text_removed` with no cached text and no cached shared post (the
/// store keeps both when it held them).
bool messageNoLongerStored(pb.Message message) =>
    message.textRemoved &&
    !_isTombstone(message) &&
    message.text.isEmpty &&
    !message.hasSharedPost();

/// The label of the report action on a peer's bubble (menu item and the
/// assistive-technology action).
const kReportMessageLabel = 'Report message';

/// The assistive action of a reply quote: scroll to the quoted message.
const kOpenQuotedMessageLabel = 'Go to replied message';

/// Key of the shared post's card inside a bubble.
const kSharedPostCardKey = ValueKey('shared-post-card');

/// The assistive-technology action that opens a bubble's shared post.
const kOpenSharedPostLabel = 'Open shared post';

/// The bubble's share of the row width; the rest keeps the sides distinct.
const double kBubbleMaxWidthFraction = 0.8;

/// The text a message shows: its text, or the tombstone words for a message
/// whose text is gone.
///
/// In a thread known to be encrypted ([isMls]) on a device that cannot read it
/// every message that is not a tombstone reads [kEncryptedPlaceholderText],
/// whatever its fields hold: a server can send plaintext there (security read
/// M2), and it is never drawn.
String messageDisplayText(pb.Message message, {bool isMls = false}) =>
    switch (message.state) {
      MessageState.MESSAGE_STATE_DELETED_ACCOUNT => kMessageDeletedText,
      MessageState.MESSAGE_STATE_REMOVED when message.unsent =>
        message.fromSelf ? kMessageUnsentOwnText : kMessageUnsentPeerText,
      MessageState.MESSAGE_STATE_REMOVED => kMessageRemovedText,
      _ when isMls => kEncryptedPlaceholderText,
      _ when messageNoLongerStored(message) => kMessageNoLongerStoredText,
      _ => message.text,
    };

/// The post a message shares, drawn as a card: only a visible message that
/// carries one. Decided from the message alone, never from a flag: a recipient
/// outside the `dm_post_share` rollout still gets the card the server built.
posts.EmbeddedPost? messageSharedPost(
  pb.Message message, {
  bool isMls = false,
}) => message.hasSharedPost() && !_isTombstone(message) && !isMls
    ? message.sharedPost
    : null;

/// Whether [text] is only the link of the post [postId], which is what a
/// share without a caption carries (a client that predates the card shows it
/// as a link). Matches on the path, so it holds for any origin; a caption
/// (anything with a space or more) never matches.
bool messageTextIsPostLink(String text, String postId) {
  final trimmed = text.trim();
  if (trimmed.isEmpty || trimmed.contains(RegExp(r'\s'))) return false;
  final uri = Uri.tryParse(trimmed);
  return uri != null &&
      uri.hasScheme &&
      uri.hasAuthority &&
      uri.path == AppRouter.postPath(postId);
}

/// The text a bubble shows above the shared post's card: the caption, or
/// nothing when the text is the post's own link.
String messageCaption(pb.Message message, {bool isMls = false}) {
  final text = messageDisplayText(message, isMls: isMls);
  final shared = messageSharedPost(message, isMls: isMls);
  if (shared == null) return text;
  return messageTextIsPostLink(text, shared.postId) ? '' : text;
}

bool _isTombstone(pb.Message message) =>
    message.state == MessageState.MESSAGE_STATE_DELETED_ACCOUNT ||
    message.state == MessageState.MESSAGE_STATE_REMOVED;

/// The corners of a bubble (dzeroth-mobile Chat): 22 dp, with the 6 dp "tail"
/// corner at the bottom of the sender's side on the last bubble of a group.
BorderRadiusGeometry messageBubbleShape({
  required bool own,
  required bool lastOfGroup,
}) {
  const radius = Radius.circular(AppMessagesLayout.bubbleRadius);
  const tail = Radius.circular(AppMessagesLayout.bubbleTail);
  return BorderRadiusDirectional.only(
    topStart: radius,
    topEnd: radius,
    bottomStart: own || !lastOfGroup ? radius : tail,
    bottomEnd: !own || !lastOfGroup ? radius : tail,
  );
}

/// The chat bubble fill, with a raised surface and hairline for tombstones.
BoxDecoration messageBubbleDecoration(
  BuildContext context, {
  required bool own,
  required bool tombstone,
  required BorderRadiusGeometry shape,
}) {
  final colors = Theme.of(context).colorScheme;
  if (tombstone) {
    return BoxDecoration(
      color: colors.surfaceContainerHigh,
      borderRadius: shape,
      border: Border.all(color: colors.outlineVariant),
    );
  }
  final light = Theme.of(context).brightness == Brightness.light;
  return BoxDecoration(
    color: !own
        ? colors.surfaceContainerHigh
        : light
        ? AppPalette.navy
        : context.appColors.primaryFill,
    borderRadius: shape,
  );
}

/// The text colour on a bubble made by [messageBubbleDecoration].
Color messageBubbleForeground(BuildContext context, {required bool own}) => own
    ? (Theme.of(context).brightness == Brightness.light
          ? AppPalette.white
          : context.appColors.primaryFillLabel)
    : Theme.of(context).colorScheme.onSurface;

/// One message of a conversation, presentational.
///
/// - The caller's messages sit at the end and the peer's at the start.
///   Light mode uses flat navy and white bubbles. Tombstones are italic and
///   muted on the raised surface with a 1dp
///   border. [seenAt] adds "Seen 8:02 PM" under the caller's newest message the
///   peer has read.
/// - [lastOfGroup] puts the time under the bubble and gives the bubble its
///   small "tail" corner.
/// - Links come from [parsePostText] link spans only. Mentions and hashtags
///   stay plain text: a conversation has no mention list, and a `#tag` is not
///   a navigation target here.
/// - Semantics: one node, "You said ..." or "`name` said ..., `time`"; each
///   link is an "Open link" custom action, since the text children are
///   excluded.
/// - [onReport] (only on a peer's visible message, only with `reports`
///   on) adds "Report message": a long press or a secondary click calls it
///   with the press point, and assistive technology gets a "Report message"
///   action (called with the bubble's rectangle). Null = no gesture, no action.
class MessageBubble extends StatelessWidget {
  MessageBubble({
    super.key,
    required pb.Message message,
    required this.peerName,
    required this.now,
    required this.firstOfGroup,
    required this.lastOfGroup,
    required this.onOpenLink,
    this.use24Hour = false,
    this.linksEnabled = true,
    this.onReport,
    this.onActions,
    this.seenAt,
    this.onOpenPost,
    bool isMls = false,
  }) : _data = _BubbleData.fromProto(message, isMls: isMls),
       onRetry = null,
       onDiscard = null,
       senderLabel = null,
       senderColor = null,
       quote = null,
       onOpenQuote = null,
       onReply = null,
       warning = null,
       leading = null,
       reactions = const [],
       onToggleReaction = null,
       forwarded = false,
       attachment = null;

  /// A decrypted message of an encrypted thread. Its side is `entry.mine`
  /// (never the server's `from_self`), except for an `undecryptable` row, which
  /// is drawn as a tombstone at the start with no tail whatever `mine` says.
  /// A placeholder (anything but visible and verified) reads its fixed words.
  /// An own row that is not delivered is dimmed while it is on its way, shows
  /// its status under the bubble and, only when the problem is retryable, is a
  /// button calling [onRetry] with the row id. [onReport] is honoured only for
  /// a peer's visible message with `canReport`. A shared post is drawn from its
  /// id alone (nothing is fetched); [onOpenPost] is what opens it. [quote] is
  /// the message this one replies to; tapping it calls [onOpenQuote].
  MessageBubble.encrypted({
    super.key,
    required DecryptedMessage entry,
    required this.peerName,
    required this.now,
    required this.firstOfGroup,
    required this.lastOfGroup,
    required this.onOpenLink,
    this.use24Hour = false,
    this.linksEnabled = true,
    this.onReport,
    this.onActions,
    this.onOpenPost,
    this.onRetry,
    this.onDiscard,
    this.onToggleReaction,
    this.attachment,
    this.quote,
    this.onOpenQuote,
    this.onReply,
    DateTime? seenAt,
  }) : _data = _BubbleData.fromEntry(entry),
       seenAt = seenAt ?? entry.seenAt,
       reactions = entry.reactions,
       senderLabel = null,
       senderColor = null,
       warning = null,
       leading = null,
       forwarded = entry.forwarded;

  /// A message of a group feed. [peerName] is the sender's name (the "name
  /// said" of the label). [senderLabel] (an incoming run's first bubble) is
  /// drawn in [senderColor] at the top of the bubble. [quote] is the message
  /// this one replies to; tapping it calls [onOpenQuote]. [placeholder] draws
  /// [text] as a tombstone (unsent, unreadable, decrypting). [warning] is a
  /// line in the error colour under the bubble (an unverified sender).
  /// An own message that is not delivered ([progress], [problem],
  /// [sendError]) says so as an encrypted one does, with [onRetry] and
  /// [onDiscard] called with [id].
  /// [leading] sits beside an incoming bubble (the sender's avatar on the
  /// last bubble of a run, else a spacer of the same width).
  MessageBubble.group({
    super.key,
    required String id,
    required bool own,
    required String text,
    required DateTime? at,
    required this.peerName,
    required this.now,
    required this.firstOfGroup,
    required this.lastOfGroup,
    required this.onOpenLink,
    bool placeholder = false,
    bool edited = false,
    this.use24Hour = false,
    this.onActions,
    this.senderLabel,
    this.senderColor,
    this.quote,
    this.onOpenQuote,
    this.onReply,
    this.warning,
    this.leading,
    this.reactions = const [],
    this.onToggleReaction,
    this.attachment,
    SendProgress progress = SendProgress.delivered,
    SendProblem problem = SendProblem.none,
    AppException? sendError,
    this.onRetry,
    this.onDiscard,
    this.forwarded = false,
  }) : _data = _BubbleData(
         id: id,
         own: own,
         tombstone: placeholder,
         text: text,
         at: at,
         reportable: false,
         edited: edited && !placeholder,
         status: sendStatusText(progress, problem, sendError),
         dimmed:
             progress == SendProgress.sending ||
             progress == SendProgress.waiting,
         failed: progress == SendProgress.notSent,
         retryId:
             progress == SendProgress.notSent &&
                 problem == SendProblem.retryable
             ? id
             : null,
         discardId: progress == SendProgress.delivered ? null : id,
         isSending:
             progress == SendProgress.sending ||
             progress == SendProgress.waiting,
       ),
       linksEnabled = true,
       onReport = null,
       seenAt = null,
       onOpenPost = null;

  /// It came from another chat, which the bubble says; from which is not known.
  final bool forwarded;

  /// Group feed: the sender's name over the bubble's content.
  final String? senderLabel;

  /// The colour of [senderLabel] (and of a quote by the same sender).
  final Color? senderColor;

  /// The message this one replies to, drawn as a tappable quote on top.
  final BubbleQuote? quote;

  /// Starts a reply to this message: a button beside the bubble under a mouse,
  /// R while the bubble has the focus, and an action for assistive technology.
  /// (A swipe and the message menu are the screen's.) Null: none of them.
  final VoidCallback? onReply;

  /// Jumps to [quote]'s message. Null: the quote is not tappable.
  final VoidCallback? onOpenQuote;

  /// An error-coloured line under the bubble.
  final String? warning;

  /// Beside an incoming bubble (start side), bottom-aligned.
  final Widget? leading;

  /// Reactions drawn as pills under the bubble ([ReactionChips]).
  final List<ReactionSummary> reactions;

  /// The photo or voice message over the text; ignored on a placeholder.
  final BubbleAttachment? attachment;

  /// Toggles the caller's reaction to an emoji (a pill tap). Null: the pills
  /// are read-only.
  final ValueChanged<String>? onToggleReaction;

  /// What the build reads, from either source. Holds readable text: no
  /// `toString`.
  final _BubbleData _data;

  /// Called with the row id when a retryable not-sent row is tapped.
  final void Function(String localId)? onRetry;

  /// Called with the row id by the "Discard" action under an own row that is
  /// not delivered (any progress but delivered). Null: no action.
  final void Function(String localId)? onDiscard;

  /// Opens the post a message shares (`/post/<id>`, in the app: it works in a
  /// request that is not accepted too, unlike a link). Null: the card is not
  /// tappable.
  final void Function(String postId)? onOpenPost;

  /// The peer's display name (or `@handle`): the "name said" of the label.
  final String peerName;

  /// The clock the spoken relative time is drawn against (injected).
  final DateTime now;
  final bool firstOfGroup;
  final bool lastOfGroup;
  final void Function(Uri uri) onOpenLink;
  final bool use24Hour;

  /// False in a REQUEST thread for a stranger's message (L-9): its links
  /// are shown as plain text, with no tap and no "Open link" action, until the
  /// request is accepted. The raw text is never hidden.
  final bool linksEnabled;

  /// Opens the "Report message" menu at [anchor] (null = not reportable).
  final void Function(MessageMenuAnchor anchor)? onReport;

  /// Opens the message's options menu at [anchor] (edit, delete for
  /// everyone, delete for me) on a long press or a secondary click, with a
  /// "Message options" action for assistive technology. Used only when
  /// [onReport] is not (a reportable bubble's report menu carries the same
  /// options). Null = no options.
  final void Function(MessageMenuAnchor anchor)? onActions;

  /// When the peer read up to this message (the caller's newest read message,
  /// with read receipts on both sides): "Seen 8:02 PM" under the bubble.
  final DateTime? seenAt;

  /// Key of the time text under the last bubble of a group.
  static const timeKey = ValueKey('message-time');

  /// Key of the status line under an own row that is not delivered.
  static const statusKey = ValueKey('message-status');

  /// Key of the "Edited" mark (beside the time on the last bubble of a run).
  static const editedKey = ValueKey('message-edited');

  /// Key of a reply quote's tap target.
  static const quoteKey = ValueKey('message-quote');

  /// Keys of the buttons beside a bubble under the mouse.
  static const reactKey = ValueKey('message-hover-react');
  static const replyKey = ValueKey('message-hover-reply');
  static const moreKey = ValueKey('message-hover-more');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final data = _data;
    final own = data.own;
    final tombstone = data.tombstone;
    final shared = data.shared;
    // A link to a plan shows the plan. Not where links are off (a request from
    // someone you don't know): nothing is asked for on their word.
    final link =
        tombstone ||
            data.hasCard ||
            this.attachment != null ||
            !linksEnabled ||
            !plansOn(context)
        ? null
        : planLinkIn(
            data.text,
            origin: ShareLinksScope.maybeOf(context)?.origin,
          );
    final attachment = link == null
        ? this.attachment
        : planAttachment(context, link.beaconId);
    // With a card the bubble's text is the caption: empty when the sender
    // typed none and the text is the post's link (hidden behind the card).
    final text = link?.words ?? data.text;
    final at = data.at;
    final spoken = at == null ? '' : formatRelativeTimeSpoken(at, now);
    final clock = at == null
        ? ''
        : formatScheduledClock(at, use24Hour: use24Hour);
    final cardLabel = shared == null ? '' : _sharedPostLabel(shared);
    final label = data.hasCard
        ? [
            own ? 'You shared a post' : '$peerName shared a post',
            if (text.isNotEmpty) text,
            if (cardLabel.isNotEmpty) cardLabel,
            if (!own && spoken.isNotEmpty) spoken,
          ].join(', ')
        : attachment != null && !tombstone
        ? [
            '${own ? 'You' : peerName} sent ${attachment.said}',
            if (text.isNotEmpty) text,
            if (!own && spoken.isNotEmpty) spoken,
          ].join(', ')
        : own
        ? (tombstone ? text : 'You said $text')
        : [
            if (tombstone) text else '$peerName said $text',
            if (spoken.isNotEmpty) spoken,
          ].join(', ');
    final postId = data.postId;
    final openPost =
        postId != null && !data.postUnavailable && onOpenPost != null
        ? () => onOpenPost!(postId)
        : null;

    final onAccent = own && !tombstone;
    final foreground = onAccent
        ? messageBubbleForeground(context, own: true)
        : colors.onSurface;
    final linkColor = onAccent ? foreground : context.appColors.accentText;
    final shape = messageBubbleShape(
      own: own,
      lastOfGroup: lastOfGroup && data.tail,
    );
    final decoration = messageBubbleDecoration(
      context,
      own: own,
      tombstone: tombstone,
      shape: shape,
    );
    final framed = !tombstone && (attachment?.framed ?? false);
    final card = !tombstone && (attachment?.bare ?? false)
        ? attachment!.child
        : null;
    final onlyCard =
        card != null && text.isEmpty && quote == null && senderLabel == null;
    Widget bubble = DecoratedBox(
      key: ValueKey('bubble-${data.id}'),
      decoration: data.failed
          ? decoration.copyWith(border: Border.all(color: colors.error))
          : decoration,
      child: Padding(
        padding: framed && card == null
            ? const EdgeInsets.all(AppSpacing.xs)
            : const EdgeInsets.symmetric(
                horizontal: AppMessagesLayout.bubblePaddingH,
                vertical: AppMessagesLayout.bubblePaddingV,
              ),
        child: _withHeader(
          context,
          inset: framed && card == null,
          senderLabel: senderLabel,
          senderColor: senderColor,
          forwarded: forwarded && !tombstone,
          quote: quote,
          onOpenQuote: onOpenQuote,
          own: onAccent,
          foreground: foreground,
          child: tombstone
              ? Text(
                  text,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontStyle: FontStyle.italic,
                    color: colors.onSurfaceVariant,
                  ),
                )
              : _content(
                  context,
                  attachment: card == null ? attachment : null,
                  text: text.isEmpty
                      ? null
                      : MessageText(
                          text: text,
                          style: theme.textTheme.bodyLarge?.copyWith(
                            color: foreground,
                            fontSize: AppFontSize.body,
                            height: 22 / AppFontSize.body,
                          ),
                          linkColor: linkColor,
                          linksEnabled: linksEnabled,
                          onOpenLink: onOpenLink,
                        ),
                  shared: shared,
                  idCard: data.idCard,
                  openPost: openPost,
                ),
        ),
      ),
    );
    if (card != null) {
      bubble = Column(
        crossAxisAlignment: own
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.sm,
        children: [if (!onlyCard) bubble, card],
      );
    }
    final report = data.reportable ? onReport : null;
    final actions = report == null ? onActions : null;
    if (report != null || actions != null) {
      bubble = _ReportableBubble(
        onReport: (report ?? actions)!,
        onReply: onReply,
        shape: shape,
        child: bubble,
      );
    }
    if (data.dimmed) {
      bubble = Opacity(
        opacity: AppMessagesLayout.pendingOpacity,
        child: bubble,
      );
    }
    final status = data.status;
    final retryId = data.retryId;
    final discardId = _data.discardId;
    final retry = retryId != null && onRetry != null
        ? () => onRetry!(retryId)
        : null;
    final quoted = quote;
    final said = forwarded && !tombstone ? '$label, forwarded' : label;
    final quotedLabel = quoted == null
        ? said
        : '$said, replying to ${quoted.author}: ${quoted.text}';
    final semanticsLabel = status.isEmpty
        ? quotedLabel
        : '$quotedLabel. $status';
    final openQuote = quoted == null ? null : onOpenQuote;
    Widget core = bubble;
    if (status.isNotEmpty) {
      final column = Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          bubble,
          ConstrainedBox(
            constraints: retry != null
                ? const BoxConstraints(minHeight: AppSpacing.minTapTarget)
                : const BoxConstraints(),
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Text(
                status,
                key: statusKey,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: data.failed ? colors.error : colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
        ],
      );
      core = retry != null
          ? AppInkWell(
              borderRadius: BorderRadius.circular(
                AppMessagesLayout.bubbleRadius,
              ),
              onTap: retry,
              child: column,
            )
          : column;
    }

    final gutter = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
        ? 12.0
        : 20.0;
    final timeStyle = theme.textTheme.bodySmall?.copyWith(
      fontSize: AppFontSize.caption,
      height: _timeLine,
      color: colors.onSurfaceVariant,
    );
    final showTime = seenAt != null || (lastOfGroup && clock.isNotEmpty);
    final lead = own ? null : leading;
    final body = Align(
      alignment: own
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final share = math.min(
            constraints.maxWidth * AppMessagesLayout.bubbleShare,
            AppMessagesLayout.bubbleMax,
          );
          // Beside a wide thread's bubbles the mouse has room for its buttons.
          final beside = constraints.maxWidth - _HoverActions.allWidth;
          final widest = beside >= 270 ? math.min(share, beside) : share;
          final message = ConstrainedBox(
            constraints: BoxConstraints(maxWidth: widest),
            child: Column(
              crossAxisAlignment: own
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                _messageSemantics(
                  text: text,
                  linksEnabled: !tombstone && linksEnabled,
                  onOpenLink: onOpenLink,
                  label: semanticsLabel,
                  button: status.isNotEmpty ? retry != null : null,
                  retry: retry,
                  actions: {
                    const CustomSemanticsAction(label: kOpenQuotedMessageLabel):
                        ?openQuote,
                    const CustomSemanticsAction(label: kOpenSharedPostLabel):
                        ?openPost,
                    if (!tombstone && attachment?.onAction != null)
                      CustomSemanticsAction(label: attachment!.actionLabel):
                          attachment.onAction!,
                    const CustomSemanticsAction(label: kReplyLabel): ?onReply,
                    if (report != null)
                      const CustomSemanticsAction(
                        label: kReportMessageLabel,
                      ): () =>
                          report(MessageMenuAnchor(_globalRect(context))),
                    if (actions != null)
                      const CustomSemanticsAction(
                        label: kMessageOptionsLabel,
                      ): () =>
                          actions(MessageMenuAnchor(_globalRect(context))),
                  },
                  parts: !tombstone && (attachment?.openParts ?? false),
                  child: core,
                ),
                if (reactions.isNotEmpty && !tombstone)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: AppSpacing.sm,
                    ),
                    child: ReactionChips(
                      reactions: reactions,
                      onToggle: onToggleReaction,
                    ),
                  ),
                if (warning != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      warning!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: AppFontSize.badge,
                        color: colors.error,
                      ),
                    ),
                  ),
                if (discardId != null && onDiscard != null)
                  AppPillButton(
                    label: kUnsentDiscardAction,
                    variant: AppButtonVariant.text,
                    onPressed: () => onDiscard!(discardId),
                  ),
                // The time once per run; the marks on every bubble they are
                // true of.
                if (status.isEmpty &&
                    (showTime || data.edited || data.isDisappearing))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.xs,
                      AppSpacing.xs,
                      AppSpacing.xs,
                      0,
                    ),
                    // The peer's time is already in the bubble's label.
                    child: ExcludeSemantics(
                      excluding: !own,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (data.edited) ...[
                            Text(
                              kMessageEditedLabel,
                              key: editedKey,
                              style: timeStyle,
                            ),
                            if (showTime || data.isDisappearing)
                              const SizedBox(width: AppSpacing.xs),
                          ],
                          if (data.isDisappearing) ...[
                            DzIcon(
                              DzIcons.clock,
                              size: 12,
                              color: colors.onSurfaceVariant,
                            ),
                            if (showTime) const SizedBox(width: 3),
                          ],
                          if (showTime)
                            Text(
                              seenAt == null
                                  ? clock
                                  : 'Seen ${formatScheduledClock(seenAt!, use24Hour: use24Hour)}',
                              key: timeKey,
                              style: timeStyle,
                            ),
                          // "Seen" says it in words.
                          if (showTime &&
                              own &&
                              !tombstone &&
                              seenAt == null) ...[
                            const SizedBox(width: 3),
                            DzIcon(
                              data.isSending
                                  ? DzIcons.clock
                                  : data.deliveryState >= 1
                                  ? DzIcons.checkTwice
                                  : DzIcons.check,
                              size: 14,
                              color: data.deliveryState >= 2
                                  ? context.appColors.accentText
                                  : colors.onSurfaceVariant,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          );
          return _HoverActions.wrap(
            own: own,
            room: constraints.maxWidth - widest,
            onReact: tombstone ? null : onToggleReaction,
            reacted: ownReaction(reactions),
            onReply: onReply,
            onMore: report ?? actions,
            child: message,
          );
        },
      ),
    );
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: gutter,
        end: gutter,
        top: firstOfGroup ? 14 : 3,
      ),
      child: lead == null
          ? body
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Beside the bubble, not the time line under it.
                Padding(
                  padding: EdgeInsets.only(
                    bottom: lastOfGroup && status.isEmpty && clock.isNotEmpty
                        ? 4 +
                              MediaQuery.textScalerOf(context)
                                      .scale(AppFontSize.caption) *
                                  _timeLine
                        : 0,
                  ),
                  child: lead,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: body),
              ],
            ),
    );
  }
}

/// A sender's name and a reply quote over a bubble's [child] (group feed);
/// just [child] when there is neither.
Widget _withHeader(
  BuildContext context, {
  bool inset = false,
  required bool forwarded,
  required String? senderLabel,
  required Color? senderColor,
  required BubbleQuote? quote,
  required VoidCallback? onOpenQuote,
  required bool own,
  required Color foreground,
  required Widget child,
}) {
  if (senderLabel == null && quote == null && !forwarded) return child;
  final theme = Theme.of(context);
  final accent = own
      ? foreground
      : (senderColor ?? context.appColors.accentText);
  final header = Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (senderLabel != null)
        Text(
          senderLabel,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelMedium?.copyWith(
            color: accent,
            fontSize: AppFontSize.caption,
            height: 18 / AppFontSize.caption,
            fontWeight: AppTypeTokens.weightUi,
          ),
        ),
      if (forwarded)
        Padding(
          padding: const EdgeInsets.only(bottom: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DzIcon(
                DzIcons.arrowRight,
                size: 14,
                color: foreground.withValues(alpha: 0.75),
              ),
              const SizedBox(width: AppSpacing.xs),
              Text(
                kMessageForwardedLabel,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: foreground.withValues(alpha: 0.75),
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
      if (quote != null)
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 6),
          child: BubbleQuoteBlock(
            quote: quote,
            own: own,
            foreground: foreground,
            onTap: onOpenQuote,
          ),
        ),
    ],
  );
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      // Over a photo the bubble's inset is 4 px: the header keeps the
      // text's.
      if (inset)
        Padding(padding: const EdgeInsets.fromLTRB(10, 6, 10, 0), child: header)
      else
        header,
      child,
    ],
  );
}

/// Where the menu of a message opens, and whether a finger asked for it.
class MessageMenuAnchor {
  const MessageMenuAnchor(this.rect, {this.touch = true});

  /// The press point (empty) or what the menu hangs from.
  final Rect rect;

  /// False for a mouse and the keyboard.
  final bool touch;
}

/// [child] (a bubble and its time), with "react", "reply" and "more" beside it
/// while a mouse is over the row of them. They are on the side toward the
/// middle of the thread and never taller than a bubble, so nothing moves when
/// they come. Not for touch, the keyboard or assistive technology: they have
/// their own ways.
const _timeLine = 18 / AppFontSize.caption;

class _HoverActions extends StatefulWidget {
  const _HoverActions({
    required this.own,
    required this.onReact,
    required this.reacted,
    required this.onReply,
    required this.onMore,
    required this.child,
  });

  /// [child] with the buttons that fit in [room] beside the widest bubble: all
  /// of them, else the reply alone, else just [child] (no mouse is that
  /// narrow).
  static Widget wrap({
    required bool own,
    required double room,
    required ValueChanged<String>? onReact,
    required String? reacted,
    required VoidCallback? onReply,
    required void Function(MessageMenuAnchor anchor)? onMore,
    required Widget child,
  }) {
    final all = [onReact, onReply, onMore].nonNulls.length;
    if (all == 0 || room < _width) return child;
    final fits = room >= all * _width;
    if (!fits && onReply == null) return child;
    return _HoverActions(
      own: own,
      onReact: fits ? onReact : null,
      reacted: reacted,
      onReply: onReply,
      onMore: fits ? onMore : null,
      child: child,
    );
  }

  static const double _width = AppSpacing.minTapTarget;
  static const double _height = 36;

  /// React, reply and more.
  static const double allWidth = _width * 3;

  final bool own;
  final ValueChanged<String>? onReact;
  final String? reacted;
  final VoidCallback? onReply;
  final void Function(MessageMenuAnchor anchor)? onMore;
  final Widget child;

  @override
  State<_HoverActions> createState() => _HoverActionsState();
}

class _HoverActionsState extends State<_HoverActions> {
  bool _over = false;

  void _set(bool over) {
    if (over != _over) setState(() => _over = over);
  }

  Future<void> _react(Rect anchor) async {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final emoji = await showMenu<Object>(
      context: context,
      position: RelativeRect.fromRect(anchor, Offset.zero & overlay.size),
      constraints: kReactionMenuConstraints,
      items: [ReactionMenuEntry(selected: widget.reacted)],
    );
    if (emoji is String && mounted) widget.onReact?.call(emoji);
  }

  Widget _button(
    Key key,
    DzIconData icon,
    String label,
    void Function(Rect anchor) onTap,
  ) => Builder(
    builder: (context) => Tooltip(
      message: label,
      child: AppInkResponse(
        key: key,
        radius: _HoverActions._height / 2,
        onTap: () => onTap(_globalRect(context)),
        child: SizedBox(
          width: _HoverActions._width,
          height: _HoverActions._height,
          child: DzIcon(
            icon,
            size: 20,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final onReply = widget.onReply;
    final onMore = widget.onMore;
    final buttons = [
      if (widget.onReact != null)
        _button(
          MessageBubble.reactKey,
          DzIcons.smile,
          kReactLabel,
          (anchor) => unawaited(_react(anchor)),
        ),
      if (onReply != null)
        _button(
          MessageBubble.replyKey,
          DzIcons.reply,
          kReplyLabel,
          (_) => onReply(),
        ),
      if (onMore != null)
        _button(
          MessageBubble.moreKey,
          DzIcons.more,
          kMessageOptionsLabel,
          (anchor) => onMore(MessageMenuAnchor(anchor, touch: false)),
        ),
    ];
    final side = SizedBox(
      width: buttons.length * _HoverActions._width,
      height: _HoverActions._height,
      child: !_over
          ? null
          : ExcludeSemantics(
              child: ExcludeFocus(child: Row(children: buttons)),
            ),
    );
    return MouseRegion(
      onEnter: (_) => _set(true),
      onExit: (_) => _set(false),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.own) side,
          Flexible(child: widget.child),
          if (!widget.own) side,
        ],
      ),
    );
  }
}

/// The message a bubble replies to: a bar in the author's colour, the
/// author's name and two lines of the text, on a tint of the bubble.
class BubbleQuoteBlock extends StatelessWidget {
  const BubbleQuoteBlock({
    super.key,
    required this.quote,
    required this.own,
    required this.foreground,
    required this.onTap,
  });

  final BubbleQuote quote;
  final bool own;
  final Color foreground;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bar = own
        ? foreground
        : (quote.color ?? context.appColors.accentText);
    final radius = BorderRadius.circular(AppRadius.field);
    return Material(
      color: foreground.withValues(alpha: 0.08),
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: AppInkWell(
        borderRadius: radius,
        key: MessageBubble.quoteKey,
        onTap: onTap,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: BorderDirectional(start: BorderSide(color: bar, width: 3)),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.sm,
              AppSpacing.xs,
              AppSpacing.sm,
              6,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  quote.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: bar,
                    fontWeight: AppTypeTokens.weightUi,
                  ),
                ),
                Text(
                  quote.text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: foreground.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The message a bubble replies to, as [MessageBubble] draws it.
class BubbleQuote {
  const BubbleQuote({
    required this.author,
    required this.text,
    this.color,
    this.gone = false,
  });

  /// "You" or the author's name.
  final String author;

  /// The quoted text, or the placeholder when it can't be shown.
  final String text;

  /// The author's sender colour (incoming bubbles only).
  final Color? color;

  /// The message can't be shown any more: there is nothing to go to.
  final bool gone;
}

/// Over a message that came from another chat.
const kMessageForwardedLabel = 'Forwarded';

/// What a message carries beside its text, as its bubble shows it.
class BubbleAttachment {
  const BubbleAttachment({
    required this.child,
    required this.said,
    required this.framed,
    this.bare = false,
    this.actionLabel = '',
    this.onAction,
    this.openParts = false,
  });

  final Widget child;

  /// What the bubble's label calls it: "a photo".
  final String said;

  /// It fills the bubble edge to edge; else it has the inset of a text.
  final bool framed;

  /// A card of its own: it stands under the bubble of its words, not in one.
  final bool bare;

  /// What assistive technology can do with it (the bubble is one node, so
  /// [child]'s own buttons are not reachable, unless [openParts]).
  final String actionLabel;
  final VoidCallback? onAction;

  /// [child] has more to say or to do than one action: a transcript, and the
  /// buttons around it.
  final bool openParts;
}

/// The inside of a visible bubble: the text, and for a share the card under
/// it. The card is drawn on its own surface, not on the bubble's fill, so it
/// reads the same on the caller's teal, the peer's bubble and dark mode.
Widget _content(
  BuildContext context, {
  BubbleAttachment? attachment,
  required Widget? text,
  required posts.EmbeddedPost? shared,
  required bool idCard,
  required VoidCallback? openPost,
}) {
  final theme = Theme.of(context);
  if (attachment != null) {
    // A framed one fills the bubble edge to edge (4 px inset); a caption sits
    // under it with the text's usual inset.
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        attachment.child,
        if (text != null)
          Padding(
            padding: attachment.framed
                ? const EdgeInsets.fromLTRB(10, 6, 10, 6)
                : const EdgeInsets.only(top: 6),
            child: text,
          ),
      ],
    );
  }
  if (shared == null && !idCard) return text ?? const SizedBox.shrink();
  final card = DecoratedBox(
    key: kSharedPostCardKey,
    decoration: BoxDecoration(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.field),
    ),
    child: shared != null
        ? EmbeddedPostCard(
            embedded: shared,
            placeholder: shared.unavailable
                ? EmbedPlaceholder.unavailable
                : null,
            onTap: openPost,
            maxTextLines: 4,
          )
        : _SharedPostIdCard(openPost: openPost),
  );
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (text != null) ...[text, const SizedBox(height: AppSpacing.sm)],
      card,
    ],
  );
}

/// The compact card of a post shared inside an encrypted message: only its
/// label and the "View post" action. The post is not fetched to draw it; opening
/// it is what loads it.
class _SharedPostIdCard extends StatelessWidget {
  const _SharedPostIdCard({required this.openPost});

  final VoidCallback? openPost;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            kConversationSharedPostSnippet,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: colors.onSurfaceVariant),
          ),
          if (openPost != null)
            AppPillButton(
              label: kViewSharedPostLabel,
              variant: AppButtonVariant.text,
              compact: true,
              onPressed: openPost,
            ),
        ],
      ),
    );
  }
}

/// Everything the bubble's build reads, whichever source made it: the proto
/// message of a plaintext thread or the decrypted entry of an encrypted one.
/// Immutable; holds readable text, so it defines no `toString`.
class _BubbleData {
  const _BubbleData({
    required this.id,
    required this.own,
    required this.tombstone,
    required this.text,
    required this.at,
    this.shared,
    this.idCard = false,
    this.postId,
    this.postUnavailable = false,
    this.tail = true,
    this.reportable = true,
    this.status = '',
    this.dimmed = false,
    this.failed = false,
    this.retryId,
    this.discardId,
    this.deliveryState = 0,
    this.isSending = false,
    this.isDisappearing = false,
    this.edited = false,
  });

  /// The plaintext path, exactly as the bubble always drew a message.
  factory _BubbleData.fromProto(pb.Message message, {bool isMls = false}) {
    final shared = messageSharedPost(message, isMls: isMls);
    return _BubbleData(
      id: message.id,
      own: message.fromSelf,
      // A placeholder is drawn like a tombstone: words, no content. So is a
      // purged message this device holds no text for.
      tombstone:
          _isTombstone(message) || isMls || messageNoLongerStored(message),
      text: messageCaption(message, isMls: isMls),
      at: message.hasCreatedAt() ? message.createdAt.toDateTime() : null,
      shared: shared,
      postId: shared?.postId,
      postUnavailable: shared?.unavailable ?? false,
      isDisappearing: message.hasExpiresAt() && !_isTombstone(message),
      edited:
          message.hasEditedAt() &&
          message.state == MessageState.MESSAGE_STATE_VISIBLE &&
          !isMls,
    );
  }

  /// The encrypted path. Every state, check, progress and problem maps to a
  /// value here through exhaustive switches in `encryptedDisplayText` and
  /// `sendStatusText`.
  factory _BubbleData.fromEntry(DecryptedMessage entry) {
    final placeholder = encryptedIsPlaceholder(entry);
    final undecryptable = entry.state == EncryptedMessageState.undecryptable;
    final shared = !placeholder && entry.sharedPostId.isNotEmpty;
    final text = encryptedDisplayText(entry);
    final own = entry.mine && !undecryptable;
    final notDelivered = entry.progress != SendProgress.delivered;
    return _BubbleData(
      id: entry.id,
      own: own,
      tombstone: placeholder,
      text: shared && messageTextIsPostLink(text, entry.sharedPostId)
          ? ''
          : text,
      at: entry.at,
      idCard: shared,
      postId: shared ? entry.sharedPostId : null,
      tail: !undecryptable,
      reportable:
          entry.canReport &&
          entry.state == EncryptedMessageState.visible &&
          !entry.mine,
      status: own
          ? sendStatusText(entry.progress, entry.problem, entry.error)
          : '',
      dimmed:
          own &&
          (entry.progress == SendProgress.sending ||
              entry.progress == SendProgress.waiting),
      failed: own && entry.progress == SendProgress.notSent,
      retryId: own && notDelivered && entry.problem == SendProblem.retryable
          ? entry.id
          : null,
      // Every own row that is not delivered can be discarded (gate items 14
      // and 15), whatever its problem.
      discardId: own && notDelivered ? entry.id : null,
      deliveryState: entry.deliveryState,
      isSending:
          own &&
          (entry.progress == SendProgress.sending ||
              entry.progress == SendProgress.waiting),
      isDisappearing: entry.expiresAt != null,
      edited:
          entry.editedAt != null &&
          entry.state == EncryptedMessageState.visible &&
          !placeholder,
    );
  }

  final String id;

  /// Drawn at the end on the own decoration.
  final bool own;

  /// Italic and muted on the raised surface with a hairline.
  final bool tombstone;

  /// The caption of a card, the text, or the placeholder.
  final String text;
  final DateTime? at;
  final posts.EmbeddedPost? shared;

  /// A shared post known by its id alone (encrypted path).
  final bool idCard;
  final String? postId;
  final bool postUnavailable;

  /// Whether the last bubble of a group gets the tail corner.
  final bool tail;

  /// Whether a report handler is honoured.
  final bool reportable;
  final String status;
  final bool dimmed;
  final bool failed;
  final String? retryId;
  final String? discardId;
  final int deliveryState;
  final bool isSending;
  final bool isDisappearing;

  /// Drawn as "Edited" under the bubble.
  final bool edited;

  bool get hasCard => shared != null || idCard;
}

/// What a screen reader says of a card: who wrote it and what it says, or
/// that it is unavailable. Never the post's link.
String _sharedPostLabel(posts.EmbeddedPost post) {
  if (post.unavailable) return 'Post unavailable';
  final author = post.author;
  final name = author.displayName.isEmpty
      ? '@${author.handle}'
      : author.displayName;
  return [
    'by $name',
    // The card's tick is excluded with the rest of it: it is said here.
    ?verifiedKindOf(
      brand: author.verified,
      subscriber: author.subscriptionVerified,
    )?.label,
    if (author.displayName.isNotEmpty) '@${author.handle}',
    if (post.text.isNotEmpty) post.text,
    ?spokenMedia(post.media),
  ].join(', ');
}

Rect _globalRect(BuildContext context) {
  final box = context.findRenderObject();
  if (box is! RenderBox || !box.hasSize) return Rect.zero;
  return box.localToGlobal(Offset.zero) & box.size;
}

class _ReportIntent extends Intent {
  const _ReportIntent();
}

/// Enter: the menu while the bubble itself has the focus. On a button inside
/// it (a photo, a voice message's Play) it is left to that button.
class _EnterIntent extends Intent {
  const _EnterIntent();
}

class _ReplyIntent extends Intent {
  const _ReplyIntent();
}

/// The ways to ask for the report menu on a peer's bubble: a long press
/// or a secondary click anywhere on it, and from the keyboard Shift+F10, the
/// context-menu key or Enter while the bubble has focus. R there starts a
/// reply, where [onReply] is set.
///
/// - Focus: the bubble is a tab stop only while it is reportable (this widget
///   exists only then, so a caller's own messages and tombstones never take
///   focus); a 2dp ring in the accent shows keyboard focus and nothing shows on
///   a pointer press.
/// - The browser's own right-click menu is switched off while the pointer is
///   over the bubble ([BrowserContextMenuGuard]) so it does not open on top of
///   ours; the page's text fields keep it.
class _ReportableBubble extends StatefulWidget {
  const _ReportableBubble({
    required this.onReport,
    required this.onReply,
    required this.shape,
    required this.child,
  });

  final void Function(MessageMenuAnchor anchor) onReport;
  final VoidCallback? onReply;
  final BorderRadiusGeometry shape;
  final Widget child;

  @override
  State<_ReportableBubble> createState() => _ReportableBubbleState();
}

class _ReportableBubbleState extends State<_ReportableBubble> {
  static const _shortcuts = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.f10, shift: true): _ReportIntent(),
    SingleActivator(LogicalKeyboardKey.contextMenu): _ReportIntent(),
    SingleActivator(LogicalKeyboardKey.enter): _EnterIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter): _EnterIntent(),
  };
  static const _withReply = <ShortcutActivator, Intent>{
    ..._shortcuts,
    SingleActivator(LogicalKeyboardKey.keyR): _ReplyIntent(),
  };

  final _node = FocusNode(debugLabel: 'message bubble');

  @override
  void dispose() {
    _node.dispose();
    super.dispose();
  }

  void _openMenu() =>
      widget.onReport(MessageMenuAnchor(_globalRect(context), touch: false));

  /// Whether the press that is on is a finger's.
  bool _touch = true;

  @override
  Widget build(BuildContext context) {
    final report = widget.onReport;
    final reply = widget.onReply;
    return BrowserContextMenuGuard(
      child: FocusableActionDetector(
        focusNode: _node,
        shortcuts: reply == null ? _shortcuts : _withReply,
        actions: {
          _ReplyIntent: CallbackAction<_ReplyIntent>(
            onInvoke: (_) {
              reply?.call();
              return null;
            },
          ),
          _ReportIntent: CallbackAction<_ReportIntent>(
            onInvoke: (_) {
              _openMenu();
              return null;
            },
          ),
          _EnterIntent: _EnterAction(_node, _openMenu),
        },
        child: GestureDetector(
          onLongPressDown: (d) => _touch = d.kind != PointerDeviceKind.mouse,
          onLongPressStart: (d) => report(
            MessageMenuAnchor(d.globalPosition & Size.zero, touch: _touch),
          ),
          onSecondaryTapUp: (d) => report(
            MessageMenuAnchor(d.globalPosition & Size.zero, touch: false),
          ),
          child: AppFocusEdge(
            shape: RoundedRectangleBorder(borderRadius: widget.shape),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _EnterAction extends Action<_EnterIntent> {
  _EnterAction(this.node, this.open);

  final FocusNode node;
  final VoidCallback open;

  @override
  bool isEnabled(_EnterIntent intent) => node.hasPrimaryFocus;

  @override
  void invoke(_EnterIntent intent) => open();
}
