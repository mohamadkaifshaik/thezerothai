import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

import 'speech_audio.dart' show floatsOfPcm16;
import 'speech_engine.dart' show kSpeechSampleRate;

enum MicStart {
  listening,

  /// The person, or their device, does not let the app use the microphone.
  denied,

  /// No microphone, or another app has it.
  unavailable,
}

/// The microphone as the engine wants it: mono, 16 kHz. Nothing is kept.
abstract interface class MicSamples {
  /// Asks for the microphone if needed. The sound begins now, whenever it is
  /// listened to, and ends after [stop].
  Future<(MicStart, Stream<Float32List>)> start();
  Future<void> stop();
}

/// [MicSamples] over the `record` package.
class DeviceMicSamples implements MicSamples {
  AudioRecorder? _recorder;

  @override
  Future<(MicStart, Stream<Float32List>)> start() async {
    await stop();
    final recorder = _recorder = AudioRecorder();
    const nothing = Stream<Float32List>.empty();
    try {
      if (!await recorder.hasPermission()) {
        await stop();
        return (MicStart.denied, nothing);
      }
      final bytes = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: kSpeechSampleRate,
          numChannels: 1,
          echoCancel: true,
          noiseSuppress: true,
        ),
      );
      return (MicStart.listening, samplesOf(bytes));
    } on Object {
      await stop();
      return (MicStart.unavailable, nothing);
    }
  }

  @override
  Future<void> stop() async {
    final recorder = _recorder;
    _recorder = null;
    try {
      await recorder?.stop();
      await recorder?.dispose();
    } on Object {
      // It is let go of either way.
    }
  }
}

/// The sound of [live], 16-bit samples that may be cut in the middle of one,
/// from this moment on: what comes before somebody listens is kept for them.
/// `record` throws away what nobody hears, and the engine may first have to
/// finish something else.
Stream<Float32List> samplesOf(Stream<Uint8List> live) {
  var left = Uint8List(0);
  final sound = StreamController<Float32List>();
  final hearing = live.listen(
    (chunk) {
      final all = Uint8List(left.length + chunk.length)
        ..setAll(0, left)
        ..setAll(left.length, chunk);
      final whole = all.length & ~1;
      left = Uint8List.sublistView(all, whole);
      if (whole > 0) {
        sound.add(floatsOfPcm16(Uint8List.sublistView(all, 0, whole)));
      }
    },
    onError: sound.addError,
    onDone: sound.close,
  );
  // Not its future: nobody has to wait for the microphone to be let go of.
  sound.onCancel = () {
    unawaited(hearing.cancel());
  };
  return sound.stream;
}
