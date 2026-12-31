import 'dart:typed_data';

import 'speech_audio_io.dart'
    if (dart.library.js_interop) 'speech_audio_web.dart'
    as impl;

/// No more than this is read of anything: twice as long as a voice message or a
/// video can be. Somebody else made the file, and a small one can hold days of
/// silence, which would take all the memory there is. The same number is in
/// `SpeechAudioChannel.kt`.
const kLongestSound = Duration(minutes: 10);

/// Gets the sound out of recordings and videos the way the engine wants it:
/// mono, 16 kHz, at most [kLongestSound]. In memory only: an opened voice
/// message is never on the disk.
abstract interface class SpeechAudio {
  /// The sound of a whole recording.
  Future<Float32List> ofBytes(Uint8List sound, String mimeType);

  /// The sound of part of a video. [source]: a path, or an address the player
  /// of this platform could open as well (`blob:` in a browser, the loopback
  /// address of a chat video on Android). Once [cancelled] completes, it fails.
  Future<Float32List> ofSource(
    String source, {
    required Duration start,
    required Duration length,
    Future<void>? cancelled,
  });
}

/// The sound could not be read: none in it, damaged, unknown, or given up.
class SpeechAudioException implements Exception {
  const SpeechAudioException();

  @override
  String toString() => 'SpeechAudioException';
}

SpeechAudio createSpeechAudio() => impl.createPlatformSpeechAudio();

/// 16-bit little-endian samples as the numbers the engine takes.
Float32List floatsOfPcm16(Uint8List pcm) {
  final data = ByteData.sublistView(pcm);
  final out = Float32List(pcm.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = data.getInt16(i * 2, Endian.little) / 32768;
  }
  return out;
}
