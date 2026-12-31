import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/speech_feature_flags.dart';
import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/speech/speech_engine.dart';
import '../../../../core/speech/speech_flow.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/speech/speech_copy.dart';
import '../../../../shared/widgets/speech/speech_flow_view.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/chat_images.dart';
import '../../domain/e2ee/sender/message_attachment.dart';
import '../../domain/voice_messages.dart';
import '../../domain/chat_transcripts.dart';
import '../widgets/chat_image.dart' show watchChatImages;
import '../widgets/voice_message.dart';
import '../widgets/voice_transcript_view.dart' show watchTranscripts;
import 'media_send_rows.dart' show maybeMediaSends;

abstract final class VoiceRecordCopy {
  static const record = 'Record a voice message';
  static const send = 'Send voice message';
  static const discard = 'Discard recording';
  static const toText = 'Turn into text';
  static const recording = 'Recording';
  static const waiting = 'Paused';
  static const denied = SpeechCopy.micDenied;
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

  SpeechFlow? _writing;

  /// [held] on its way to text, once that was asked for.
  SpeechFlow? get writing => _writing;

  /// Stops the recording and holds it, to be written down by the flow [flowOf]
  /// makes of it. Null when there is nothing to write down.
  Future<SpeechFlow?> write(SpeechFlow Function(VoiceClip clip) flowOf) async {
    if (_stage == VoiceStage.recording) await _hold();
    final held = _held;
    if (held == null || _disposed) return null;
    if (_writing case final writing?) return writing;
    final flow = _writing = flowOf(held);
    notifyListeners();
    return flow;
  }

  void _endWriting() {
    final flow = _writing;
    _writing = null;
    // Not from inside the flow's own notification.
    if (flow != null) scheduleMicrotask(flow.dispose);
  }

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
      _endWriting();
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
    _endWriting();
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
    _endWriting();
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

/// Writes down what [voice] recorded in [scope] and hands the text to [insert];
/// the recording is gone then. Until that, and whenever it does not work, it is
/// held: it can be sent as it is.
Future<void> voiceToText(
  BuildContext context,
  VoiceComposer voice,
  ChatScope scope, {
  required ChatTranscripts transcripts,
  required bool onMobileData,
  required void Function(String text) insert,
}) async {
  unawaited(maybeVoicePlayer(context)?.stop());
  final flow = await voice.write((clip) {
    final flow = transcripts.ofRecording(scope, clip);
    flow.addListener(() {
      if (flow.value case SpeechDone(:final words)) {
        unawaited(voice.discard());
        insert(speechText(words));
      }
    });
    return flow;
  });
  if (flow == null || !context.mounted) return;
  await startSpeech(
    context,
    transcripts.speech,
    flow,
    onMobileData: onMobileData,
  );
}

/// The composer while [voice] records or holds a recording.
class VoiceRecordingBar extends StatelessWidget {
  const VoiceRecordingBar({
    super.key,
    required this.voice,
    required this.sendButton,
    this.chat,
    this.onText,
  });

  final VoiceComposer voice;
  final Widget sendButton;

  /// The chat it is recorded in, and what takes its text; null: it can only be
  /// sent.
  final ChatScope? chat;
  final void Function(String text)? onText;

  static const toTextKey = ValueKey('voice-to-text');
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
    final chat = this.chat;
    final onText = this.onText;
    final transcripts = chat == null || onText == null
        ? null
        : watchTranscripts(context, kFeatureLocalVoiceTranscribe);
    if (transcripts == null) return _row(context, null);
    unawaited(transcripts.speech.check());
    final onMobileData = watchOnMobileData(context);
    final flow = voice.writing;
    return ListenableBuilder(
      listenable: Listenable.merge([transcripts.speech.available, flow]),
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (flow != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: SpeechFlowView(
                flow: flow,
                speech: transcripts.speech,
                color: Theme.of(context).colorScheme.onSurface,
                onMobileData: onMobileData,
                showIdle: false,
                done: (_, _) => const SizedBox.shrink(),
              ),
            ),
          _row(
            context,
            transcripts.speech.available.value != true ||
                    voice.stage == VoiceStage.starting ||
                    (flow != null && flow.value is! SpeechIdle)
                ? null
                : () => unawaited(
                    voiceToText(
                      context,
                      voice,
                      chat!,
                      transcripts: transcripts,
                      onMobileData: onMobileData,
                      insert: onText!,
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, VoidCallback? toText) {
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
        if (toText != null)
          AppIconButton(
            key: toTextKey,
            icon: DzIcons.text,
            tooltip: VoiceRecordCopy.toText,
            onPressed: toText,
          ),
        sendButton,
      ],
    );
  }
}
