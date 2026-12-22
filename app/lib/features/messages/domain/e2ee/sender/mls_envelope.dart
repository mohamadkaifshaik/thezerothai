import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';

/// Current explicit envelope schema version written by this client.
const int kMlsEnvelopeSchemaVersion = 2;

/// The first [pb.MessageContentType] number that is a control payload
/// (`messaging.proto`): a type this build does not know is shown as "update
/// the app" below it and ignored from it on. Edits and the other known control
/// types keep their lower numbers.
const int kFirstUnknownControlType = 64;

/// The type number of [content] when this build does not know it, else null.
/// protobuf keeps such a value among the unknown fields and answers
/// UNSPECIFIED for the field.
int? unknownEnvelopeType(pb.MessageContent content) {
  if (content.type != pb.MessageContentType.MESSAGE_CONTENT_TYPE_UNSPECIFIED) {
    return null;
  }
  final values = content.unknownFields.getField(_kTypeField)?.varints;
  return values == null || values.isEmpty ? null : values.last.toInt();
}

const int _kTypeField = 9;

/// Resolved logical type of a decrypted [pb.MessageContent], supporting both
/// legacy v1 payloads (schema_version == 0, inferred from populated fields)
/// and explicit v2+ payloads (type field).
pb.MessageContentType resolveEnvelopeType(pb.MessageContent content) {
  if (content.type != pb.MessageContentType.MESSAGE_CONTENT_TYPE_UNSPECIFIED) {
    return content.type;
  }
  if (content.hasDelete() && content.delete.targetMessageId.isNotEmpty) {
    return pb.MessageContentType.MESSAGE_CONTENT_TYPE_DELETE;
  }
  if (content.hasEdit() && content.edit.targetMessageId.isNotEmpty) {
    return pb.MessageContentType.MESSAGE_CONTENT_TYPE_EDIT;
  }
  if (content.hasReceipt() &&
      content.receipt.kind !=
          pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_UNSPECIFIED) {
    return pb.MessageContentType.MESSAGE_CONTENT_TYPE_RECEIPT;
  }
  if (content.hasTtlUpdate()) {
    return pb.MessageContentType.MESSAGE_CONTENT_TYPE_TTL_UPDATE;
  }
  if (content.hasReaction() && content.reaction.targetMessageId.isNotEmpty) {
    return pb.MessageContentType.MESSAGE_CONTENT_TYPE_REACTION;
  }
  if (content.hasMedia() && content.media.objectId.isNotEmpty) {
    return pb.MessageContentType.MESSAGE_CONTENT_TYPE_MEDIA;
  }
  return pb.MessageContentType.MESSAGE_CONTENT_TYPE_TEXT;
}

/// True when [content] is a non-display control message (delete, edit,
/// receipt, ttl update, reaction, or a control type this build does not know)
/// rather than a primary chat bubble.
bool isControlEnvelope(pb.MessageContent content) {
  final unknown = unknownEnvelopeType(content);
  if (unknown != null) return unknown >= kFirstUnknownControlType;
  final t = resolveEnvelopeType(content);
  return t == pb.MessageContentType.MESSAGE_CONTENT_TYPE_DELETE ||
      t == pb.MessageContentType.MESSAGE_CONTENT_TYPE_EDIT ||
      t == pb.MessageContentType.MESSAGE_CONTENT_TYPE_RECEIPT ||
      t == pb.MessageContentType.MESSAGE_CONTENT_TYPE_TTL_UPDATE ||
      t == pb.MessageContentType.MESSAGE_CONTENT_TYPE_REACTION ||
      t == pb.MessageContentType.MESSAGE_CONTENT_TYPE_PIN;
}

/// [isControlEnvelope] of serialized content; false for bytes that do not
/// decode.
bool isControlContent(List<int> bytes) {
  try {
    return isControlEnvelope(pb.MessageContent.fromBuffer(bytes));
  } on Object {
    return false;
  }
}

/// Maps [pb.MessageContentType] to [StoredMessageControlKind] for `vault_messages`.
int controlKindForEnvelope(pb.MessageContent content) =>
    (unknownEnvelopeType(content) ?? 0) >= kFirstUnknownControlType
    ? StoredMessageControlKind.unknown
    : switch (resolveEnvelopeType(content)) {
        pb.MessageContentType.MESSAGE_CONTENT_TYPE_DELETE =>
          StoredMessageControlKind.delete,
        pb.MessageContentType.MESSAGE_CONTENT_TYPE_EDIT =>
          StoredMessageControlKind.edit,
        pb.MessageContentType.MESSAGE_CONTENT_TYPE_RECEIPT =>
          StoredMessageControlKind.receipt,
        pb.MessageContentType.MESSAGE_CONTENT_TYPE_TTL_UPDATE =>
          StoredMessageControlKind.ttlUpdate,
        pb.MessageContentType.MESSAGE_CONTENT_TYPE_REACTION =>
          StoredMessageControlKind.reaction,
        pb.MessageContentType.MESSAGE_CONTENT_TYPE_PIN =>
          StoredMessageControlKind.pin,
        _ => StoredMessageControlKind.none,
      };

/// Computes the local expiration timestamp in microseconds for a decrypted
/// message, preferring explicit `expires_at_unix_ms` when set, else deriving
/// from `createdAtMicros + ttl_seconds * 1_000_000`. Returns null if the
/// message does not expire.
int? resolveExpiresAtMicros(
  pb.MessageContent content, {
  required int createdAtMicros,
}) {
  if (content.expiresAtUnixMs > Int64.ZERO) {
    return content.expiresAtUnixMs.toInt() * 1000;
  }
  if (content.ttlSeconds > Int64.ZERO) {
    return createdAtMicros + content.ttlSeconds.toInt() * 1000000;
  }
  return null;
}

/// Builders for v2 versioned MLS [pb.MessageContent] envelopes.
abstract final class MlsEnvelopeBuilder {
  static pb.MessageContent text({
    required String text,
    required List<int> reportKey,
    String sharedPostId = '',
    String replyToMessageId = '',
    int ttlSeconds = 0,
    int? expiresAtUnixMs,
  }) {
    final msg = pb.MessageContent(
      text: text,
      sharedPostId: sharedPostId,
      reportKey: reportKey,
      replyToMessageId: replyToMessageId,
      schemaVersion: kMlsEnvelopeSchemaVersion,
      type: pb.MessageContentType.MESSAGE_CONTENT_TYPE_TEXT,
    );
    if (ttlSeconds > 0) {
      msg.ttlSeconds = Int64(ttlSeconds);
    }
    if (expiresAtUnixMs != null && expiresAtUnixMs > 0) {
      msg.expiresAtUnixMs = Int64(expiresAtUnixMs);
    }
    return msg;
  }

  static pb.MessageContent deleteForEveryone({
    required String targetMessageId,
    required List<int> reportKey,
  }) => pb.MessageContent(
    reportKey: reportKey,
    schemaVersion: kMlsEnvelopeSchemaVersion,
    type: pb.MessageContentType.MESSAGE_CONTENT_TYPE_DELETE,
    delete: pb.MessageDelete(targetMessageId: targetMessageId),
  );

  static pb.MessageContent edit({
    required String targetMessageId,
    required String newText,
    required List<int> reportKey,
  }) => pb.MessageContent(
    reportKey: reportKey,
    schemaVersion: kMlsEnvelopeSchemaVersion,
    type: pb.MessageContentType.MESSAGE_CONTENT_TYPE_EDIT,
    edit: pb.MessageEdit(targetMessageId: targetMessageId, newText: newText),
  );

  static pb.MessageContent receipt({
    required pb.MessageReceiptKind kind,
    required List<int> reportKey,
    List<String> messageIds = const [],
    int watermarkUnixMs = 0,
  }) => pb.MessageContent(
    reportKey: reportKey,
    schemaVersion: kMlsEnvelopeSchemaVersion,
    type: pb.MessageContentType.MESSAGE_CONTENT_TYPE_RECEIPT,
    receipt: pb.MessageReceipt(
      kind: kind,
      messageIds: messageIds,
      watermarkUnixMs: Int64(watermarkUnixMs),
    ),
  );

  /// A reaction to [targetMessageId]: [emoji], or [remove] to take this
  /// side's reaction back.
  static pb.MessageContent pin({
    required String targetMessageId,
    required bool pinned,
    required List<int> reportKey,
  }) => pb.MessageContent(
    reportKey: reportKey,
    schemaVersion: kMlsEnvelopeSchemaVersion,
    type: pb.MessageContentType.MESSAGE_CONTENT_TYPE_PIN,
    pin: pb.MessagePin(targetMessageId: targetMessageId, pinned: pinned),
  );

  static pb.MessageContent reaction({
    required String targetMessageId,
    required String emoji,
    required List<int> reportKey,
    bool remove = false,
  }) => pb.MessageContent(
    reportKey: reportKey,
    schemaVersion: kMlsEnvelopeSchemaVersion,
    type: pb.MessageContentType.MESSAGE_CONTENT_TYPE_REACTION,
    reaction: pb.MessageReaction(
      targetMessageId: targetMessageId,
      emoji: emoji,
      remove: remove,
    ),
  );

  static pb.MessageContent ttlUpdate({
    required int ttlSeconds,
    required List<int> reportKey,
  }) => pb.MessageContent(
    reportKey: reportKey,
    schemaVersion: kMlsEnvelopeSchemaVersion,
    type: pb.MessageContentType.MESSAGE_CONTENT_TYPE_TTL_UPDATE,
    ttlUpdate: pb.MessageTtlUpdate(ttlSeconds: Int64(ttlSeconds)),
  );
}
