import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../../domain/chat_videos.dart';

ChatVideoStage deviceChatVideoStage() => const LoopbackChatVideoStage();

/// [ChatVideoStage] on a phone: the system's player only takes a file or an
/// address, so the video is served from memory at an address of this device
/// alone (127.0.0.1), for as long as it plays.
///
/// Another app on the phone could reach that address but cannot know it: its
/// path is 128 random bits, and any other path answers nothing.
class LoopbackChatVideoStage implements ChatVideoStage {
  const LoopbackChatVideoStage();

  @override
  Future<StagedChatVideo> open(
    ChatVideoReader video, {
    void Function(double done)? onProgress,
  }) async {
    final random = Random.secure();
    final path =
        '/${[for (var i = 0; i < 16; i++) random.nextInt(256).toRadixString(16).padLeft(2, '0')].join()}.mp4';
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) => unawaited(_answer(request, path, video)));
    return StagedChatVideo(
      Uri(scheme: 'http', host: '127.0.0.1', port: server.port, path: path),
      () => server.close(force: true),
    );
  }

  Future<void> _answer(
    HttpRequest request,
    String path,
    ChatVideoReader video,
  ) async {
    final response = request.response;
    try {
      if (request.uri.path != path ||
          !const {'GET', 'HEAD'}.contains(request.method)) {
        response.statusCode = HttpStatus.notFound;
        return await response.close();
      }
      final length = video.length;
      final range = rangeOf(request.headers.value('range'), length);
      if (range == null) {
        response
          ..statusCode = HttpStatus.requestedRangeNotSatisfiable
          ..headers.set('Content-Range', 'bytes */$length');
        return await response.close();
      }
      final (from, to, whole) = range;
      response
        ..statusCode = whole ? HttpStatus.ok : HttpStatus.partialContent
        ..contentLength = to - from
        ..headers.contentType = ContentType('video', 'mp4')
        ..headers.set('Accept-Ranges', 'bytes')
        ..headers.set('Cache-Control', 'no-store');
      if (!whole) {
        response.headers.set('Content-Range', 'bytes $from-${to - 1}/$length');
      }
      if (request.method == 'HEAD') return await response.close();
      // The player takes what it needs and hangs up: a part is opened only
      // once the one before it is taken.
      Stream<List<int>> body() async* {
        for (var at = from; at < to;) {
          final end = min(to, video.partEnd(at));
          yield await video.read(at, end);
          at = end;
        }
      }

      await response.addStream(body());
      await response.close();
    } on Object {
      // The player left, or the file could not be loaded: a body that fails
      // breaks the connection, which the player hears and says.
    }
  }
}

/// The bytes a `Range` [header] asks for of [length] (from, up to), and whether
/// that is the whole; null for one that cannot be served.
(int, int, bool)? rangeOf(String? header, int length) {
  if (header == null) return (0, length, true);
  final m = RegExp(r'^bytes=(\d*)-(\d*)$').firstMatch(header.trim());
  if (m == null) return (0, length, true); // several ranges: all of it
  final from = int.tryParse(m[1]!);
  final last = int.tryParse(m[2]!);
  if (from == null) {
    if (last == null || last == 0) return null;
    return (max(0, length - last), length, false);
  }
  if (from >= length || (last != null && last < from)) return null;
  return (from, last == null ? length : min(length, last + 1), false);
}
