import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show ValueListenable;

import 'e2ee/sender/message_attachment.dart'
    show kMaxVoiceDuration, kVoiceWaveformBars;

/// The wire name of FEATURE_CHAT_VOICE: recording voice messages in encrypted
/// chats. Received ones play whatever it says.
const kFeatureChatVoice = 'chat_voice';

/// A shorter recording is a slip of the finger: it is dropped.
const kMinVoiceDuration = Duration(milliseconds: 700);

/// A finished recording. It is only ever in memory.
class VoiceClip {
  const VoiceClip({
    required this.bytes,
    required this.mimeType,
    required this.duration,
    required this.waveform,
  });

  final Uint8List bytes;
  final String mimeType;
  final Duration duration;

  /// How loud it is over its length: [kVoiceWaveformBars] bars or fewer, 0 to
  /// 255.
  final Uint8List waveform;
}

enum VoiceStart {
  recording,

  /// The person, or their device, does not let the app use the microphone.
  denied,

  /// No microphone, or another app has it.
  unavailable,
}

/// The device's microphone. One recording at a time.
abstract interface class VoiceRecorder {
  /// Asks for the microphone when that was not answered yet, and starts.
  Future<VoiceStart> start();

  /// How long the recording is and how loud it is now (0 to 1), about ten
  /// times a second while it runs.
  Stream<({Duration elapsed, double level})> get ticks;

  /// Whether it stands still: a call or another app took the microphone.
  ValueListenable<bool> get interrupted;

  /// Ends it; null when nothing was recorded.
  Future<VoiceClip?> stop();

  /// Ends it and keeps nothing.
  Future<void> cancel();
}

/// What plays now, if anything.
class VoicePlayback {
  const VoicePlayback({
    this.id = '',
    this.playing = false,
    this.position = Duration.zero,
  });

  /// The id given to [VoicePlayer.play]; '' when nothing is loaded.
  final String id;
  final bool playing;
  final Duration position;
}

/// Plays voice messages, one at a time: starting another stops the first.
abstract interface class VoicePlayer {
  ValueListenable<VoicePlayback> get state;

  /// Plays [bytes] from [from], or goes on when [id] is loaded and paused.
  /// Throws when the device cannot play them.
  Future<void> play(
    String id,
    Uint8List bytes,
    String mimeType, {
    Duration? from,
  });
  Future<void> pause();

  /// Stops and forgets what was loaded.
  Future<void> stop();
}

/// [levels] (0 to 1, any number) as at most [bars] bars: each the loudest of
/// its stretch.
Uint8List waveformOf(List<double> levels, {int bars = kVoiceWaveformBars}) {
  if (levels.isEmpty) return Uint8List(0);
  final n = math.min(bars, levels.length);
  final out = Uint8List(n);
  for (var i = 0; i < n; i++) {
    final from = i * levels.length ~/ n;
    final to = math.max(from + 1, (i + 1) * levels.length ~/ n);
    var top = 0.0;
    for (var j = from; j < to; j++) {
      top = math.max(top, levels[j]);
    }
    out[i] = (top.clamp(0.0, 1.0) * 255).round();
  }
  return out;
}

/// A microphone level in dBFS as 0 to 1: speech is between -50 and 0.
double levelOfDecibels(double db) =>
    db.isFinite ? ((db + 50) / 50).clamp(0.0, 1.0) : 0;

/// Whether a recording of [elapsed] has to end now.
bool voiceTooLong(Duration elapsed) => elapsed >= kMaxVoiceDuration;
