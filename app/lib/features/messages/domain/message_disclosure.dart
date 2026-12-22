import 'dart:typed_data';

/// The largest payload a report carries, the message's or an edit's
/// (`moderation.proto`).
const int kMaxDisclosedBytes = 8192;

/// What a report of an encrypted message discloses: its exact bytes as first
/// received, and those of the edits this device holds, oldest first. Each can
/// be checked by the server against its own commitment, so no version can be
/// hidden by editing again. Never logged; defines no `toString`.
class MessageDisclosure {
  const MessageDisclosure(this.payload, {this.edits = const []});

  final Uint8List payload;
  final List<DisclosedEdit> edits;
}

/// One edit: the id of the control message that carried it, and its bytes.
class DisclosedEdit {
  const DisclosedEdit(this.messageId, this.payload);

  final String messageId;
  final Uint8List payload;
}
