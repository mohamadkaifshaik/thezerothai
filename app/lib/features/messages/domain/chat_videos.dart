import 'dart:math' as math;
import 'dart:typed_data';

import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../media/domain/processing_cancellation.dart';
import 'chat_file_format.dart';
import 'chat_images.dart';

/// The wire name of FEATURE_CHAT_VIDEO: sending videos in encrypted chats.
/// Received ones play whatever it says.
const kFeatureChatVideo = 'chat_video';

/// A video ready to be sent: re-encoded on this device, which drops where and
/// with what it was recorded.
class PreparedChatVideo {
  const PreparedChatVideo({
    required this.video,
    required this.poster,
    required this.width,
    required this.height,
    required this.duration,
    required this.blurhash,
  });

  /// An MP4 that starts with its index, so it plays from its first bytes.
  final Uint8List video;

  /// A small JPEG still.
  final Uint8List poster;
  final int width;
  final int height;
  final Duration duration;
  final String blurhash;

  /// What is sealed: the still, then the video. The first part of the file then
  /// shows the bubble and starts the player.
  int get length => poster.length + video.length;

  Future<Uint8List> read(int from, int to) async {
    final out = BytesBuilder();
    if (from < poster.length) {
      out.add(poster.sublist(from, math.min(to, poster.length)));
    }
    if (to > poster.length) {
      out.add(
        video.sublist(
          math.max(from, poster.length) - poster.length,
          to - poster.length,
        ),
      );
    }
    return out.takeBytes();
  }
}

/// Why a picked video cannot be sent, in words for the person.
class ChatVideoException implements Exception {
  const ChatVideoException(this.message);
  final String message;
}

abstract interface class ChatVideoPicker {
  /// Lets the person pick a video and prepares it, which can take as long as
  /// the video itself; [onPreparing] when that starts. Null when none was picked
  /// or it was cancelled.
  Future<PreparedChatVideo?> pick(
    ProcessingCancellation cancellation, {
    void Function()? onPreparing,
  });
}

/// A video message read by position: its still, and any stretch of the video,
/// each part loaded when it is asked for and opened in memory.
class ChatVideoReader {
  ChatVideoReader(
    this._images,
    this._scope,
    this._attachment, {
    this.messageId = '',
  });

  final ChatImages _images;
  final ChatScope _scope;
  final pb.MessageAttachment _attachment;
  final String messageId;

  /// The chat it was sent in.
  ChatScope get scope => _scope;

  /// The last few opened parts, newest last: a player reads two places at once.
  final _open = <int, Future<Uint8List>>{};
  static const _keep = 3;

  int get _poster => _attachment.posterBytes;

  /// The bytes of the video alone.
  int get length =>
      chatFileSizeOf(_attachment.media.sizeBytes.toInt()) - _poster;

  Future<Uint8List> poster() async => checkedChatPhoto(await _read(0, _poster));

  /// The bytes of the video from [from] up to [to].
  Future<Uint8List> read(int from, int to) =>
      _read(_poster + from, _poster + to);

  /// How far to read at [from] without starting another part.
  int partEnd(int from) => math.min(
    length,
    ((_poster + from) ~/ kChatFilePart + 1) * kChatFilePart - _poster,
  );

  Future<Uint8List> _read(int from, int to) async {
    final out = BytesBuilder();
    for (var at = from; at < to;) {
      final part = at ~/ kChatFilePart;
      final start = part * kChatFilePart;
      final bytes = await _part(part);
      final end = math.min(to, start + bytes.length);
      out.add(Uint8List.sublistView(bytes, at - start, end - start));
      at = end;
    }
    return out.takeBytes();
  }

  Future<Uint8List> _part(int part) {
    final loading =
        _open.remove(part) ??
        _images.openPart(_scope, _attachment.media, part, messageId: messageId);
    _open[part] = loading;
    while (_open.length > _keep) {
      _open.remove(_open.keys.first);
    }
    return loading.onError((Object e, StackTrace s) {
      _open.remove(part);
      Error.throwWithStackTrace(e, s);
    });
  }
}

/// Hands a video to the device's player without ever writing it readable to
/// disk.
abstract interface class ChatVideoStage {
  /// The address the player opens. [onProgress], 0 to 1, where all of it has to
  /// be loaded first.
  Future<StagedChatVideo> open(
    ChatVideoReader video, {
    void Function(double done)? onProgress,
  });
}

class StagedChatVideo {
  const StagedChatVideo(this.address, this.close);

  final Uri address;

  /// The address is gone after this.
  final Future<void> Function() close;
}
