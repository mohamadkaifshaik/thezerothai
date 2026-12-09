import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import '../../domain/processing_cancellation.dart';
import '../../domain/video_edit.dart';
import '../../domain/video_transcoder.dart';
import 'video_conversion.dart';

/// MethodChannel implementation of [VideoTranscoder] backed by AndroidX Media3
/// Transformer on Android and AVFoundation on iOS.
class MethodChannelVideoTranscoder implements VideoTranscoder {
  MethodChannelVideoTranscoder({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'dzeroth/video_transcoder';

  final MethodChannel _channel;
  int _nextJobId = 0;

  String _allocateJobId() => 'job-${++_nextJobId}';

  @override
  Future<void> transcode({
    required String inputPath,
    required String outputPath,
    required ClipEdit edit,
    List<VideoOverlaySpec> overlays = const [],
    required ProcessingCancellation cancellation,
  }) async {
    cancellation.throwIfCancelled();
    final jobId = _allocateJobId();
    final maxLengthMs = edit.length == null
        ? 301 * 1000
        : edit.length!.inMilliseconds;
    final future = _channel.invokeMethod<void>('transcode', <String, Object?>{
      'jobId': jobId,
      'inputPath': inputPath,
      'outputPath': outputPath,
      'startMs': edit.start.inMilliseconds,
      'lengthMs': maxLengthMs,
      'muted': edit.muted,
      'maxDimension': 1920,
      'videoBitrate': videoBitrateFor(edit.length),
      'audioBitrate': 128000,
      'maxFps': 30,
      'overlays': [
        for (final overlay in overlays)
          <String, Object?>{
            'path': overlay.path,
            'position': overlay.position.name,
            'startMs': overlay.start?.inMilliseconds,
            'endMs': overlay.end?.inMilliseconds,
          },
      ],
    });
    try {
      await cancellation.guard(future);
    } on ImageProcessingCancelled {
      unawaited(_cancelBestEffort(jobId));
      rethrow;
    } on PlatformException {
      throw const FormatException(unreadableClip);
    } on MissingPluginException {
      throw const FormatException(unreadableClip);
    }
  }

  @override
  Future<VideoProbeResult> probe(String path) async {
    try {
      final result = await _channel.invokeMapMethod<String, Object?>('probe', {
        'path': path,
      });
      if (result == null) {
        throw const FormatException(unreadableClip);
      }
      final width = (result['width'] as num?)?.toInt() ?? 0;
      final height = (result['height'] as num?)?.toInt() ?? 0;
      final duration = (result['durationSeconds'] as num?)?.toDouble() ?? 0;
      if (width <= 0 || height <= 0 || !duration.isFinite || duration <= 0) {
        throw const FormatException(unreadableClip);
      }
      return (width: width, height: height, durationSeconds: duration);
    } on PlatformException {
      throw const FormatException(unreadableClip);
    } on MissingPluginException {
      throw const FormatException(unreadableClip);
    }
  }

  @override
  Future<bool> extractPoster({
    required String inputPath,
    required String outputPath,
    required Duration at,
    int maxWidth = 480,
  }) async {
    try {
      final ok = await _channel.invokeMethod<bool>('extractPoster', {
        'inputPath': inputPath,
        'outputPath': outputPath,
        'atMs': at.inMilliseconds,
        'maxWidth': maxWidth,
      });
      if (ok != true) return false;
      final file = File(outputPath);
      return await file.exists() && await file.length() > 0;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<void> extractCaptionAudio({
    required String inputPath,
    required String outputPath,
    required VideoAudioWindow window,
    required ProcessingCancellation cancellation,
  }) async {
    cancellation.throwIfCancelled();
    final jobId = _allocateJobId();
    final future = _channel.invokeMethod<void>('extractCaptionAudio', {
      'jobId': jobId,
      'inputPath': inputPath,
      'outputPath': outputPath,
      'startMs': window.start.inMilliseconds,
      'lengthMs': window.length.inMilliseconds,
    });
    try {
      await cancellation.guard(future);
    } on ImageProcessingCancelled {
      unawaited(_cancelBestEffort(jobId));
      rethrow;
    } on PlatformException {
      throw const FormatException('Could not read audio from this video.');
    } on MissingPluginException {
      throw const FormatException('Could not read audio from this video.');
    }
  }

  Future<void> _cancelBestEffort(String jobId) async {
    try {
      await _channel.invokeMethod<void>('cancel', {'jobId': jobId});
    } on Object {
      // Cancellation is best-effort; ignore if job already completed.
    }
  }
}
