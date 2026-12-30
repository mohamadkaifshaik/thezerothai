import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'speech_audio.dart';
import 'speech_engine.dart' show kSpeechSampleRate;

SpeechAudio createPlatformSpeechAudio() => const BrowserSpeechAudio();

@JS('OfflineAudioContext')
extension type _AudioContext._(JSObject _) implements JSObject {
  external factory _AudioContext(int channels, int length, int sampleRate);
  external JSPromise<_AudioBuffer> decodeAudioData(JSArrayBuffer sound);
}

extension type _AudioBuffer._(JSObject _) implements JSObject {
  external int get numberOfChannels;
  external int get length;
  external JSFloat32Array getChannelData(int channel);
}

/// [SpeechAudio] with the browser's own decoders.
class BrowserSpeechAudio implements SpeechAudio {
  const BrowserSpeechAudio();

  /// The browser brings what it decodes to the rate of the context.
  @override
  Future<Float32List> ofBytes(Uint8List sound, String mimeType) async {
    try {
      final decoded = await _AudioContext(1, 1, kSpeechSampleRate)
          // It takes the buffer away: a copy.
          .decodeAudioData(Uint8List.fromList(sound).buffer.toJS)
          .toDart;
      final channels = [
        for (var i = 0; i < decoded.numberOfChannels; i++)
          decoded.getChannelData(i).toDart,
      ];
      final mono = Float32List(decoded.length);
      for (final channel in channels) {
        for (var i = 0; i < mono.length; i++) {
          mono[i] += channel[i] / channels.length;
        }
      }
      return mono;
    } on Object {
      throw const SpeechAudioException();
    }
  }

  @override
  Future<Float32List> ofSource(
    String source, {
    required Duration start,
    required Duration length,
    Future<void>? cancelled,
  }) => throw const SpeechAudioException();
}
