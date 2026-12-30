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
  /// Asks for the microphone if needed. The sound ends after [stop].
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

/// [bytes] of 16-bit samples, which may be cut in the middle of one.
Stream<Float32List> samplesOf(Stream<Uint8List> bytes) async* {
  var left = Uint8List(0);
  await for (final chunk in bytes) {
    final all = Uint8List(left.length + chunk.length)
      ..setAll(0, left)
      ..setAll(left.length, chunk);
    final whole = all.length & ~1;
    left = Uint8List.sublistView(all, whole);
    if (whole > 0) yield floatsOfPcm16(Uint8List.sublistView(all, 0, whole));
  }
}
