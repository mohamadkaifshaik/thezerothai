import 'dart:async';

import 'package:dzeroth/features/messages/domain/voice_messages.dart';
import 'package:flutter/foundation.dart';

/// A microphone the test speaks into with [tick].
class FakeVoiceRecorder implements VoiceRecorder {
  final calls = <String>[];
  VoiceStart answer = VoiceStart.recording;

  /// [start] waits for it.
  Completer<void>? asking;
  final _ticks =
      StreamController<({Duration elapsed, double level})>.broadcast();
  @override
  final ValueNotifier<bool> interrupted = ValueNotifier(false);
  Duration elapsed = Duration.zero;
  final levels = <double>[];

  void tick(Duration at, [double level = 0.5]) {
    elapsed = at;
    levels.add(level);
    _ticks.add((elapsed: at, level: level));
  }

  @override
  Stream<({Duration elapsed, double level})> get ticks => _ticks.stream;

  @override
  Future<VoiceStart> start() async {
    calls.add('start');
    elapsed = Duration.zero;
    levels.clear();
    await asking?.future;
    return answer;
  }

  @override
  Future<VoiceClip?> stop() async {
    calls.add('stop');
    return elapsed < kMinVoiceDuration
        ? null
        : VoiceClip(
            bytes: Uint8List.fromList(List.filled(100, 7)),
            mimeType: 'audio/aac',
            duration: elapsed,
            waveform: waveformOf(levels),
          );
  }

  @override
  Future<void> cancel() async => calls.add('cancel');
}

class FakeVoicePlayer implements VoicePlayer {
  final calls = <String>[];

  /// What the next [play] throws.
  Object? fails;

  @override
  final ValueNotifier<VoicePlayback> state = ValueNotifier(
    const VoicePlayback(),
  );

  void at(Duration position) => state.value = VoicePlayback(
    id: state.value.id,
    playing: true,
    position: position,
  );

  @override
  Future<void> play(
    String id,
    Uint8List bytes,
    String mimeType, {
    Duration? from,
  }) async {
    calls.add('play $id ${bytes.length} $mimeType ${from?.inMilliseconds}');
    if (fails case final fails?) {
      this.fails = null;
      throw fails;
    }
    state.value = VoicePlayback(
      id: id,
      playing: true,
      position: from ?? Duration.zero,
    );
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    state.value = VoicePlayback(
      id: state.value.id,
      position: state.value.position,
    );
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
    state.value = const VoicePlayback();
  }
}
