import 'dart:typed_data';

import 'package:dzeroth/core/crypto/mls_derivations.dart';
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;

import 'message_attachment.dart';

export 'message_attachment.dart';

const int kReportKeyBytes = 32;
const int kMaxMessageContentBytes = 4096;

// Go's protowire (DefaultRecursionLimit 10000) accepts 10001 nested groups and refuses 10002; the walk below is
// iterative, so this depth cannot overflow the JS stack.
const int _maxGroupDepth = 10001;
const int _maxFieldNumber = 536870911; // 2^29 - 1
const int _maxLength = 2147483647; // 2^31 - 1

/// pb.MessageContent(text, sharedPostId, reportKey, replyToMessageId, reaction, edit, delete).writeToBuffer().
/// ArgumentError when reportKey is not 32 bytes or the result exceeds 4096 bytes.
/// These exact bytes are encrypted, committed to and stored.
Uint8List encodeMessageContent({
  required String text,
  String sharedPostId = '',
  required Uint8List reportKey,
  String replyToMessageId = '',
  pb.MessageReaction? reaction,
  pb.MessageEdit? edit,
  pb.MessageDelete? delete,
  int ttlSeconds = 0,
  pb.MessageTtlUpdate? ttlUpdate,
  pb.MessageAttachment? attachment,
  bool forwarded = false,
  pb.MessagePin? pin,
}) {
  if (reportKey.length != kReportKeyBytes) {
    throw ArgumentError.value(
      reportKey.length,
      'reportKey',
      'must be $kReportKeyBytes bytes',
    );
  }
  final msg = pb.MessageContent(
    text: text,
    sharedPostId: sharedPostId,
    reportKey: reportKey,
    replyToMessageId: replyToMessageId,
    reaction: reaction,
    edit: edit,
    delete: delete,
  );
  // A disappearing conversation's timer travels with each message
  // (MessageContent.ttl_seconds): the receiver stores its expiry from it.
  if (ttlSeconds > 0) msg.ttlSeconds = Int64(ttlSeconds);
  // A group's timer change (group chats carry it in the encryption).
  if (ttlUpdate != null) msg.ttlUpdate = ttlUpdate;
  // Its key travels only in here.
  if (attachment != null) putAttachment(msg, attachment);
  if (forwarded) msg.forwarded = true;
  // Apps that do not know pins ignore a control of an unknown type.
  if (pin != null) {
    msg
      ..type = pb.MessageContentType.MESSAGE_CONTENT_TYPE_PIN
      ..pin = pin;
  }
  final bytes = msg.writeToBuffer();
  if (bytes.length > kMaxMessageContentBytes) {
    throw ArgumentError.value(
      bytes.length,
      'content',
      'exceeds $kMaxMessageContentBytes bytes',
    );
  }
  return bytes;
}

class DecodedReaction {
  const DecodedReaction({
    required this.targetMessageId,
    required this.emoji,
    this.remove = false,
  });

  final String targetMessageId;
  final String emoji;
  final bool remove;
}

class DecodedEdit {
  const DecodedEdit({required this.targetMessageId, required this.newText});

  final String targetMessageId;
  final String newText;
}

class DecodedPin {
  const DecodedPin({required this.targetMessageId, required this.pinned});

  final String targetMessageId;
  final bool pinned;
}

class DecodedDelete {
  const DecodedDelete({required this.targetMessageId});

  final String targetMessageId;
}

class DecodedContent {
  const DecodedContent({
    required this.text,
    required this.sharedPostId,
    required this.reportKey,
    required this.wireOk,
    this.replyToMessageId = '',
    this.reaction,
    this.edit,
    this.delete,
    this.attachment,
    this.forwarded = false,
    this.pin,
    this.unknownType = false,
  });

  const DecodedContent._malformed()
    : text = '',
      sharedPostId = '',
      reportKey = null,
      wireOk = false,
      replyToMessageId = '',
      reaction = null,
      edit = null,
      delete = null,
      attachment = null,
      forwarded = false,
      pin = null,
      unknownType = false;

  final String text;
  final String sharedPostId;
  final Uint8List? reportKey;
  final bool wireOk;
  final String replyToMessageId;
  final DecodedReaction? reaction;
  final DecodedEdit? edit;
  final DecodedDelete? delete;

  /// The photo, voice message, … it carries; null when absent or not valid ([validAttachment]).
  final pb.MessageAttachment? attachment;

  /// It was forwarded from another chat.
  final bool forwarded;

  /// Pins or unpins a message.
  final DecodedPin? pin;

  /// The content says it is of a type this build does not know: whatever else decoded is not all of it.
  final bool unknownType;
}

class _Malformed implements Exception {
  const _Malformed();
}

/// A varint read as two 32-bit halves (no 64-bit integer operations: the code runs on the web).
class _Varint {
  _Varint(this.lo, this.hi, this.next);
  final int lo;
  final int hi;
  final int next;
}

/// 2^n by multiplication: `1 << 31` is negative on the web.
int _pow2(int n) {
  var p = 1;
  for (var i = 0; i < n; i++) {
    p *= 2;
  }
  return p;
}

_Varint _readVarint(Uint8List b, int pos) {
  var lo = 0;
  var hi = 0;
  for (var i = 0; i < 10; i++) {
    if (pos + i >= b.length) throw const _Malformed();
    final byte = b[pos + i];
    if (i == 9 && byte > 1) throw const _Malformed();
    final bits = byte & 0x7f;
    final shift = 7 * i;
    if (shift < 32) {
      lo += bits * (1 << shift);
      if (shift + 7 > 32) {
        // The part of these seven bits above bit 31 goes to the high half.
        final over = lo ~/ 4294967296;
        lo = lo % 4294967296;
        hi += over;
      }
    } else {
      hi += bits * _pow2(shift - 32);
    }
    if (byte < 0x80) {
      return _Varint(lo % 4294967296, hi % 4294967296, pos + i + 1);
    }
  }
  throw const _Malformed();
}

/// Reads a top-level tag; returns (fieldNumber, wireType, next). Tags above 32 bits, field number 0 and field numbers
/// above 2^29-1 are malformed (the server's decodeContent holds the top level to MaxValidNumber).
(int, int, int) _readTag(Uint8List b, int pos) {
  final v = _readVarint(b, pos);
  if (v.hi != 0) throw const _Malformed();
  final num = v.lo ~/ 8;
  if (num == 0 || num > _maxFieldNumber) throw const _Malformed();
  return (num, v.lo % 8, v.next);
}

/// Reads a tag inside a group, as protowire's ConsumeTag does there: field numbers 1..2^31-1 (tag below 2^34, so the
/// high half is below 4); field number 0 and anything larger are malformed. The field number is built from the two
/// 32-bit halves (hi * 2^29 + lo / 8, at most 2^31-1: exact on the web) and returned whole for end-group matching.
(int, int, int) _readNestedTag(Uint8List b, int pos) {
  final v = _readVarint(b, pos);
  if (v.hi >= 4) throw const _Malformed();
  final num = v.hi * 536870912 + v.lo ~/ 8;
  if (num == 0) throw const _Malformed();
  return (num, v.lo % 8, v.next);
}

/// Reads a length prefix once; returns (start of the value, length), the value being inside the buffer.
(int, int) _readLength(Uint8List b, int pos) {
  final v = _readVarint(b, pos);
  if (v.hi != 0 || v.lo > _maxLength || v.next + v.lo > b.length) {
    throw const _Malformed();
  }
  return (v.next, v.lo);
}

/// Skips the value of a non-group field (types 0, 1, 2, 5); returns the next position.
int _skipScalar(Uint8List b, int type, int pos) {
  switch (type) {
    case 0:
      return _readVarint(b, pos).next;
    case 1:
      if (pos + 8 > b.length) throw const _Malformed();
      return pos + 8;
    case 2:
      final (start, len) = _readLength(b, pos);
      return start + len;
    case 5:
      if (pos + 4 > b.length) throw const _Malformed();
      return pos + 4;
    default:
      throw const _Malformed();
  }
}

/// Skips a group whose start tag (field [num]) was just read; [pos] is after that tag. Returns the next position.
int _skipGroup(Uint8List b, int num, int pos) {
  final open = <int>[num];
  while (open.isNotEmpty) {
    if (pos >= b.length) throw const _Malformed();
    final (n, type, next) = _readNestedTag(b, pos);
    pos = next;
    if (type == 3) {
      if (open.length >= _maxGroupDepth) throw const _Malformed();
      open.add(n);
    } else if (type == 4) {
      if (open.removeLast() != n) throw const _Malformed();
    } else {
      pos = _skipScalar(b, type, pos);
    }
  }
  return pos;
}

DecodedReaction? _decodeReaction(Uint8List b) {
  Uint8List? target;
  Uint8List? emoji;
  var remove = false;
  var pos = 0;
  while (pos < b.length) {
    final (num, type, next) = _readTag(b, pos);
    pos = next;
    if (type == 2 && (num == 1 || num == 2)) {
      final (start, len) = _readLength(b, pos);
      final value = Uint8List.fromList(b.sublist(start, start + len));
      if (num == 1) {
        target = value;
      } else {
        emoji = value;
      }
      pos = start + len;
    } else if (type == 0 && num == 3) {
      final v = _readVarint(b, pos);
      remove = v.lo != 0 || v.hi != 0;
      pos = v.next;
    } else if (type == 3) {
      pos = _skipGroup(b, num, pos);
    } else if (type == 4) {
      throw const _Malformed();
    } else {
      pos = _skipScalar(b, type, pos);
    }
  }
  final targetId = target == null ? '' : goUtf8Lossy(target);
  final emojiText = emoji == null ? '' : goUtf8Lossy(emoji);
  if (targetId.isEmpty && emojiText.isEmpty && !remove) return null;
  return DecodedReaction(
    targetMessageId: targetId,
    emoji: emojiText,
    remove: remove,
  );
}

DecodedEdit? _decodeEdit(Uint8List b) {
  Uint8List? target;
  Uint8List? newText;
  var pos = 0;
  while (pos < b.length) {
    final (num, type, next) = _readTag(b, pos);
    pos = next;
    if (type == 2 && (num == 1 || num == 2)) {
      final (start, len) = _readLength(b, pos);
      final value = Uint8List.fromList(b.sublist(start, start + len));
      if (num == 1) {
        target = value;
      } else {
        newText = value;
      }
      pos = start + len;
    } else if (type == 3) {
      pos = _skipGroup(b, num, pos);
    } else if (type == 4) {
      throw const _Malformed();
    } else {
      pos = _skipScalar(b, type, pos);
    }
  }
  final targetId = target == null ? '' : goUtf8Lossy(target);
  final text = newText == null ? '' : goUtf8Lossy(newText);
  if (targetId.isEmpty && text.isEmpty) return null;
  return DecodedEdit(targetMessageId: targetId, newText: text);
}

DecodedDelete? _decodeDelete(Uint8List b) {
  Uint8List? target;
  var pos = 0;
  while (pos < b.length) {
    final (num, type, next) = _readTag(b, pos);
    pos = next;
    if (type == 2 && num == 1) {
      final (start, len) = _readLength(b, pos);
      target = Uint8List.fromList(b.sublist(start, start + len));
      pos = start + len;
    } else if (type == 3) {
      pos = _skipGroup(b, num, pos);
    } else if (type == 4) {
      throw const _Malformed();
    } else {
      pos = _skipScalar(b, type, pos);
    }
  }
  final targetId = target == null ? '' : goUtf8Lossy(target);
  if (targetId.isEmpty) return null;
  return DecodedDelete(targetMessageId: targetId);
}

/// The pin inside the serialized `MessageContent` [content], or null.
DecodedPin? decodePin(List<int> content) =>
    decodeMessageContentLenient(Uint8List.fromList(content)).pin;

DecodedPin? _decodePin(Uint8List b) {
  try {
    final pin = pb.MessagePin.fromBuffer(b);
    return pin.targetMessageId.isEmpty
        ? null
        : DecodedPin(
            targetMessageId: pin.targetMessageId,
            pinned: pin.pinned,
          );
  } catch (_) {
    return null;
  }
}

/// Never throws (catches every Error and Exception). wireOk false => text and sharedPostId are '' and reportKey null.
DecodedContent decodeMessageContentLenient(Uint8List bytes) {
  try {
    Uint8List? text;
    Uint8List? shared;
    Uint8List? key;
    Uint8List? replyTo;
    Uint8List? reactionBytes;
    Uint8List? editBytes;
    Uint8List? deleteBytes;
    Uint8List? mediaBytes;
    final attachments = <Uint8List>[];
    Uint8List? pinBytes;
    var forwarded = false;
    var unknownType = false;
    var pos = 0;
    while (pos < bytes.length) {
      final (num, type, next) = _readTag(bytes, pos);
      pos = next;
      if (type == 2 && (num == 14 || num == 16 || num == 17)) {
        final (start, len) = _readLength(bytes, pos);
        final value = Uint8List.fromList(bytes.sublist(start, start + len));
        if (num == 14) {
          mediaBytes = value;
        } else if (num == 16) {
          pinBytes = value;
        } else {
          attachments.add(value);
        }
        pos = start + len;
      } else if (type == 2 && (num >= 1 && num <= 7)) {
        final (start, len) = _readLength(bytes, pos);
        final value = Uint8List.fromList(bytes.sublist(start, start + len));
        switch (num) {
          case 1:
            text = value;
          case 2:
            shared = value;
          case 3:
            key = value;
          case 4:
            replyTo = value;
          case 5:
            reactionBytes = value;
          case 6:
            editBytes = value;
          case 7:
            deleteBytes = value;
        }
        pos = start + len;
      } else if (type == 0 && num == 15) {
        final v = _readVarint(bytes, pos);
        forwarded = v.lo != 0 || v.hi != 0;
        pos = v.next;
      } else if (type == 0 && num == 9) {
        final v = _readVarint(bytes, pos);
        unknownType = v.hi != 0 || pb.MessageContentType.valueOf(v.lo) == null;
        pos = v.next;
      } else if (type == 3) {
        pos = _skipGroup(bytes, num, pos);
      } else if (type == 4) {
        throw const _Malformed();
      } else {
        pos = _skipScalar(bytes, type, pos);
      }
    }
    return DecodedContent(
      text: text == null ? '' : goUtf8Lossy(text),
      sharedPostId: shared == null ? '' : goUtf8Lossy(shared),
      reportKey: key,
      wireOk: true,
      replyToMessageId: replyTo == null ? '' : goUtf8Lossy(replyTo),
      reaction: reactionBytes == null ? null : _decodeReaction(reactionBytes),
      edit: editBytes == null ? null : _decodeEdit(editBytes),
      delete: deleteBytes == null ? null : _decodeDelete(deleteBytes),
      attachment: readAttachment(mediaBytes, attachments),
      forwarded: forwarded,
      pin: pinBytes == null ? null : _decodePin(pinBytes),
      unknownType: unknownType,
    );
  } catch (_) {
    return const DecodedContent._malformed();
  }
}

enum MessageCheck { ok, unverified, undecodable }

bool _constantTimeEquals(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a[i] ^ b[i];
  }
  return diff == 0;
}

/// The receive-time check kept apart: the server can still verify report evidence for [badReportKey] and
/// [undecodable] (the commitment matched), not for [mismatch]. The commitment is not stored, so this is decided once,
/// when the message arrives, and stored as [storedName].
enum MessageCheckDetail {
  ok('ok'),
  mismatch('unverified'),
  badReportKey('badReportKey'),
  undecodable('undecodable');

  const MessageCheckDetail(this.storedName);

  /// The vault's stored `check` (one of `StoredMessageCheck`).
  final String storedName;

  /// The port's three-valued answer: mismatch and badReportKey are both unverified.
  MessageCheck get check => switch (this) {
    MessageCheckDetail.ok => MessageCheck.ok,
    MessageCheckDetail.mismatch => MessageCheck.unverified,
    MessageCheckDetail.badReportKey => MessageCheck.unverified,
    MessageCheckDetail.undecodable => MessageCheck.undecodable,
  };
}

/// mismatch: the commitment is not 32 bytes or differs from reportCommitment(bytes) (constant-time compare);
/// else undecodable: !wireOk; else badReportKey: reportKey is absent or not 32 bytes; else ok.
MessageCheckDetail checkMessageContentDetail(
  Uint8List contentBytes,
  Uint8List commitment,
) {
  if (commitment.length != 32 ||
      !_constantTimeEquals(commitment, reportCommitment(contentBytes))) {
    return MessageCheckDetail.mismatch;
  }
  final d = decodeMessageContentLenient(contentBytes);
  if (!d.wireOk) return MessageCheckDetail.undecodable;
  if (d.reportKey?.length != kReportKeyBytes) {
    return MessageCheckDetail.badReportKey;
  }
  return MessageCheckDetail.ok;
}

/// checkMessageContentDetail(...).check: unverified covers both a mismatch and a bad report key length.
MessageCheck checkMessageContent(
  Uint8List contentBytes,
  Uint8List commitment,
) => checkMessageContentDetail(contentBytes, commitment).check;

bool _isCont(Uint8List b, int i, [int lo = 0x80, int hi = 0xBF]) =>
    i < b.length && b[i] >= lo && b[i] <= hi;

/// Go's string(bytes) -> valid UTF-8 rule: every byte utf8.DecodeRune rejects becomes one U+FFFD.
String goUtf8Lossy(Uint8List bytes) {
  final out = <int>[];
  var i = 0;
  while (i < bytes.length) {
    final b = bytes[i];
    if (b < 0x80) {
      out.add(b);
      i += 1;
    } else if (b >= 0xC2 && b <= 0xDF && _isCont(bytes, i + 1)) {
      out.add(((b & 0x1F) << 6) | (bytes[i + 1] & 0x3F));
      i += 2;
    } else if (b >= 0xE0 && b <= 0xEF) {
      final lo = b == 0xE0 ? 0xA0 : 0x80;
      final hi = b == 0xED ? 0x9F : 0xBF;
      if (_isCont(bytes, i + 1, lo, hi) && _isCont(bytes, i + 2)) {
        out.add(
          ((b & 0x0F) << 12) |
              ((bytes[i + 1] & 0x3F) << 6) |
              (bytes[i + 2] & 0x3F),
        );
        i += 3;
      } else {
        out.add(0xFFFD);
        i += 1;
      }
    } else if (b >= 0xF0 && b <= 0xF4) {
      final lo = b == 0xF0 ? 0x90 : 0x80;
      final hi = b == 0xF4 ? 0x8F : 0xBF;
      if (_isCont(bytes, i + 1, lo, hi) &&
          _isCont(bytes, i + 2) &&
          _isCont(bytes, i + 3)) {
        out.add(
          ((b & 0x07) << 18) |
              ((bytes[i + 1] & 0x3F) << 12) |
              ((bytes[i + 2] & 0x3F) << 6) |
              (bytes[i + 3] & 0x3F),
        );
        i += 4;
      } else {
        out.add(0xFFFD);
        i += 1;
      }
    } else {
      out.add(0xFFFD);
      i += 1;
    }
  }
  return String.fromCharCodes(out);
}
