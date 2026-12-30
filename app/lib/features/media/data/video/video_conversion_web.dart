import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:image_picker/image_picker.dart';

import '../../../../core/speech/speech_audio_web.dart' show kVideoWorkerUrl;
import '../../domain/processing_cancellation.dart';
import '../../domain/video_edit.dart';
import 'video_conversion.dart';

@JS('Worker')
extension type _Worker._(JSObject _) implements JSObject {
  external factory _Worker(String url);
  external void postMessage(JSObject message);
  external set onmessage(JSFunction handler);
  external set onerror(JSFunction handler);
  external void terminate();
}

extension type _Event._(JSObject _) implements JSObject {
  external _Result get data;
}

extension type _Result._(JSObject _) implements JSObject {
  external bool? get error;
  external String get metadata;
  external String get fullMd5;
  external JSUint8Array get video;
  external JSUint8Array get poster;
  external JSArray<JSUint8Array> get captionAudio;
}

Future<List<Uint8List>> extractCaptionSegments(
  String path,
  List<VideoAudioWindow> windows,
  ProcessingCancellation cancellation,
) async {
  final done = Completer<List<Uint8List>>();
  final worker = _Worker(kVideoWorkerUrl);
  const error = FormatException('Could not read audio from this video.');
  try {
    worker.onmessage = ((_Event event) {
      final result = event.data;
      if (result.error == true) {
        done.completeError(error);
      } else {
        done.complete([
          for (final chunk in result.captionAudio.toDart) chunk.toDart,
        ]);
      }
    }).toJS;
    worker.onerror = ((JSObject _) {
      if (!done.isCompleted) done.completeError(error);
    }).toJS;
    worker.postMessage(
      {
            'url': path,
            'captionCommands': [
              for (final (index, window) in windows.indexed)
                {
                  'output': 'caption-$index.ogg',
                  'args': encodeCaptionAudio(
                    'input',
                    'caption-$index.ogg',
                    window,
                  ),
                },
            ],
          }.jsify()!
          as JSObject,
    );
    return await cancellation
        .guard(done.future)
        .timeout(const Duration(minutes: 3));
  } finally {
    worker.terminate();
  }
}

Future<ConvertedClip> convertClip(
  XFile file,
  ProcessingCancellation cancellation, {
  ClipEdit edit = const ClipEdit(),
  List<VideoLayer> layers = const [],
  Duration? coverAt,
}) async {
  final done = Completer<ConvertedClip>();
  final worker = _Worker(kVideoWorkerUrl);
  final artwork = [
    for (final (index, layer) in layers.indexed)
      (path: 'overlay-$index.png', layer: layer),
  ];
  try {
    worker.onmessage = ((_Event event) {
      final result = event.data;
      if (result.error == true) {
        done.completeError(const FormatException(unreadableClip));
      } else {
        done.complete((
          video: result.video.toDart,
          poster: result.poster.toDart,
          metadata: result.metadata,
          fullMd5: result.fullMd5,
        ));
      }
    }).toJS;
    worker.onerror = ((JSObject _) {
      if (!done.isCompleted) {
        done.completeError(
          const FormatException(
            'Video processing could not start. Reload and try again.',
          ),
        );
      }
    }).toJS;
    worker.postMessage(
      {
            'url': file.path,
            'encode': encodeClip(
              'input',
              'post.mp4',
              web: true,
              edit: edit,
              artwork: artwork,
            ),
            'artwork': [
              for (final item in artwork)
                {'path': item.path, 'png': item.layer.png},
            ],
            'probe': probeClip('post.mp4', 'metadata.json'),
            'poster': posterCandidates(
              'post.mp4',
              'poster.jpg',
              coverAt,
            ).toList(),
          }.jsify()!
          as JSObject,
    );
    return await cancellation
        .guard(done.future)
        .timeout(const Duration(minutes: 15));
  } finally {
    worker.terminate();
  }
}

@JS('URL.revokeObjectURL')
external void _revokeUrl(String url);

Future<void> withVideoPreview(
  Uint8List video,
  Future<void> Function(String) show,
) async {
  final url = XFile.fromData(video, mimeType: 'video/mp4').path;
  try {
    await show(url);
  } finally {
    _revokeUrl(url);
  }
}

@JS('document.createElement')
external _VideoElement _createVideo(String tag);

extension type _VideoElement._(JSObject _) implements JSObject {
  external set preload(String value);
  external set muted(bool value);
  external set src(String value);
  external int get videoWidth;
  external int get videoHeight;
  external set onloadedmetadata(JSFunction? handler);
  external set onerror(JSFunction? handler);
}

/// The size [file] is displayed at, as the browser reads it (rotation
/// applied), or null when it cannot be read.
Future<({int width, int height})?> probeClipFrame(XFile file) async {
  final video = _createVideo('video')
    ..preload = 'metadata'
    ..muted = true;
  final loaded = Completer<bool>();
  video
    ..onloadedmetadata = ((JSObject _) {
      if (!loaded.isCompleted) loaded.complete(true);
    }).toJS
    ..onerror = ((JSObject _) {
      if (!loaded.isCompleted) loaded.complete(false);
    }).toJS
    ..src = file.path;
  try {
    final ok = await loaded.future.timeout(
      const Duration(seconds: 20),
      onTimeout: () => false,
    );
    if (!ok || video.videoWidth <= 0 || video.videoHeight <= 0) return null;
    return (width: video.videoWidth, height: video.videoHeight);
  } finally {
    video
      ..onloadedmetadata = null
      ..onerror = null
      ..src = '';
  }
}

/// [count] small JPEG frames spread evenly over the first [duration] of the
/// clip at [path], drawn from the browser's own decoder.
Future<List<Uint8List>> videoFilmstrip(
  String path,
  Duration duration,
  int count,
) => _grabFrames(path, [
  for (var i = 0; i < count; i++) duration * ((i + 0.5) / count),
], maxWidth: 160);

/// The frame at [at] of the clip at [path] as a JPEG at most [maxWidth]
/// wide, or null when the browser cannot draw it.
Future<Uint8List?> videoFrameAt(
  String path,
  Duration at, {
  int maxWidth = 1440,
}) async {
  final frames = await _grabFrames(path, [at], maxWidth: maxWidth);
  return frames.isEmpty ? null : frames.single;
}

@JS('document.createElement')
external _Canvas _createCanvas(String tag);

extension type _Canvas._(JSObject _) implements JSObject {
  external set width(int value);
  external set height(int value);
  external _Context2D getContext(String id);
  external String toDataURL(String type, num quality);
}

extension type _Context2D._(JSObject _) implements JSObject {
  external void drawImage(JSObject image, num dx, num dy, num dw, num dh);
}

extension type _SeekableVideo._(JSObject _) implements JSObject {
  external set currentTime(num value);
  external set onseeked(JSFunction? handler);
  external set onloadeddata(JSFunction? handler);
}

/// Draws the frames at [times] through a hidden video element. Frames the
/// browser cannot seek to or draw are left out.
Future<List<Uint8List>> _grabFrames(
  String path,
  List<Duration> times, {
  required int maxWidth,
}) async {
  final video = _createVideo('video')
    ..preload = 'auto'
    ..muted = true;
  final seekable = video as _SeekableVideo;
  final frames = <Uint8List>[];
  Future<bool> wait(void Function(JSFunction?) listen) {
    final done = Completer<bool>();
    listen(
      ((JSObject _) {
        if (!done.isCompleted) done.complete(true);
      }).toJS,
    );
    video.onerror = ((JSObject _) {
      if (!done.isCompleted) done.complete(false);
    }).toJS;
    return done.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () => false,
    );
  }

  try {
    final loaded = wait((h) => seekable.onloadeddata = h);
    video.src = path;
    if (!await loaded) return frames;
    final width = video.videoWidth;
    final height = video.videoHeight;
    if (width <= 0 || height <= 0) return frames;
    final scale = width > maxWidth ? maxWidth / width : 1.0;
    final w = (width * scale).round();
    final h = (height * scale).round();
    final canvas = _createCanvas('canvas')
      ..width = w
      ..height = h;
    final context = canvas.getContext('2d');
    for (final at in times) {
      final seeked = wait((h) => seekable.onseeked = h);
      seekable.currentTime = at.inMicroseconds / Duration.microsecondsPerSecond;
      if (!await seeked) continue;
      try {
        context.drawImage(video, 0, 0, w, h);
        final url = canvas.toDataURL('image/jpeg', 0.85);
        final comma = url.indexOf(',');
        if (comma > 0) frames.add(base64Decode(url.substring(comma + 1)));
      } catch (_) {
        // A frame the browser will not draw leaves a gap.
      }
    }
    return frames;
  } finally {
    seekable
      ..onseeked = null
      ..onloadeddata = null;
    video
      ..onerror = null
      ..src = '';
  }
}

/// The web's picked file is a blob URL the page owns until it unloads; it
/// is kept as it is.
Future<XFile> keepPickedVideo(XFile picked) async => picked;

/// Nothing was copied on the web.
Future<void> releasePickedVideo(XFile kept) async {}
