import '../../message_pins.dart';

import 'package:flutter/foundation.dart';

import '../../../../../core/network/app_exception.dart';
import '../../../../../gen/dzeroth/common/v1/common.pb.dart'
    show AuthorSnapshot;
import '../../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../message_disclosure.dart';
import '../sender/message_content_codec.dart';

/// Which thread: an existing conversation, or a first message to a person (draft thread).
final class ThreadRef {
  const ThreadRef.conversation(String this.conversationId)
    : recipientUserId = null;

  /// Second re-read R1: the ONLY way to address a person. The ref is `AuthorSnapshot.user_id`, the same field (and
  /// so the same id kind) as a conversation header's `peer.userId`; no constructor takes a bare string for a person.
  factory ThreadRef.recipientOf(AuthorSnapshot person) =>
      ThreadRef._recipient(person.userId);
  const ThreadRef._recipient(String this.recipientUserId)
    : conversationId = null;
  final String? conversationId;
  final String? recipientUserId; // AuthorSnapshot.user_id of the person (R1), never another field

  @override
  bool operator ==(Object other) =>
      other is ThreadRef &&
      other.conversationId == conversationId &&
      other.recipientUserId == recipientUserId;

  @override
  int get hashCode => Object.hash(conversationId, recipientUserId);
}

/// The one state of a conversation's encryption on this device. Exactly one value at a time; when several
/// hold, the pipeline reports the first in this order.
enum ConversationEncryptionState {
  pendingRequest, // R10: an incoming request the user has not accepted. No lines, no code, no device state.
  waitingForDevice, // MP:186: this device has no group state and no usable welcome. Cannot send.
  stuck, // R7: lost pending commit or an unprocessable commit. Cannot send.
  changesBlocked, // M5: this device's add or remove was undone twice today. M5 stops this device's COMMITS
  // for the day; sends are blocked only while an unknown device is present (the usual case).
  // The pipeline reports this state with canSend TRUE when no member is unattributed:
  // screens decide the composer from `canSend`, never from this state. Reported BEFORE
  // unknownDevice, because the unknown device is usually still present when M5 fires and
  // only this state carries the offer (wait, block, reset).
  unknownDevice, // M2: an unattributed member. No sends, no code.
  listUnverifiable, // M2: a device list answered CANNOT_MESSAGE, FEATURE_DISABLED or a failure. Sends continue, no code.
  // Not reported for a routine GetKeyDevices cap or rate limit (pilot gate 5.2: keep the list, no
  // warning). One exception (security read M4): a list deferred for longer than 30 minutes while a
  // member of this conversation is unattributed is reported as listUnverifiable.
  peerHasNoDevice, // R11 / spec 7.4: reported ONLY when the conversation is already encrypted, or the peer's device
  // list is non-empty and no key package is usable. NEVER for a first message to a peer whose
  // list is empty: the server answers "no flag" and "flag but no device" identically, so that
  // message goes out as an ordinary not-encrypted message (`send` answers notEncrypted). Cannot send.
  sendPaused, // R7: the epoch must advance before the next encrypt. Typed text waits.
  syncing, // R7: not yet synced since start. Typed text waits.
  ready,
}

final class ConversationSecurity {
  const ConversationSecurity({
    required this.state,
    this.canSend = true,
    this.canReset = false,
    this.sentRequest = false,
    this.myDevices = 0,
    this.theirDevices = 0,
  });
  final ConversationEncryptionState state;
  final bool canSend; // false: the composer is replaced by the state's notice. The ONLY input to the composer
  // decision: a state does not imply a value (changesBlocked can come with canSend true).
  final bool canReset; // the contract and the flag allow THIS device to reset the conversation now
  // (stuck member; waiting 24 h; M5 offer). Always false with the flag not on, and always
  // false in a request this user sent (no commits, no reset there), even when stuck.
  final bool sentRequest; // the caller's own request, not yet accepted: no code and no device counts (gate 5.3)
  final int myDevices; // members pinned mine / theirs in the current group (R4); 0 when not a member
  final int theirDevices;
}

enum EncryptedMessageState { visible, undecryptable, removed, deletedAccount }

enum SendProgress { delivered, sending, waiting, notSent }

enum SendProblem {
  none,
  retryable, // a failed attempt the user may retry ("Not sent. Tap to retry"); as a `refused` outcome of
  // `send`: the device lookup of the start path could not be read, nothing was saved or sent
  // (security read H1)
  blocked, // the conversation cannot send now (unknownDevice, changesBlocked, stuck, waitingForDevice)
  peerHasNoDevice, // "They can't receive encrypted messages yet" (only where the state of that name is reported)
  tryTomorrow, // R6 step 4: the per-target claim cap ("Try again tomorrow")
  refused, // a definitive server refusal; [DecryptedMessage.error] carries the typed reason
  // Plan 6 Task 1.B: `e2ee_required` is on and this device may not start
  // encryption (`e2ee_dm` off or unknown): a conversation that is not
  // encrypted yet gets no send at all, neither plaintext nor encrypted. Only
  // as a `refused` outcome of `send`; never on a stored row.
  requiredUnavailable,
  // Plan 6 Task 1.B (security review L5): `e2ee_required` is on and this
  // device cannot hold a vault (no port, or the vault is `unsupported`):
  // nothing can be encrypted here, so nothing is sent. Same rules as above.
  requiredNotOnThisDevice,
}

enum SystemLineKind {
  encryptionReset,
  deviceAdded,
  deviceRemoved,
  unknownDevice,
  disappearingTimerChanged,
}

enum LineSide { mine, theirs, unattributed }

/// One row of an encrypted thread. No subclass defines toString.
sealed class ThreadEntry {
  const ThreadEntry({required this.id, required this.at});
  final String id; // message id, the outbox local id while unsent, or the system line id. 32 hex or a UUID.
  final DateTime at; // display time (UTC)
}

enum ReplyQuoteKind {
  text, // [ReplyQuote.text] is what the original says now
  sharedPost, // the original shares a post: it has no text to show
  gone, // deleted, expired, cleared, never received or not verified: nothing of it is told
}

/// What a message replies to, looked up in THIS device's vault when the thread is read. Never what the sender says the
/// original was: the sender names an id and nothing else. Compares by value; no `toString` (it holds readable text).
final class ReplyQuote {
  const ReplyQuote({
    required this.messageId,
    required this.kind,
    this.mine = false,
    this.text = '',
  });

  final String messageId;
  final ReplyQuoteKind kind;
  final bool mine; // whose the original is; false when gone
  final String text; // one line, '' unless [kind] is text

  @override
  bool operator ==(Object other) =>
      other is ReplyQuote &&
      other.messageId == messageId &&
      other.kind == kind &&
      other.mine == mine &&
      other.text == text;

  @override
  int get hashCode => Object.hash(messageId, kind, mine, text);
}

final class DecryptedMessage extends ThreadEntry {
  const DecryptedMessage({
    required super.id,
    required super.at,
    required this.mine,
    this.state = EncryptedMessageState.visible,
    this.check = MessageCheck.ok,
    this.text = '',
    this.sharedPostId = '',
    this.attachment,
    this.forwarded = false,
    this.progress = SendProgress.delivered,
    this.problem = SendProblem.none,
    this.error,
    this.canReport = false,
    this.waitingToDecrypt = false,
    this.checkDetail,
    this.deliveryState = 0,
    this.deliveredAt,
    this.seenAt,
    this.expiresAt,
    this.editedAt,
    this.reactions = const [],
    this.needsUpdate = false,
    this.replyToMessageId = '',
    this.quote,
  });

  /// The message this one replies to: a message id, or '' (no reply, or an id that is none).
  final String replyToMessageId;

  /// That message as this device has it. Set by [EncryptedMessaging.watchThread] on every entry with a
  /// [replyToMessageId]; null elsewhere.
  final ReplyQuote? quote;

  DecryptedMessage withQuote(ReplyQuote? quote) => DecryptedMessage(
    id: id,
    at: at,
    mine: mine,
    state: state,
    check: check,
    text: text,
    sharedPostId: sharedPostId,
    attachment: attachment,
    forwarded: forwarded,
    progress: progress,
    problem: problem,
    error: error,
    canReport: canReport,
    waitingToDecrypt: waitingToDecrypt,
    checkDetail: checkDetail,
    deliveryState: deliveryState,
    deliveredAt: deliveredAt,
    seenAt: seenAt,
    expiresAt: expiresAt,
    editedAt: editedAt,
    reactions: reactions,
    needsUpdate: needsUpdate,
    replyToMessageId: replyToMessageId,
    quote: quote,
  );

  /// Content of a type this build does not know: it has no text here, and is
  /// shown as "update the app".
  final bool needsUpdate;

  /// Gate item 26 (owner decision b of 2026-11-20): [check] with its detail, so the report sheet can tell a real
  /// commitment mismatch (`mismatch`) from a report key of the wrong length (`badReportKey`, which the server can
  /// still verify); both are [MessageCheck.unverified]. When set, `checkDetail.check == check`. The pipeline sets it on
  /// every stored row; null only from a source that does not know it, which a reader treats as [check] alone (an
  /// unverified row without a detail counts as a mismatch).
  final MessageCheckDetail? checkDetail;

  /// True only with state == undecryptable: this device still holds the message and will try to decrypt it again
  /// (it is not stored yet). It has no text, no side (mine == false), no report and no preview or search hit.
  final bool waitingToDecrypt;
  final bool mine; // from the MLS sender device's pinned side (R7), never the server's from_self.
  // For an `undecryptable` row it is true only for a lost own send (R7); every other
  // undecryptable row has mine == false, own or not. Screens never take a side from
  // an undecryptable row.
  final EncryptedMessageState state;
  final MessageCheck check; // meaningful only for `visible`; unverified and undecodable carry no text
  final String text; // '' unless visible and check == ok
  final String sharedPostId; // '' unless visible and check == ok

  /// An encrypted image (phase 3.7); null unless visible and check == ok. Its key opens the file.
  final pb.MessageAttachment? attachment;

  /// It came from another chat; which one, and who wrote it, is not known.
  final bool forwarded;
  final SendProgress progress; // `delivered` for every received message; an own unsent row is not delivered.
  // A message sent on a provisional group (R6) is `sending` until it is confirmed.
  final SendProblem problem; // != none only with progress == notSent
  final AppException? error; // only with problem == refused
  final bool canReport; // the peer's (not mine) visible message whose exact bytes are still on this device (R13)
  /// 0 = sent (server ack), 1 = delivered (peer decrypted), 2 = seen (peer read).
  final int deliveryState;
  final DateTime? deliveredAt;
  final DateTime? seenAt;
  final DateTime? expiresAt;
  final DateTime? editedAt;

  /// Reactions on this message, most used first (empty for placeholders).
  final List<ReactionSummary> reactions;
}

/// One emoji's reactions on a message: how many, and whether one is the
/// caller's.
final class ReactionSummary {
  const ReactionSummary({
    required this.emoji,
    required this.count,
    this.mine = false,
  });

  final String emoji;
  final int count;
  final bool mine;
}

/// Whether [emoji] is acceptable as a reaction: 1 to 8 code points, at most
/// 32 UTF-16 units, with no ASCII letter, digit or white space (a single
/// emoji grapheme, its modifiers and joiners). Checked on send and receive.
bool validReactionEmoji(String emoji) {
  if (emoji.isEmpty || emoji.length > 32) return false;
  final runes = emoji.runes.toList();
  if (runes.length > 8) return false;
  for (final r in runes) {
    if (r < 0x80 && r != 0x23 && r != 0x2A) {
      // ASCII is allowed only as a keycap base (#, *); digits are excluded
      // with the rest.
      return false;
    }
  }
  return true;
}

final class SystemLineEntry extends ThreadEntry {
  const SystemLineEntry({
    required super.id,
    required super.at,
    required this.kind,
    this.side,
  });
  final SystemLineKind kind;
  final LineSide? side; // for deviceAdded / deviceRemoved. A device's OWN joining is never reported
  // as deviceAdded/mine on that device itself.
}

final class EncryptedThread {
  const EncryptedThread({
    this.conversationId,
    this.entries = const [],
    this.hasMore = false,
    required this.security,
    this.unreadableUnsent = const [],
    this.setAsideUnsent = const {},
    this.pinned = const [],
  });

  /// The pinned messages of the conversation that are still here, the last pinned first; at most [kMaxPinsShown].
  final List<PinnedMessage> pinned;
  final String? conversationId; // null for a draft whose conversation id is not known yet (K2 gives it)
  final List<ThreadEntry> entries; // newest first; own unsent rows included; nothing at or before cleared_at
  final bool hasMore; // older rows exist in the vault
  final ConversationSecurity security;

  /// Gate item 18 (a flag-on gate): own unsent rows of this conversation that no longer open on this device (their
  /// text, time and state are not known). Nothing of the conversation is sent past them, so its sends wait until each
  /// is deleted with [EncryptedMessaging.deleteUnreadableUnsent]. Opaque handles, random per run (never the row's
  /// key; SA L2), stable while the run lasts: never displayed, logged or sent.
  /// Empty for a draft whose conversation id is not known yet.
  final List<String> unreadableUnsent;

  /// Those of [unreadableUnsent] that were set aside: they will never open, and the messages behind them go out
  /// (`OutboxQuarantine`). The others may still open, and hold the conversation's sends.
  final Set<String> setAsideUnsent;
}

enum SendOutcomeKind { queued, notEncrypted, refused }

final class SendOutcome {
  const SendOutcome(
    this.kind, {
    this.conversationId,
    this.problem = SendProblem.none,
    this.error,
  });
  final SendOutcomeKind
  kind; // queued: saved on this device (stage plain), shown by watchThread.
  // notEncrypted: nothing was saved; the caller sends through MessagingRepository as today.
  // Also the answer for a first message to a peer whose device list is READABLE and empty.
  // NEVER for a conversation (or a recipient) this device has ever known as encrypted
  // (the vault's known set or the cached row's sticky encrypted marker), and NEVER
  // while a vault exists on this device and is not ready (security read C1).
  // NEVER while `e2ee_required` is in the caller's enabled features (Plan 6
  // Task 1.B): an empty peer list is then refused(peerHasNoDevice), and with
  // the flag off refused(requiredUnavailable); no vault with the flag on is
  // refused(blocked), and a vault this platform cannot hold is
  // refused(requiredNotOnThisDevice).
  // refused: nothing was saved; show [problem] / [error]. Returned ONLY from
  // the start path of an encryption, or in place of notEncrypted under
  // `e2ee_required` (see above): peerHasNoDevice with a non-empty list,
  // tryTomorrow, blocked,
  // retryable when the device lookup could not be read (H1), a first-attempt server
  // refusal of the init), and `blocked` while a vault on this device is not ready
  // (C1: no conversation can be classified then). In an existing encrypted conversation
  // `send` returns before the network call, so a later refusal arrives as the row's
  // `notSent` / `problem` through watchThread, never as `refused`.
  final String? conversationId; // known for an existing conversation, or once the claim answered
  final SendProblem problem;
  final AppException? error;
}

/// `unavailable` also covers a member not yet attributed (attribution pending or deferred) and a provisional
/// group (security read H3); counts are 0 with it.
enum NoCodeReason {
  pendingRequest,
  sentRequest,
  notAMember,
  unknownDevice,
  listUnverifiable,
  unavailable,
}

final class SecurityCode {
  const SecurityCode({
    this.digits,
    this.reason,
    this.myDevices = 0,
    this.theirDevices = 0,
  });
  final String?
  digits; // exactly 60 ASCII digits (12 groups of 5), or null with [reason]
  final NoCodeReason? reason;
  final int myDevices;
  final int theirDevices;
}

enum PreviewKind {
  text,
  sharedPost,
  removed,
  deletedAccount,
  undecryptable,
  unverified,
  undecodable,
  generic,
}

final class ConversationPreview {
  const ConversationPreview({
    required this.kind,
    this.text = '',
    this.mine = false,
  });
  final PreviewKind
  kind; // generic: an unaccepted incoming request (R10), or no local copy yet
  final String
  text; // only for kind == text; a single line, at most 140 characters
  final bool mine;
}

final class EncryptedSearchHit {
  const EncryptedSearchHit({
    required this.conversationId,
    required this.messageId,
    required this.at,
    required this.mine,
    required this.text,
  });
  final String conversationId;
  final String messageId;
  final DateTime at;
  final bool mine;
  final String text;
}

final class OwnDevice {
  const OwnDevice({
    required this.ref,
    required this.thisDevice,
    this.addedAt,
    this.lastSeenAt,
    this.inactive = false,
    this.inDirectory = true,
    this.inConversations = false,
    this.heldUntil,
    this.code,
  });
  final String
  ref; // opaque handle for removeDevice; never displayed, never logged
  final bool thisDevice;
  final DateTime? addedAt; // KeyDevice.created_at; null when the device is not in the directory answer
  final DateTime? lastSeenAt; // KeyDevice.last_seen_at
  final bool
  inactive; // KeyDevice.inactive (K5): not seen for 30 days; NOT removed
  final bool inDirectory; // listed by ListMyKeyDevices
  final bool inConversations; // pinned `mine` in at least one group stored in this vault (R4)
  final DateTime? heldUntil; // KeyDevice.held_until (audit P1-14): no new messages until another device approves it or this passes
  final String? code; // Keys audit K-5: the device code of KeyDevice.signature_public_key, set only while held; both devices show it
}

final class OwnDeviceList {
  const OwnDeviceList({this.devices = const [], this.directoryKnown = true});
  final List<OwnDevice> devices; // this device first, then oldest first
  final bool directoryKnown; // false: ListMyKeyDevices could not be read; the list is vault membership only
}

/// What `discardUnsent` did (gate items 14, 15, 23). Screens show the line `unsentDiscardText` gives (none for
/// `discarded`, `delivered` and `none`: the thread shows the result).
enum UnsentDiscard {
  discarded, // the row is deleted; it was not delivered, as far as this device knows
  stopped, // the first message of a new encrypted conversation was stopped: its group is gone and the row is a
  // failed, retryable row; or another device's start came first and the row may wait and go out there
  // ("may wait", never "the conversation is gone")
  delivered, // the server held the first message: nothing to discard (the thread shows it delivered)
  held, // nothing changed: the server may hold it, or a send of it may still land ("may still be delivered", never a
  // promise of delivery)
  notDecided, // nothing changed: what the server holds could not be checked now ("try again")
  none, // no unsent row with that id (unknown, already delivered or deleted, or no ready vault)
}

/// What `removeDevice` returned once RemoveKeyDevice answered (lane D, removal design section 4).
final class DeviceRemoval {
  const DeviceRemoval({this.otherSessionsEnded});

  /// The server's `other_sessions_ended`: true when it also ended the account's other sessions (`device_sign_out` on
  /// for the caller), false when it did not; null when no answer of this call says (a removal an earlier call
  /// already carried out, finished now). Screens key the removed text on it only with `device_sign_out` on.
  final bool? otherSessionsEnded;
}

/// Why `resetConversation` refused for a reason the server's typed errors do not cover.
enum ResetRefusal {
  notAccepted, // the conversation is not accepted yet (a request): there is nothing to reset
  peerHasNoDevice, // the peer has no claimable device: a reset would have nobody to encrypt to
}

/// Thrown by `resetConversation` for exactly those two cases. 5a throws this, never its internal
/// E2eeActionException. No toString.
final class ResetRefusedException implements Exception {
  const ResetRefusedException(this.reason);
  final ResetRefusal reason;
}

/// What a message control of the port (an edit, a delete for everyone, a
/// timer change) answered. `done`: saved on this device and on its way (it
/// goes out like a message, and applies on every device of the chat once
/// delivered). `tooLate`: the 15-minute edit window has passed.
/// `unavailable`: not possible now (no ready vault, the message is not the
/// caller's or not delivered yet, the chat cannot be written to).
/// `editLimit`: the message has every edit it can have.
enum MessageControlResult { done, tooLate, editLimit, unavailable }

abstract interface class EncryptedMessaging {
  /// Pins the stored visible message [messageId] of [conversationId] for both
  /// sides, or unpins it. Goes out as an encrypted control.
  Future<MessageControlResult> pin(
    String conversationId,
    String messageId, {
    required bool pinned,
  });

  /// Reacts to the stored visible message [messageId] of [conversationId]
  /// with [emoji] ([validReactionEmoji]), or takes the caller's reaction back
  /// with [remove]. Goes out as an encrypted control (one reaction per side
  /// per message: a new one replaces the old).
  Future<MessageControlResult> react(
    String conversationId,
    String messageId,
    String emoji, {
    bool remove = false,
  });

  /// The person has seen [conversationId] up to a peer message sent at
  /// [upTo] (the newest one shown). Sends a batched, encrypted READ receipt
  /// when this account's read receipts are on; nothing otherwise, and
  /// nothing for a request not accepted yet. Best effort, never throws.
  void noteRead(String conversationId, DateTime upTo);

  // ----- this device -----
  /// R17: true once this device, after a confirmed registration, was missing from two consecutive successful
  /// ListMyKeyDevices answers. The pipeline has then stopped syncing, decrypting and sending. It returns to false
  /// when two consecutive successful answers list this device again (security read M5); nothing is deleted either way.
  ValueListenable<bool> get removedElsewhere;

  /// The removed card's non-destructive "Check again" (security read M5): one ListMyKeyDevices read now, counted
  /// toward the two consecutive listed answers that clear [removedElsewhere]. No-op when not removed elsewhere.
  Future<void> checkRemovedAgain();

  /// R17 choice "set up again": new device id, old group states deleted, local messages kept. Needs the flag on;
  /// throws FeatureDisabledException otherwise, and StateError when the device is not removed elsewhere (screens
  /// call it only from the removed-elsewhere card).
  Future<void> setUpDeviceAgain();

  /// Runs the device registration again now (after the user removed a device at the 5-device limit). Maps to
  /// `DeviceKeysService.retryNow()`: it clears the device-limit latch for the current vault and registers; it does
  /// nothing for the other latches (key mismatch, unusable device).
  Future<void> retryDeviceSetup();

  // ----- threads -----
  /// Synchronous: this vault has ever recorded an encryption fact for the conversation (a first-saw generation, a
  /// welcome, a provisional or stored group, a stored message, or the repository saying it is MLS; security read C1);
  /// lets an offline start open it. False before the vault is ready.
  bool hasLocal(String conversationId);

  /// Emits the current thread at once (from the vault only: works offline and with the flag off), then on every
  /// change. Listening counts as "the conversation is open" (R8 delete-for-me check, R9 self-update, sync). Errors
  /// are never emitted; a failure is a state. There is NO "not encrypted" state: for a ThreadRef the pipeline knows
  /// nothing about, the stream emits an empty thread with `state == ready`, `canSend` true and no entries. Whether
  /// a conversation is encrypted is decided by the caller (the header's `encryption`, local rows, `hasLocal`), never
  /// by this stream. A `ThreadRef.recipientOf` stream keeps emitting after the conversation id becomes known, with
  /// `conversationId` set.
  ///
  /// The stream ENDS (done, no error) when the vault it reads changes: sign-out, another user, a lost lock, a new
  /// vault (memory across accounts, gate item 30). A screen still showing the thread then calls [watchThread] again
  /// and listens to the new stream (5b Task 14; branch review CR m3).
  Stream<EncryptedThread> watchThread(ThreadRef ref);

  /// Widens the window of [watchThread] by one page (50 rows) from the vault; the stream re-emits.
  Future<void> loadOlder(ThreadRef ref);

  /// Saves the text on this device (R7 stage plain) and sends it when the pipeline may. [localId] is the caller's
  /// id for the row (a UUID); it stays the row's [ThreadEntry.id] until the message is delivered. NOT instant for a
  /// conversation that is not encrypted yet: it awaits one device lookup and, when encryption starts, a claim (network,
  /// 40 s deadline each) before it answers; for an existing encrypted conversation it returns without waiting for the
  /// network. Callers show their normal sending state while the future is pending. It answers `notEncrypted` only
  /// when the conversation was never known as encrypted on this device AND either the peer's device list was read
  /// and is empty or this device may not start encryption (the flag is not on); see [SendOutcome] (security read
  /// C1, H1). The idempotency key on the wire is
  /// the pipeline's own, never [localId]. Throws ArgumentError for a text over the content limit or a [localId] that
  /// is already an unsent row (programming errors: the composer's own length limit keeps text under it).
  ///
  /// [replyToMessageId]: the delivered message this one replies to, '' for none (an ArgumentError when it is not a
  /// message id). It travels only inside the encryption.
  Future<SendOutcome> send({
    required ThreadRef to,
    required String localId,
    required String text,
    String sharedPostId = '',
    pb.MessageAttachment? attachment,
    bool forwarded = false,
    String replyToMessageId = '',
  });

  /// The user tapped a "Not sent. Tap to retry" row. An unknown id is a no-op.
  Future<void> retrySend(String localId);

  /// Gate items 14 and 15: the user discards the own unsent row [localId] (offer it on every own row that is not
  /// delivered). The first message of a new encrypted conversation, while its start is not answered, goes through the
  /// pipeline's init discard with its rules (`stopped`, `delivered`, `held`, `notDecided`); any other row is deleted
  /// when the server has not accepted it as far as this device knows (`discarded`; else `held`; `notDecided` when the
  /// deletion itself failed), and the
  /// conversation's next waiting row is then started again (F1). Never throws; an unknown id, and no ready vault,
  /// answer `none`. Makes network calls only for the checks the answer needs, and for the next row's start.
  Future<UnsentDiscard> discardUnsent(String localId);

  /// Gate item 18 (a flag-on gate): deletes the unreadable unsent row [ref] of [conversationId] (one of
  /// [EncryptedThread.unreadableUnsent]), by its key, on this device only. No network call and no plaintext: nothing
  /// of the row can be read. True when it was deleted; false for a ref that is not an unreadable row of that
  /// conversation (a readable row is never deleted here), and with no ready vault. Never throws. The thread
  /// re-emits; the rows that waited behind it go out with the next send or the user's [retrySend] of one of them.
  Future<bool> deleteUnreadableUnsent(String conversationId, String ref);

  /// R6 step 5 / M5 / stuck member: replaces the conversation's group. Throws FeatureDisabledException with the flag
  /// not on, RateLimitedException at a daily cap (reset, commit or claim), the server's typed AppException for any
  /// other server refusal, and ResetRefusedException(notAccepted | peerHasNoDevice) for the two refusals above.
  Future<void> resetConversation(String conversationId);

  // ----- message controls -----
  /// Edits the caller's own delivered message [messageId] to [text], for 15 minutes after it was sent. Sent inside
  /// the encryption as an edit control (the server sees a control message only); every device of the chat replaces
  /// the text and marks it edited. Never throws; ArgumentError only for a text over the content limit.
  Future<MessageControlResult> editMessage(
    String conversationId,
    String messageId,
    String text,
  );

  /// Deletes the caller's own delivered message [messageId] for everyone: a delete control inside the encryption,
  /// then the server's copy is tombstoned (TombstoneOwnMessage) so a device that has not fetched it yet never reads
  /// it. Never throws.
  Future<MessageControlResult> deleteForEveryone(
    String conversationId,
    String messageId,
  );

  /// Deletes [messageId] from this device only (its text is wiped; the row is kept so a re-sync never brings it
  /// back). No network call. False when there is no such message or no ready vault. Never throws.
  Future<bool> deleteForMe(String conversationId, String messageId);

  /// The conversation's disappearing-messages timer in seconds (0 = off), as this device last applied it.
  Future<int> disappearingTimer(String conversationId);

  /// Sets the disappearing-messages timer: a timer control inside the encryption, applied on every device of the
  /// chat (with a system line). New messages then carry it and are wiped on each device when it runs out. Never
  /// throws.
  Future<MessageControlResult> setDisappearingTimer(
    String conversationId,
    int ttlSeconds,
  );

  // ----- security code (R4) -----
  Future<SecurityCode> securityCode(String conversationId);

  // ----- inbox and search (R14: computed from the vault in memory) -----
  Future<Map<String, ConversationPreview>> previews(
    Iterable<String> conversationIds,
  );

  /// Ids of conversations whose newest row changed.
  Stream<String> get previewChanged;

  /// Case-insensitive substring search over visible, check-ok messages; newest first. Unaccepted incoming
  /// requests are excluded. [conversationId] null: every conversation.
  Future<List<EncryptedSearchHit>> search(
    String query, {
    String? conversationId,
    int limit = 200,
  });

  // ----- reports (R13) -----
  /// The exact decrypted MessageContent bytes of the peer's message as first received, and those of its edits; null
  /// when they are no longer on this device.
  Future<MessageDisclosure?> reportPayload(
    String conversationId,
    String messageId,
  );

  // ----- own devices (R4, R17) -----
  /// The directory list merged with the membership stored in the vault. A rate limit returns the last known list
  /// (directoryKnown stays true); offline or a failure returns vault membership with directoryKnown == false.
  Future<OwnDeviceList> ownDevices();

  /// RemoveKeyDevice, then the removal commits in the background (the persisted queue). Completes when the
  /// directory removal answered, with the server's `other_sessions_ended` ([DeviceRemoval]); rethrows its failure and
  /// queues nothing then. Works with the flag off (R1). [ref] is one of the last [ownDevices] answer or of
  /// [parkedRemovals]; anything else, and this device's own ref (the screen never offers it), is an ArgumentError.
  /// REAUTH_REQUIRED (ReauthRequiredException) parks the removal: it is kept, [needsReauth] turns true and the ref is
  /// in [parkedRemovals]; after the user confirmed it is them, call this again for the ref (it is sent at once).
  Future<DeviceRemoval> removeDevice(String ref);

  /// The new-device hold (audit P1-14): this device approves the held own device [ref] (one of the last
  /// [ownDevices] answer, never this device: ArgumentError). Reads a fresh own list for the device's directory key,
  /// signs the engine's fixed approval bytes with this device's key and sends ApproveKeyDevice. A device that is no
  /// longer held completes with no call. Rethrows the call's failure; StateError with no ready vault.
  Future<void> approveDevice(String ref);

  /// Conversations still waiting for a removal commit (parked ones included).
  ValueListenable<int> get removalsPending;

  /// Lane D (removal design section 4, "Task 11 queue"): true while a removal waits for the user to sign in again
  /// ([parkedRemovals] is not empty). The screen then asks "Confirm it's you" and calls [removeDevice] for each parked
  /// ref, or [dropRemoval] when the user gives one up. Not gated on `device_sign_out` (every REMOTE removal needs the
  /// sign-in). False with no ready vault.
  ValueListenable<bool> get needsReauth;

  /// The refs (as [OwnDevice.ref]) of the removals waiting for a re-sign-in; empty with no ready vault.
  ValueListenable<List<String>> get parkedRemovals;

  /// The user gives up the parked removal [ref]: it is dropped with no call. StateError for a ref that is not in
  /// [parkedRemovals], while its call is in flight, and with no ready vault (nothing is dropped then).
  Future<void> dropRemoval(String ref);
}
