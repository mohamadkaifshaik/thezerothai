import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/chat_images.dart';
import '../../domain/e2ee/sender/message_attachment.dart';
import '../../domain/voice_messages.dart';
import '../widgets/chat_image.dart' show watchChatImages;
import '../widgets/voice_message.dart';
import 'media_send_rows.dart' show maybeMediaSends;

abstract final class VoiceRecordCopy {
  static const record = 'Record a voice message';
  static const send = 'Send voice message';
  static const discard = 'Discard recording';
  static const recording = 'Recording';
  static const waiting = 'Paused';
  static const denied =
      "DZEROTH can't use the microphone. Allow it in your device's settings.";
  static const unavailable = "Couldn't start recording. Try again.";
  static const failed = "Couldn't save the voice message. Try again.";
  static const limit = 'Voice messages can be 5 minutes long.';
}

/// Whether voice messages can be recorded for the caller here (watched: the
/// microphone follows the flags `chat_media` and `chat_voice`).
bool watchVoiceRecording(BuildContext context) =>
    watchChatImages(context) != null &&
    maybeMediaSends(context) != null &&
    maybeVoiceRecorder(context) != null &&
    context.select(
      (OnboardingBloc? b) =>
          b?.state.enabledFeatures.contains(kFeatureChatVoice) ?? false,
    );

/// The microphone above [context], or null when there is none.
VoiceRecorder? maybeVoiceRecorder(BuildContext context) {
  try {
    return RepositoryProvider.of<VoiceRecorder>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  } on FlutterError {
    // flutter_bloc reports a missing repository as a FlutterError.
    return null;
  }
}

enum VoiceStage {
  /// The ordinary composer.
  idle,

  /// The device is asked for its microphone.
  starting,
  recording,

  /// Stopped and not sent: the limit was reached, or the app went to the
  /// background. The person listens, sends or discards it.
  held,
}

/// A voice message being recorded in the composer of one chat.
class VoiceComposer extends ChangeNotifier with WidgetsBindingObserver {
  VoiceComposer() {
    WidgetsBinding.instance.addObserver(this);
  }

  VoiceRecorder? _recorder;
  StreamSubscription<void>? _ticks;
  bool _disposed = false;

  VoiceStage _stage = VoiceStage.idle;
  VoiceStage get stage => _stage;

  Duration _elapsed = Duration.zero;
  Duration get elapsed => _held?.duration ?? _elapsed;

  final List<int> _bars = [];

  /// The bars so far, the newest last.
  Uint8List get bars => _held?.waveform ?? Uint8List.fromList(_bars);

  VoiceClip? _held;
  VoiceClip? get held => _held;

  String? _error;

  /// Why it did not record or was not saved, until the next try.
  String? get error => _error;

  /// Whether a call or another app has the microphone now.
  bool get interrupted => _recorder?.interrupted.value ?? false;

  Future<void> start(VoiceRecorder recorder, VoicePlayer? player) async {
    if (_stage != VoiceStage.idle) return;
    _set(VoiceStage.starting, error: null);
    await player?.stop();
    final answer = await recorder.start();
    if (_disposed || _stage != VoiceStage.starting) {
      return recorder.cancel(); // closed, or in the background, meanwhile
    }
    switch (answer) {
      case VoiceStart.recording:
        break;
      case VoiceStart.denied:
        return _set(VoiceStage.idle, error: VoiceRecordCopy.denied);
      case VoiceStart.unavailable:
        return _set(VoiceStage.idle, error: VoiceRecordCopy.unavailable);
    }
    _recorder = recorder..interrupted.addListener(notifyListeners);
    _elapsed = Duration.zero;
    _bars.clear();
    _ticks = recorder.ticks.listen((tick) {
      _elapsed = tick.elapsed;
      _bars.add((tick.level * 255).round());
      if (voiceTooLong(tick.elapsed)) {
        unawaited(_hold(error: VoiceRecordCopy.limit));
      } else {
        notifyListeners();
      }
    });
    _set(VoiceStage.recording, error: null);
  }

  /// Ends the recording and answers it (also one that was held); null when
  /// there is nothing worth sending.
  Future<VoiceClip?> finish() async {
    final held = _held;
    if (held != null) {
      _held = null;
      _set(VoiceStage.idle, error: null);
      return held;
    }
    if (_stage != VoiceStage.recording) return null;
    final clip = await _stop();
    _set(VoiceStage.idle, error: null);
    return clip;
  }

  /// It could not be saved to send: it is still here.
  void failed(VoiceClip clip) {
    _held = clip;
    _set(VoiceStage.held, error: VoiceRecordCopy.failed);
  }

  Future<void> discard() async {
    if (_stage == VoiceStage.idle) return;
    final recorder = _release();
    _held = null;
    _set(VoiceStage.idle, error: null);
    await recorder?.cancel();
  }

  Future<void> _hold({String? error}) async {
    final clip = await _stop();
    if (clip == null) return _set(VoiceStage.idle, error: null);
    _held = clip;
    _set(VoiceStage.held, error: error);
  }

  Future<VoiceClip?> _stop() async => _release()?.stop();

  VoiceRecorder? _release() {
    unawaited(_ticks?.cancel());
    _ticks = null;
    final recorder = _recorder;
    _recorder = null;
    recorder?.interrupted.removeListener(notifyListeners);
    return recorder;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A phone gives an app in the background silence.
    if (state == AppLifecycleState.paused && _stage == VoiceStage.recording) {
      unawaited(_hold());
    }
  }

  void _set(VoiceStage stage, {required String? error}) {
    if (_disposed) return;
    _stage = stage;
    _error = error;
    notifyListeners();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _disposed = true;
    unawaited(_release()?.cancel());
    super.dispose();
  }
}

/// Sends what [voice] holds to [scope]; [sent] once it is saved.
Future<void> sendVoice(
  BuildContext context,
  VoiceComposer voice,
  ChatScope scope, {
  required String replyTo,
  required VoidCallback sent,
}) async {
  final sends = maybeMediaSends(context);
  final player = maybeVoicePlayer(context);
  if (sends == null) return;
  unawaited(player?.stop());
  final clip = await voice.finish();
  if (clip == null) return;
  try {
    await sends.addVoice(scope, clip, replyTo: replyTo);
    sent();
  } on Object {
    voice.failed(clip);
  }
}

/// The composer while [voice] records or holds a recording.
class VoiceRecordingBar extends StatelessWidget {
  const VoiceRecordingBar({
    super.key,
    required this.voice,
    required this.sendButton,
  });

  final VoiceComposer voice;
  final Widget sendButton;

  static const discardKey = ValueKey('voice-discard');
  static const listenKey = ValueKey('voice-listen');
  static const _heldId = 'recording';

  Future<void> _listen(BuildContext context, VoiceClip clip) async {
    final player = maybeVoicePlayer(context);
    if (player == null) return;
    final now = player.state.value;
    if (now.id == _heldId && now.playing) return player.pause();
    try {
      await player.play(_heldId, clip.bytes, clip.mimeType);
    } on Object {
      // It can still be sent; the other side may be able to play it.
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final held = voice.held;
    final player = held == null ? null : maybeVoicePlayer(context);
    final line = voice.interrupted
        ? VoiceRecordCopy.waiting
        : VoiceRecordCopy.recording;
    return Row(
      children: [
        AppIconButton(
          key: discardKey,
          icon: DzIcons.trash,
          tooltip: VoiceRecordCopy.discard,
          color: colors.error,
          onPressed: () {
            unawaited(player?.stop());
            unawaited(voice.discard());
          },
        ),
        const SizedBox(width: AppSpacing.xs),
        if (held != null && player != null)
          ValueListenableBuilder(
            valueListenable: player.state,
            builder: (context, now, _) {
              final playing = now.id == _heldId && now.playing;
              return AppIconButton(
                key: listenKey,
                icon: playing ? DzIcons.pause : DzIcons.play,
                tooltip: playing ? VoiceCopy.pause : VoiceCopy.play,
                onPressed: () => unawaited(_listen(context, held)),
              );
            },
          )
        else
          DzIcon(
            voice.interrupted ? DzIcons.mic : DzIcons.dot,
            size: 14,
            color: voice.interrupted ? colors.onSurfaceVariant : colors.error,
          ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          // Said when it starts and stops, not at every tick.
          child: Semantics(
            liveRegion: true,
            label: held == null ? line : null,
            child: ExcludeSemantics(
              excluding: held == null,
              child: VoiceWave(
                bars: voice.bars,
                color: colors.onSurface,
                width: double.infinity,
                alignEnd: held == null,
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          clockOf(voice.elapsed),
          style: theme.textTheme.bodyMedium?.copyWith(
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        sendButton,
      ],
    );
  }
}
