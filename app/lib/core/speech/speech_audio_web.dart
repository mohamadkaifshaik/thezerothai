import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'adts.dart';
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

/// The video worker. Change the number with it: a page that is still open must
/// not meet a newer worker.
const kVideoWorkerUrl = 'video_worker.js?v=3';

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
  external JSUint8Array? get pcm;
}

/// [SpeechAudio] with the browser's own decoder where that is safe, and with the
/// FFmpeg that also converts the videos of posts.
class BrowserSpeechAudio implements SpeechAudio {
  const BrowserSpeechAudio();

  /// The browser decodes all of a file or nothing, so it only gets one whose
  /// length is known: what our Android app records. FFmpeg, which is a download
  /// of 10 MB the first time, takes the others and stops at [kLongestSound].
  @override
  Future<Float32List> ofBytes(Uint8List sound, String mimeType) async {
    final frames = adtsUpTo(sound, kLongestSound);
    if (frames == null) {
      return _withFfmpeg(
        {'bytes': sound.toJS},
        // What a browser records, and WAV; nothing that names other files.
        ['-format_whitelist', 'matroska,mov,ogg,aac,wav'],
        length: kLongestSound,
      );
    }
    try {
      // It brings what it decodes to the rate of the context.
      final decoded = await _AudioContext(1, 1, kSpeechSampleRate)
          // It takes the buffer away: a copy.
          .decodeAudioData(Uint8List.fromList(frames).buffer.toJS)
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
  }) => _withFfmpeg(
    {'url': source},
    ['-f', 'mov'],
    start: start,
    // As long as the file says it is.
    length: length < kLongestSound ? length : kLongestSound,
    cancelled: cancelled,
  );

  /// [from]: the file's bytes or its address, see `video_worker.js`. [format]:
  /// what kinds of file it may be.
  static Future<Float32List> _withFfmpeg(
    Map<String, Object> from,
    List<String> format, {
    Duration start = Duration.zero,
    required Duration length,
    Future<void>? cancelled,
  }) async {
    final sound = Completer<Float32List>();
    void fail() {
      if (!sound.isCompleted) sound.completeError(const SpeechAudioException());
    }

    final worker = _Worker(kVideoWorkerUrl)
      ..onmessage = ((_Event event) {
        final pcm = event.data.pcm?.toDart;
        if (pcm == null) return fail();
        if (!sound.isCompleted) {
          sound.complete(
            pcm.buffer.asFloat32List(pcm.offsetInBytes, pcm.length ~/ 4),
          );
        }
      }).toJS
      ..onerror = ((JSObject _) => fail()).toJS;
    unawaited(cancelled?.then((_) => fail()));
    String seconds(Duration d) =>
        (d.inMicroseconds / Duration.microsecondsPerSecond).toStringAsFixed(3);
    try {
      worker.postMessage(
        {
              ...from,
              'pcmCommand': [
                ...['-v', 'error', '-protocol_whitelist', 'file', ...format],
                ...['-ss', seconds(start), '-i', '/in/source'],
                ...['-map', '0:a:0', '-t', seconds(length)],
                ...['-ac', '1', '-ar', '$kSpeechSampleRate'],
                ...['-f', 'f32le', 'sound.f32'],
              ],
            }.jsify()!
            as JSObject,
      );
      return await sound.future.timeout(const Duration(minutes: 3));
    } on Object {
      throw const SpeechAudioException();
    } finally {
      worker.terminate();
    }
  }
}
