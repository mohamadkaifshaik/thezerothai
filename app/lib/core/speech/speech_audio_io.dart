import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'speech_audio.dart';

SpeechAudio createPlatformSpeechAudio() => const ChannelSpeechAudio();

/// [SpeechAudio] with Android's own decoders (`SpeechAudioChannel.kt`). Any
/// other platform has no such channel, and every call fails.
class ChannelSpeechAudio implements SpeechAudio {
  const ChannelSpeechAudio();

  static const _channel = MethodChannel('dzeroth/speech_audio');
  static int _next = 0;

  @override
  Future<Float32List> ofBytes(Uint8List sound, String mimeType) =>
      _decoded('bytes', {'sound': sound});

  @override
  Future<Float32List> ofSource(
    String source, {
    required Duration start,
    required Duration length,
    Future<void>? cancelled,
  }) => _decoded('source', {
    'source': source,
    'startMs': start.inMilliseconds,
    'lengthMs': length.inMilliseconds,
  }, cancelled: cancelled);

  static Future<Float32List> _decoded(
    String method,
    Map<String, Object> arguments, {
    Future<void>? cancelled,
  }) async {
    final job = _next++;
    var done = false;
    unawaited(
      cancelled?.then((_) async {
        if (!done) await _channel.invokeMethod<void>('cancel', {'jobId': job});
      }, onError: (Object _) {}),
    );
    try {
      final pcm = await _channel.invokeMethod<Uint8List>(method, {
        ...arguments,
        'jobId': job,
      });
      if (pcm == null) throw const SpeechAudioException();
      return floatsOfPcm16(pcm);
    } on PlatformException {
      throw const SpeechAudioException();
    } on MissingPluginException {
      throw const SpeechAudioException();
    } finally {
      done = true;
    }
  }
}
