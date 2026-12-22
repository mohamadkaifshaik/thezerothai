import 'message_controls.dart' show kMessageEditWindow;

/// What the menu of one message can offer.
enum MessageAction {
  reply,
  copy,
  forward,
  edit,
  pin,
  unpin,
  select,
  deleteForEveryone,
  deleteForMe,
  report,
}

/// The chat a message is in, as far as its menu cares.
enum MessageChat {
  /// One-to-one, not end-to-end encrypted.
  plain,

  /// One-to-one, end-to-end encrypted.
  encrypted,

  /// A group that is not end-to-end encrypted.
  plainGroup,

  /// An end-to-end encrypted group.
  encryptedGroup;

  bool get isGroup => this == plainGroup || this == encryptedGroup;
  bool get isEncrypted => this == encrypted || this == encryptedGroup;
}

/// What a screen knows about one message when its menu opens. The rules on top
/// of it are [messageActions] and [canReactTo], the same for both screens.
class MessageFacts {
  const MessageFacts({
    required this.chat,
    required this.mine,
    required this.shown,
    required this.age,
    this.hasText = true,
    this.known = true,
    this.stored = true,
    this.writable = true,
    this.canEdit = true,
    this.canReply = false,
    this.canReport = false,
    this.canForward = false,
    this.canPin = false,
    this.pinned = false,
  });

  final MessageChat chat;
  final bool mine;

  /// Its content is here and the server has it: not deleted, not unreadable,
  /// not still on its way.
  final bool shown;

  /// Since it was sent; null when that is not known.
  final Duration? age;

  /// It has text, which a photo may not.
  final bool hasText;

  /// Of a type this version of the app can write.
  final bool known;

  /// There is something on this device or the server to hide.
  final bool stored;

  /// The person can write to the chat, on this device, now.
  final bool writable;

  /// The composer is there and takes text: an edit is written in it.
  final bool canEdit;

  /// A reply can be started ([shown] and [writable] are not enough: a request,
  /// a flag).
  final bool canReply;

  /// Someone else's message, with reports on.
  final bool canReport;

  /// Messages can be forwarded here (the flag).
  final bool canForward;

  /// The person may pin messages for this chat (the flag, and in some groups
  /// admins only).
  final bool canPin;

  /// It is pinned now.
  final bool pinned;
}

/// What the menu of a message offers, in this order.
List<MessageAction> messageActions(MessageFacts m) {
  final own = m.mine && m.shown;
  final age = m.age;
  return [
    if (m.canReply) MessageAction.reply,
    // Everywhere (messages plan, decision D3): the person's own choice, of a
    // message they can read. See `copyMessageText`.
    if (m.shown && m.hasText) MessageAction.copy,
    if (m.canForward && m.chat.isEncrypted && m.shown && m.known)
      MessageAction.forward,
    if (own && m.known && m.canEdit && age != null && age < kMessageEditWindow)
      MessageAction.edit,
    if (m.canPin && m.chat.isEncrypted && m.shown && m.writable)
      m.pinned ? MessageAction.unpin : MessageAction.pin,
    if (m.stored) MessageAction.select,
    if (own && (m.writable || m.chat != MessageChat.encrypted))
      MessageAction.deleteForEveryone,
    if (m.stored) MessageAction.deleteForMe,
    if (m.canReport) MessageAction.report,
  ];
}

/// Whether the person can react to a message now.
bool canReactTo(MessageFacts m) => m.chat.isEncrypted && m.shown && m.writable;
