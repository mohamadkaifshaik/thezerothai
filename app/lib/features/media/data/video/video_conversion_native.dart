import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image_picker/image_picker.dart';

import '../../domain/processing_cancellation.dart';
import '../../domain/video_edit.dart';
import '../../domain/video_transcoder.dart';
import 'mp4_compact.dart';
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
    await _dropFreeSpace(video.path);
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
      throw const FormatException(clipTooLargeMessage);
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

/// Rewrites the clip without the free space its muxer left (see
/// [withoutFreeBoxes]), so viewers start it a round trip sooner. Reads and
/// writes in another isolate: a clip may be up to [maxClipBytes].
Future<void> _dropFreeSpace(String path) => Isolate.run(() {
  final file = File(path);
  final bytes = file.readAsBytesSync();
  final compact = withoutFreeBoxes(bytes);
  if (!identical(compact, bytes)) file.writeAsBytesSync(compact, flush: true);
});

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

/// The size [file] is displayed at (its rotation applied), or null when it
/// cannot be read.
Future<({int width, int height})?> probeClipFrame(
  XFile file, {
  VideoTranscoder? transcoder,
}) async {
  final engine = transcoder ?? _defaultTranscoder;
  Directory? directory;
  try {
    var input = file.path;
    if (input.isEmpty || !await File(input).exists()) {
      directory = await Directory.systemTemp.createTemp('probe-video-');
      input = '${directory.path}/input';
      await file.saveTo(input);
    }
    final probed = await engine.probe(input);
    if (probed.width <= 0 || probed.height <= 0) return null;
    return (width: probed.width, height: probed.height);
  } catch (_) {
    return null;
  } finally {
    await directory?.delete(recursive: true);
  }
}

/// [count] small JPEG frames spread evenly over the first [duration] of the
/// clip at [path], for the editor's filmstrip. Frames that cannot be read
/// are left out.
Future<List<Uint8List>> videoFilmstrip(
  String path,
  Duration duration,
  int count, {
  VideoTranscoder? transcoder,
}) async {
  final engine = transcoder ?? _defaultTranscoder;
  final directory = await Directory.systemTemp.createTemp('filmstrip-');
  try {
    final frames = <Uint8List>[];
    for (var i = 0; i < count; i++) {
      final at = duration * ((i + 0.5) / count);
      final output = File('${directory.path}/frame-$i.jpg');
      try {
        final ok = await engine.extractPoster(
          inputPath: path,
          outputPath: output.path,
          at: at,
          maxWidth: 160,
        );
        if (ok && await output.exists() && await output.length() > 0) {
          frames.add(await output.readAsBytes());
        }
      } catch (_) {
        // A frame the decoder refuses leaves a gap, not an error.
      }
    }
    return frames;
  } finally {
    await directory.delete(recursive: true);
  }
}

/// A copy of [picked] in a temporary folder of its own (see
/// `PostVideoPipeline.keep`), keeping its extension.
Future<XFile> keepPickedVideo(XFile picked) async {
  final directory = await Directory.systemTemp.createTemp(_keptPrefix);
  try {
    final name = picked.path.isEmpty ? picked.name : picked.path;
    final dot = name.lastIndexOf('.');
    final extension =
        dot >= 0 &&
            RegExp(r'^\.[A-Za-z0-9]{1,5}$').hasMatch(name.substring(dot))
        ? name.substring(dot)
        : '.mp4';
    final path = '${directory.path}/original$extension';
    await picked.saveTo(path);
    return XFile(path, mimeType: picked.mimeType, name: picked.name);
  } catch (_) {
    await directory.delete(recursive: true);
    rethrow;
  }
}

/// Deletes a copy made by [keepPickedVideo]; anything else is left alone.
Future<void> releasePickedVideo(XFile kept) async {
  final directory = File(kept.path).parent;
  final name = directory.uri.pathSegments.where((s) => s.isNotEmpty).last;
  if (!name.startsWith(_keptPrefix)) {
    return;
  }
  try {
    await directory.delete(recursive: true);
  } on FileSystemException {
    // Already gone.
  }
}

const _keptPrefix = 'picked-video-';

/// The frame at [at] of the clip at [path] as a JPEG at most [maxWidth]
/// wide (the cover the photo editor opens on), or null when it cannot be
/// read.
Future<Uint8List?> videoFrameAt(
  String path,
  Duration at, {
  int maxWidth = 1440,
  VideoTranscoder? transcoder,
}) async {
  final engine = transcoder ?? _defaultTranscoder;
  final directory = await Directory.systemTemp.createTemp('video-frame-');
  try {
    final output = File('${directory.path}/frame.jpg');
    final ok = await engine.extractPoster(
      inputPath: path,
      outputPath: output.path,
      at: at,
      maxWidth: maxWidth,
    );
    if (!ok || !await output.exists() || await output.length() == 0) {
      return null;
    }
    return await output.readAsBytes();
  } catch (_) {
    return null;
  } finally {
    await directory.delete(recursive: true);
  }
}
