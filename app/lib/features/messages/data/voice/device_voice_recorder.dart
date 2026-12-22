import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show ValueListenable, ValueNotifier, kIsWeb;
import 'package:record/record.dart';

import '../../domain/voice_messages.dart';
import 'blob_url.dart';

/// [VoiceRecorder] over the `record` package. Nothing is written to disk: a
/// phone hands the encoded sound over as a stream, a browser keeps it in
/// memory.
class DeviceVoiceRecorder implements VoiceRecorder {
  DeviceVoiceRecorder({AudioRecorder Function()? create})
    : _create = create ?? AudioRecorder.new;

  static const _tick = Duration(milliseconds: 100);

  final AudioRecorder Function() _create;
  AudioRecorder? _recorder;
  final _ticks =
      StreamController<({Duration elapsed, double level})>.broadcast();
  final _interrupted = ValueNotifier(false);
  final _clock = Stopwatch();
  final _levels = <double>[];
  final _subscriptions = <StreamSubscription<void>>[];
  BytesBuilder _bytes = BytesBuilder(copy: false);
  Completer<void>? _streamEnd;
  String _mimeType = '';

  @override
  Stream<({Duration elapsed, double level})> get ticks => _ticks.stream;

  @override
  ValueListenable<bool> get interrupted => _interrupted;

  static RecordConfig _config(AudioEncoder encoder) => RecordConfig(
    encoder: encoder,
    bitRate: 24000,
    // Opus has no 22.05 or 44.1 kHz; AAC takes 16 kHz as well.
    sampleRate: encoder == AudioEncoder.opus ? 48000 : 16000,
    numChannels: 1,
    echoCancel: true,
    noiseSuppress: true,
    autoGain: true,
    // After a call it goes on by itself.
    audioInterruption: AudioInterruptionMode.pauseResume,
  );

  @override
  Future<VoiceStart> start() async {
    await cancel();
    final recorder = _recorder = _create();
    try {
      if (!await recorder.hasPermission()) {
        await _end();
        return VoiceStart.denied;
      }
      _subscriptions
        ..add(
          recorder.onStateChanged().listen((state) {
            _interrupted.value = state == RecordState.pause;
            state == RecordState.record ? _clock.start() : _clock.stop();
          }),
        )
        ..add(
          recorder.onAmplitudeChanged(_tick).listen((a) {
            if (_interrupted.value) return;
            final level = levelOfDecibels(a.current);
            _levels.add(level);
            _ticks.add((elapsed: _clock.elapsed, level: level));
          }),
        );
      if (kIsWeb) {
        // The first the browser has; its own container for each.
        final encoder = await recorder.isEncoderSupported(AudioEncoder.opus)
            ? AudioEncoder.opus
            : AudioEncoder.aacLc;
        _mimeType = encoder == AudioEncoder.opus ? 'audio/webm' : 'audio/mp4';
        await recorder.start(_config(encoder), path: '');
      } else {
        _mimeType = 'audio/aac';
        final end = _streamEnd = Completer<void>();
        _subscriptions.add(
          (await recorder.startStream(_config(AudioEncoder.aacLc)))
              .listen(_bytes.add, onDone: end.complete, onError: (Object _) {}),
        );
      }
      _clock.start();
      return VoiceStart.recording;
    } on Object {
      await _end();
      return VoiceStart.unavailable;
    }
  }

  @override
  Future<VoiceClip?> stop() async {
    final recorder = _recorder;
    if (recorder == null) return null;
    _clock.stop();
    final elapsed = _clock.elapsed;
    final waveform = waveformOf(_levels);
    final mimeType = _mimeType;
    try {
      final path = await recorder.stop();
      final Uint8List bytes;
      if (kIsWeb) {
        if (path == null) return null;
        bytes = await takeBlobUrl(path);
      } else {
        await _streamEnd?.future.timeout(
          const Duration(seconds: 2),
          onTimeout: () {},
        );
        bytes = _bytes.takeBytes();
      }
      if (bytes.isEmpty || elapsed < kMinVoiceDuration) return null;
      return VoiceClip(
        bytes: bytes,
        mimeType: mimeType,
        duration: elapsed,
        waveform: waveform,
      );
    } on Object {
      return null;
    } finally {
      await _end();
    }
  }

  @override
  Future<void> cancel() async {
    final recorder = _recorder;
    if (recorder == null) return;
    try {
      await recorder.cancel();
    } on Object {
      // It ends below all the same.
    }
    await _end();
  }

  Future<void> _end() async {
    final recorder = _recorder;
    _recorder = null;
    for (final s in _subscriptions) {
      unawaited(s.cancel());
    }
    _subscriptions.clear();
    _bytes = BytesBuilder(copy: false);
    _streamEnd = null;
    _levels.clear();
    _interrupted.value = false;
    _clock
      ..stop()
      ..reset();
    try {
      await recorder?.dispose();
    } on Object {
      // Gone either way.
    }
  }
}
