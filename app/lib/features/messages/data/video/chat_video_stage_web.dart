import 'dart:typed_data';

import '../../domain/chat_videos.dart';
import '../voice/blob_url.dart';

ChatVideoStage deviceChatVideoStage() => const BlobChatVideoStage();

/// [ChatVideoStage] in a browser: the whole video in memory, at an address only
/// this page knows.
class BlobChatVideoStage implements ChatVideoStage {
  const BlobChatVideoStage();

  @override
  Future<StagedChatVideo> open(
    ChatVideoReader video, {
    void Function(double done)? onProgress,
  }) async {
    final out = BytesBuilder(copy: false);
    for (var at = 0; at < video.length;) {
      onProgress?.call(at / video.length);
      final end = video.partEnd(at);
      out.add(await video.read(at, end));
      at = end;
    }
    final url = makeBlobUrl(out.takeBytes(), 'video/mp4');
    return StagedChatVideo(Uri.parse(url), () async => dropBlobUrl(url));
  }
}
