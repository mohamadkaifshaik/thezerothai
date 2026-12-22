import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;

// What an encrypted message can carry beside its text: a photo, a voice
// message. The file is an encrypted object of the chat; its key is in the
// message only.

typedef AttachmentKind = pb.MessageAttachmentKind;

const kImageAttachment = AttachmentKind.MESSAGE_ATTACHMENT_KIND_IMAGE;
const kVoiceAttachment = AttachmentKind.MESSAGE_ATTACHMENT_KIND_VOICE;

/// Content types an encrypted chat image may carry.
const kChatMediaMimeTypes = {'image/jpeg', 'image/png', 'image/webp'};

/// Content types of a voice message: what Android records (AAC with ADTS
/// headers) and what the browsers do.
const kVoiceMimeTypes = {'audio/aac', 'audio/mp4', 'audio/webm', 'audio/ogg'};

/// The longest voice message: at 24 kbit/s it stays under one sealed file.
const kMaxVoiceDuration = Duration(minutes: 5);

/// The bars of a voice message's waveform.
const kVoiceWaveformBars = 48;

/// The most bars taken from another app.
const kMaxVoiceWaveformBars = 64;

/// The largest edge a chat image may declare.
const kChatMediaMaxEdge = 8192;

/// The largest sealed file: 1 MiB, its nonce and its tag.
const kMaxSealedFileBytes = 1048576 + 28;

/// Whether [m] names an image this app can fetch and open: an object id of the
/// chat-media shape (`c/` or `g/`, at most 200 characters), a 32-byte key, an
/// image content type, a ciphertext size of 29 bytes to 1 MiB + 28, and edges
/// of at most [kChatMediaMaxEdge]. A message whose media fails this shows no
/// image (its text still shows).
bool validMessageMedia(pb.MessageMedia m) =>
    _validFile(m, kChatMediaMimeTypes) &&
    m.width <= kChatMediaMaxEdge &&
    m.height <= kChatMediaMaxEdge &&
    m.blurhash.length <= 64;

/// Whether this app can fetch, open and show [a].
bool validAttachment(pb.MessageAttachment a) => switch (a.kind) {
  kImageAttachment => validMessageMedia(a.media),
  kVoiceAttachment =>
    _validFile(a.media, kVoiceMimeTypes) &&
        a.durationMs > 0 &&
        // One that another app let run a little longer still plays.
        a.durationMs <= 2 * kMaxVoiceDuration.inMilliseconds &&
        a.waveform.length <= kMaxVoiceWaveformBars,
  _ => false,
};

bool _validFile(pb.MessageMedia m, Set<String> mimeTypes) {
  final id = m.objectId;
  if (id.length < 3 || id.length > 200) return false;
  if (!_mediaIdShape.hasMatch(id)) return false;
  if (m.mediaKey.length != 32) return false;
  if (!mimeTypes.contains(m.mimeType)) return false;
  final size = m.sizeBytes.toInt();
  return size >= 29 && size <= kMaxSealedFileBytes;
}

final _mediaIdShape = RegExp(r'^[cg]/[A-Za-z0-9_-]+/[A-Za-z0-9_-]+$');

/// A photo as an attachment.
pb.MessageAttachment imageAttachment(pb.MessageMedia media) =>
    pb.MessageAttachment(kind: kImageAttachment, media: media);

/// Puts [attachment] into [content]. A photo goes as `media`, the way every
/// app since the first photos reads it; the newer kinds under a type an older
/// app answers with "update the app".
void putAttachment(pb.MessageContent content, pb.MessageAttachment attachment) {
  if (!validAttachment(attachment)) {
    throw ArgumentError('The attachment is not valid.');
  }
  if (attachment.kind == kImageAttachment) {
    content.media = attachment.media;
    return;
  }
  content
    ..type = pb.MessageContentType.MESSAGE_CONTENT_TYPE_ATTACHMENTS
    ..attachments.add(attachment);
}

/// The attachment a message carries, or null when it has none this app can
/// show: the serialized `media` field, else the first of the serialized
/// `attachments` that is known and valid.
pb.MessageAttachment? readAttachment(
  List<int>? media,
  List<List<int>> attachments,
) {
  if (media != null) {
    try {
      final m = pb.MessageMedia.fromBuffer(media);
      if (validMessageMedia(m)) return imageAttachment(m);
    } on Object {
      // Not a photo: maybe one of the others.
    }
  }
  for (final bytes in attachments) {
    try {
      final a = pb.MessageAttachment.fromBuffer(bytes);
      if (validAttachment(a)) return a;
    } on Object {
      continue;
    }
  }
  return null;
}

/// One line for a message in the inbox, a quote, a notification: a mark for
/// what it carries, then its caption, else what it is. [text] alone without an
/// attachment.
String attachmentLine(pb.MessageAttachment? attachment, String text) {
  if (attachment == null) return text;
  final caption = text.trim();
  final (mark, label) = switch (attachment.kind) {
    kVoiceAttachment => (
      '🎤',
      'Voice message (${clockOf(Duration(milliseconds: attachment.durationMs))})',
    ),
    _ => ('📷', 'Photo'),
  };
  return '$mark ${caption.isEmpty ? label : caption}';
}

/// "0:07", "12:30".
String clockOf(Duration d) {
  final seconds = d.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}
