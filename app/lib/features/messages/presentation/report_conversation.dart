import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pb.dart'
    show ReportedMessageEdit;
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';
import '../../moderation/presentation/report_sheet.dart';
import '../domain/e2ee/pipeline/encrypted_messaging.dart';
import '../domain/message_disclosure.dart';
import '../domain/e2ee/sender/message_content_codec.dart'
    show MessageCheck, MessageCheckDetail;
import 'bloc/thread_cubit.dart' show isConversationId;
import 'e2ee/encryption_copy.dart';

/// The toast after a report was sent: the thread does not change.
const kReportSentText = 'Report sent';

/// The sentence the message report sheet adds under its intro: the reviewers
/// get this one message, nothing else of the conversation.
const kReportMessageDetail =
    'Only this message is shared with our reviewers, not the rest of the '
    'conversation.';

/// Whether [message] can be reported: the peer's own, still
/// visible message. The caller's messages and tombstones (no text is left to
/// review) are not offered; the server answers VALIDATION for the first and
/// NOT_FOUND for the second. A purged plaintext message (`text_removed`) is
/// not offered either, even when this device still shows its cached text: the
/// server holds no text to review and answers NOT_FOUND (Plan 6 PR 6-5).
bool canReportMessage(pb.Message message) =>
    !message.fromSelf &&
    !message.textRemoved &&
    message.state == MessageState.MESSAGE_STATE_VISIBLE &&
    isConversationId(message.id);

/// The `target_id` of a message report: `"<convId>:<msgId>"`, 32 lower-case hex
/// each. Throws [ArgumentError] for a message that cannot be
/// reported or an id of the wrong shape, so a malformed request is never sent.
String messageReportTargetId(String conversationId, pb.Message message) {
  if (!canReportMessage(message) || !isConversationId(conversationId)) {
    throw ArgumentError('This message cannot be reported');
  }
  return '$conversationId:${message.id}';
}

/// Opens the report sheet for one peer [message]: the shared
/// [showReportSheet] with `REPORT_TARGET_TYPE_MESSAGE`. A sent report ends
/// with the [kReportSentText] toast; the thread is not touched. No Block
/// follow-up is offered: Block is one tap away in the conversation menu.
Future<void> reportPeerMessage(
  BuildContext context, {
  required String conversationId,
  required pb.Message message,
  required String peerHandle,
}) async {
  final targetId = messageReportTargetId(conversationId, message);
  final messenger = ScaffoldMessenger.of(context);
  final outcome = await showReportSheet(
    context,
    targetType: ReportTargetType.REPORT_TARGET_TYPE_MESSAGE,
    targetId: targetId,
    subject: peerHandle.isEmpty ? 'this message' : "@$peerHandle's message",
    detail: kReportMessageDetail,
  );
  thankForReport(messenger, outcome);
}

/// The `target_id` of an encrypted message report: `"<convId>:<msgId>"`.
/// Throws [ArgumentError] unless [message] is the peer's visible message that
/// can be reported and both ids have the right shape.
String encryptedReportTargetId(
  String conversationId,
  DecryptedMessage message,
) {
  if (!message.canReport ||
      message.mine ||
      message.state != EncryptedMessageState.visible ||
      !isConversationId(conversationId) ||
      !isConversationId(message.id)) {
    throw ArgumentError('This message cannot be reported');
  }
  return '$conversationId:${message.id}';
}

/// The sheet's detail for [message]: the encrypted intro, and the unverified
/// sentence only for a real commitment mismatch (gate item 26). A message
/// whose report key had the wrong length is also `unverified`, but the
/// server can still verify it, so the sentence would be untrue for it. An
/// unverified row with no detail counts as a mismatch.
String encryptedReportDetail(DecryptedMessage message) {
  final unverified =
      message.check == MessageCheck.unverified &&
      message.checkDetail != MessageCheckDetail.badReportKey;
  return unverified
      ? '$kReportEncryptedDetail $kReportUnverifiedDetail'
      : kReportEncryptedDetail;
}

/// Opens the shared report sheet for one decrypted peer [message] (R13).
///
/// Called after the user chose "Report message". Reads the message's exact
/// bytes from the port once, and passes them into the sheet; nothing is sent
/// until the user presses "Send report" in that sheet, whose intro says what
/// is shared. No payload (null, empty, over 8192 bytes, or a failed read):
/// the [kReportUnavailableText] snackbar and no sheet. A failed read reaches
/// `UnexpectedErrorReporter` as a fixed `StateError('reportPayload')`.
Future<void> reportEncryptedMessage(
  BuildContext context, {
  required String conversationId,
  required DecryptedMessage message,
  required String peerHandle,
}) async {
  final targetId = encryptedReportTargetId(conversationId, message);
  final port = context.read<EncryptedMessaging?>();
  final reporter = context.read<UnexpectedErrorReporter>();
  final messenger = ScaffoldMessenger.of(context);
  MessageDisclosure? disclosure;
  try {
    disclosure = await port?.reportPayload(conversationId, message.id);
  } on Object catch (_, stack) {
    reporter.call(StateError('reportPayload'), stack);
  }
  if (!context.mounted) return;
  if (disclosure == null || !_validDisclosed(disclosure.payload)) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(kReportUnavailableText)));
    return;
  }
  final outcome = await showReportSheet(
    context,
    targetType: ReportTargetType.REPORT_TARGET_TYPE_MESSAGE,
    targetId: targetId,
    subject: peerHandle.isEmpty ? 'this message' : "@$peerHandle's message",
    detail: encryptedReportDetail(message),
    messagePayload: disclosure.payload,
    messageEdits: _editsOf(disclosure),
  );
  thankForReport(messenger, outcome);
}

bool _validDisclosed(Uint8List bytes) =>
    bytes.isNotEmpty && bytes.length <= kMaxDisclosedBytes;

List<ReportedMessageEdit> _editsOf(MessageDisclosure disclosure) => [
  for (final e in disclosure.edits)
    if (_validDisclosed(e.payload))
      ReportedMessageEdit(messageId: e.messageId, payload: e.payload),
];

/// The `target_id` of a group message report: `"<groupId>:<msgId>"`, 32
/// lower-case hex each (a group id has the conversation id shape). Throws
/// [ArgumentError] for an id of the wrong shape.
String groupMessageReportTargetId(String groupId, String messageId) {
  if (!isConversationId(groupId) || !isConversationId(messageId)) {
    throw ArgumentError('This message cannot be reported');
  }
  return '$groupId:$messageId';
}

/// Opens the report sheet for another member's group message
/// (`REPORT_TARGET_TYPE_GROUP_MESSAGE`). An encrypted group needs
/// [disclosure], the message's exact bytes on this device: without it the
/// [kReportUnavailableText] snackbar shows and nothing is sent. A plaintext
/// group sends none (the server holds the text). Only this one message is
/// shared, as the sheet says.
Future<void> reportGroupMessage(
  BuildContext context, {
  required String groupId,
  required String messageId,
  required String senderName,
  required bool encrypted,
  MessageDisclosure? disclosure,
}) async {
  final targetId = groupMessageReportTargetId(groupId, messageId);
  final messenger = ScaffoldMessenger.of(context);
  final shared = encrypted ? disclosure : null;
  if (encrypted && (shared == null || !_validDisclosed(shared.payload))) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(kReportUnavailableText)));
    return;
  }
  final outcome = await showReportSheet(
    context,
    targetType: ReportTargetType.REPORT_TARGET_TYPE_GROUP_MESSAGE,
    targetId: targetId,
    subject: senderName.isEmpty ? 'this message' : "$senderName's message",
    detail: encrypted ? kReportEncryptedDetail : kReportMessageDetail,
    messagePayload: shared?.payload,
    messageEdits: shared == null ? const [] : _editsOf(shared),
  );
  thankForReport(messenger, outcome);
}

/// `ThreadScreen.onReport` (the info menu's "Report @handle"): reports the
/// peer's account through the same sheet, `REPORT_TARGET_TYPE_ACCOUNT`.
Future<void> reportConversationPeer(
  BuildContext context,
  pb.Conversation conversation,
) async {
  final peer = conversation.peer;
  if (peer.userId.isEmpty) return;
  final messenger = ScaffoldMessenger.of(context);
  final outcome = await showReportSheet(
    context,
    targetType: ReportTargetType.REPORT_TARGET_TYPE_ACCOUNT,
    targetId: peer.userId,
    subject: peer.handle.isEmpty ? 'this account' : '@${peer.handle}',
  );
  thankForReport(messenger, outcome);
}

/// The "Report sent" toast for a finished report sheet; nothing for a
/// cancelled one or one the server already had (the sheet said so).
void thankForReport(ScaffoldMessengerState messenger, ReportOutcome outcome) {
  // Cancelled: nothing was sent. Already reported: the sheet said so (the
  // server had it), so no toast on top of that.
  if (outcome == ReportOutcome.cancelled ||
      outcome == ReportOutcome.alreadyReported) {
    return;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(const SnackBar(content: Text(kReportSentText)));
}
