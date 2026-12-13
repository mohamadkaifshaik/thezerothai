import 'package:protobuf/protobuf.dart';

/// When a signed media link stops working, from the link itself. Free of
/// Flutter and repositories, so data layers can check saved rows with it.

/// A player is not started on a link with less than this left. Keep it below
/// the least a link can have left when the server hands it out (five minutes),
/// or a new link would be refused as soon as it arrived.
const kMediaLinkMargin = Duration(minutes: 1);

/// Whether [raw] is a storage link whose signature has run out, or will within
/// [margin]. Other links never expire.
bool mediaLinkExpired(String raw, {Duration margin = Duration.zero}) {
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.host != 'storage.googleapis.com') return false;
  final stamp = uri.queryParameters['X-Goog-Date'];
  if (stamp == null) {
    // Rows cached before storage became private hold unsigned links.
    return uri.pathSegments.length == 3 &&
        uri.pathSegments.first.endsWith('-media') &&
        uri.pathSegments[1] == 'm';
  }
  final issued = DateTime.tryParse(stamp);
  final seconds = int.tryParse(uri.queryParameters['X-Goog-Expires'] ?? '');
  return issued != null &&
      seconds != null &&
      !DateTime.now()
          .add(margin)
          .isBefore(issued.add(Duration(seconds: seconds)));
}

/// The API's signed media fields (`url`, `thumb_url`, `avatar_url`,
/// `avatar_thumb_url`, `cover_url`), as the server's media delivery lists them.
const _signedFields = {
  'url',
  'thumb_url',
  'avatar_url',
  'avatar_thumb_url',
  'cover_url',
};

/// Whether [message], or any message inside it, holds a signed media link
/// that has run out, or will within [margin]. Saved rows keep the links they
/// were fetched with, and a link arrives with 30 to 60 minutes left.
bool hasExpiredMediaLink(
  GeneratedMessage message, {
  Duration margin = kMediaLinkMargin,
}) {
  for (final field in message.info_.byIndex) {
    final value = message.getFieldOrNull(field.tagNumber);
    if (value == null || field.isMapField) continue;
    if (field.isGroupOrMessage) {
      final children = field.isRepeated
          ? (value as List).cast<GeneratedMessage>()
          : [value as GeneratedMessage];
      for (final child in children) {
        if (hasExpiredMediaLink(child, margin: margin)) return true;
      }
    } else if (value is String &&
        _signedFields.contains(field.protoName) &&
        mediaLinkExpired(value, margin: margin)) {
      return true;
    }
  }
  return false;
}
