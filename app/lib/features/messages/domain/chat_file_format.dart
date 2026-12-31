import 'dart:convert' show utf8;
import 'dart:math' as math;
import 'dart:typed_data';

// How a file of a chat is laid out once it is encrypted (messages plan P2.3).
//
// It is cut into parts of 1 MiB, each sealed by itself (nonce, ciphertext, tag)
// and written one after the other, so that one can be opened without the rest.
// A part is bound to its place and to how many there are: the server cannot
// swap, repeat or leave out one. The whole size is in the message. A file of one
// part is what a photo has always been.

/// The bytes of a file in one part.
const int kChatFilePart = 1 << 20;

/// A full part once it is sealed.
const int kSealedChatFilePart = kChatFilePart + _overhead;

const int _overhead = 28;

/// The largest file, before it is sealed.
const int kMaxChatFileBytes = 25 << 20;

/// The largest video, its still included, before it is sealed.
const int kMaxChatVideoBytes = 96 << 20;

/// How many parts a file of [bytes] has.
int chatFileParts(int bytes) => math.max(1, _up(bytes, kChatFilePart));

/// How many parts are in [sealedBytes].
int sealedChatFileParts(int sealedBytes) =>
    math.max(1, _up(sealedBytes, kSealedChatFilePart));

/// The size of a file of [bytes] once it is sealed.
int sealedChatFileSize(int bytes) => bytes + chatFileParts(bytes) * _overhead;

/// The size of the file inside [sealedBytes].
int chatFileSizeOf(int sealedBytes) =>
    sealedBytes - sealedChatFileParts(sealedBytes) * _overhead;

/// Whether a sealed file can have this size: its last part holds something.
bool possibleSealedSize(int sealedBytes) {
  final last = sealedBytes % kSealedChatFilePart;
  return sealedBytes > _overhead && (last == 0 || last > _overhead);
}

int _up(int n, int by) => (n + by - 1) ~/ by;

/// What part [part] of [parts] is authenticated with. For the only part of a
/// file it is the format of the first chat photos.
Uint8List chatFileAad(String mimeType, int part, int parts) =>
    Uint8List.fromList(
      utf8.encode(
        parts == 1
            ? 'dzeroth/chat-media/v1|$mimeType'
            : 'dzeroth/chat-media/v2|$mimeType|$part/$parts',
      ),
    );

/// [name] as it may be shown and offered for saving: without a path, without
/// characters that hide what it ends in, at most [kMaxFileNameBytes] bytes with
/// its extension kept. Never empty.
String safeFileName(String name) {
  var out = name.split(RegExp(r'[/\\]')).last;
  // Control characters, and those that turn or hide text: "photo\u202Egpj.exe".
  out = out
      .replaceAll(
        RegExp(
          '[\u0000-\u001f\u007f-\u009f\u061c\u200b-\u200f\u2028-\u202e'
          '\u2060-\u2069\ufeff<>:"|?*]',
        ),
        '',
      )
      .trim();
  // Not a pattern: "[. ]+$" starts again at every dot of a long name.
  var start = 0;
  var end = out.length;
  while (start < end && out[start] == '.') {
    start++;
  }
  while (end > start && (out[end - 1] == '.' || out[end - 1] == ' ')) {
    end--;
  }
  out = out.substring(start, end);
  if (out.isEmpty) return 'file';
  if (utf8.encode(out).length <= kMaxFileNameBytes) return out;
  final dot = out.lastIndexOf('.');
  final extension = dot > 0 && out.length - dot <= 12 ? out.substring(dot) : '';
  final room = kMaxFileNameBytes - utf8.encode(extension).length;
  final base = StringBuffer();
  var used = 0;
  for (final rune in out.substring(0, out.length - extension.length).runes) {
    final c = String.fromCharCode(rune);
    used += utf8.encode(c).length;
    if (used > room) break;
    base.write(c);
  }
  return '$base$extension';
}

const int kMaxFileNameBytes = 200;

/// "820 KB", "3.4 MB".
String fileSizeText(int bytes) {
  if (bytes < 1000) return '$bytes B';
  if (bytes < 1000 * 1000) return '${(bytes / 1000).round()} KB';
  return '${(bytes / 1000 / 1000).toStringAsFixed(1)} MB';
}

/// "PDF · 3.4 MB": what a file named [name] ends in, which a long name on screen
/// may cut off, and its size.
String fileFactsText(String name, int bytes) {
  final dot = name.lastIndexOf('.');
  final ending = dot > 0 ? name.substring(dot + 1) : '';
  return [
    if (ending.isNotEmpty && ending.length <= 8) ending.toUpperCase(),
    fileSizeText(bytes),
  ].join(' · ');
}
