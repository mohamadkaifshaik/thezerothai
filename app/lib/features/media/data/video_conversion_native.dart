import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image_picker/image_picker.dart';

import '../domain/processing_cancellation.dart';
import '../domain/video_edit.dart';
import '../domain/video_transcoder.dart';
import 'platform_video_transcoder.dart';
import 'video_conversion.dart';

final VideoTranscoder _defaultTranscoder = MethodChannelVideoTranscoder();

Future<ConvertedClip> convertClip(
  XFile file,
  ProcessingCancellation cancellation, {
  ClipEdit edit = const ClipEdit(),
  List<VideoLayer> layers = const [],
  Duration? coverAt,
  VideoTranscoder? transcoder,
}) async {
  final engine = transcoder ?? _defaultTranscoder;
  final directory = await Directory.systemTemp.createTemp('post-video-');
  final video = File('${directory.path}/post.mp4');
  final poster = File('${directory.path}/poster.jpg');
  try {
    var input = file.path;
    // Some document providers return the bytes without a readable local path.
    if (input.isEmpty || !await File(input).exists()) {
      input = '${directory.path}/input';
      await file.saveTo(input);
    }
    cancellation.throwIfCancelled();
    final overlays = <VideoOverlaySpec>[
      for (final (index, layer) in layers.indexed)
        VideoOverlaySpec(
          path: (await File(
            '${directory.path}/overlay-$index.png',
          ).writeAsBytes(layer.png)).path,
          position: layer.position,
          start: layer.start,
          end: layer.end,
        ),
    ];
    cancellation.throwIfCancelled();
    await engine.transcode(
      inputPath: input,
      outputPath: video.path,
      edit: edit,
      overlays: overlays,
      cancellation: cancellation,
    );
    if (!await video.exists() || await video.length() == 0) {
      throw const FormatException(unreadableClip);
    }
    cancellation.throwIfCancelled();
    final probed = await engine.probe(video.path);
    final info = jsonEncode({
      'streams': [
        {'width': probed.width, 'height': probed.height},
      ],
      'format': {'duration': probed.durationSeconds.toStringAsFixed(6)},
    });
    clipDimensions(info);
    if (await video.length() > maxClipBytes) {
      throw const FormatException('Choose a video up to 96 MiB.');
    }
    var created = false;
    for (final timestamp in _posterTimestamps(coverAt)) {
      cancellation.throwIfCancelled();
      final ok = await engine.extractPoster(
        inputPath: video.path,
        outputPath: poster.path,
        at: timestamp,
      );
      if (ok && await poster.exists() && await poster.length() > 0) {
        created = true;
        break;
      }
      if (await poster.exists()) await poster.delete();
    }
    if (!created) {
      throw const FormatException('Could not create a poster for this clip.');
    }
    return (
      video: await video.readAsBytes(),
      poster: await poster.readAsBytes(),
      metadata: info,
      fullMd5: await _checksum(video.path),
    );
  } finally {
    await directory.delete(recursive: true);
  }
}

Iterable<Duration> _posterTimestamps(Duration? at) sync* {
  if (at != null && at > Duration.zero) {
    yield at;
    const lookBack = Duration(seconds: 1);
    if (at > lookBack) yield at - lookBack;
  }
  yield Duration.zero;
}

Future<List<Uint8List>> extractCaptionSegments(
  String path,
  List<VideoAudioWindow> windows,
  ProcessingCancellation cancellation, {
  VideoTranscoder? transcoder,
}) async {
  final engine = transcoder ?? _defaultTranscoder;
  final directory = await Directory.systemTemp.createTemp('caption-audio-');
  try {
    final chunks = <Uint8List>[];
    for (final (index, window) in windows.indexed) {
      final output = File('${directory.path}/segment-$index.ogg');
      await engine.extractCaptionAudio(
        inputPath: path,
        outputPath: output.path,
        window: window,
        cancellation: cancellation,
      );
      if (!await output.exists() || await output.length() == 0) {
        throw const FormatException('Could not read audio from this video.');
      }
      chunks.add(await output.readAsBytes());
    }
    return chunks;
  } finally {
    await directory.delete(recursive: true);
  }
}

Future<String> _checksum(String path) => Isolate.run(
  () async =>
      base64Encode((await md5.bind(File(path).openRead()).single).bytes),
);

Future<void> withVideoPreview(
  Uint8List video,
  Future<void> Function(String) show,
) async {
  final directory = await Directory.systemTemp.createTemp('preview-video-');
  try {
    final file = await File('${directory.path}/post.mp4').writeAsBytes(video);
    await show(file.path);
  } finally {
    await directory.delete(recursive: true);
  }
}
