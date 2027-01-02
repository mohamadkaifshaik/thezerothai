import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/feature_flags/speech_feature_flags.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/speech/speech_engine.dart';
import '../../../../core/speech/speech_flow.dart';
import '../../../../core/speech/speech_languages.dart';
import '../../../../core/speech/speech_segment.dart';
import '../../../../core/speech/speech_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/translation/speech_pipeline.dart';
import '../../../../core/translation/translation_settings.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/speech/speech_copy.dart';
import '../../../../shared/widgets/speech/speech_flow_view.dart';
import '../../../../shared/widgets/speech/speech_language_sheet.dart';
import '../../../../shared/widgets/speech/speech_pipeline_host.dart';
import '../../../../shared/widgets/speech/translated_segments.dart';
import '../../../../shared/widgets/speech/translation_copy.dart';
import '../../../../shared/widgets/speech/translation_sheet.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/chat_images.dart';
import '../../domain/voice_messages.dart';
import '../../domain/chat_transcripts.dart';
import '../thread/copy_message.dart' show copyMessageText;
import 'message_bubble.dart' show kMessageReadMore;

/// The transcripts for the caller here while the feature [flag] is on (watched),
/// or null.
ChatTranscripts? watchTranscripts(BuildContext context, String flag) =>
    context.select((OnboardingBloc? b) => _on(b, flag))
    ? _transcriptsOf(context)
    : null;

/// [watchTranscripts] once, for the builder of a list, which may not watch.
ChatTranscripts? readTranscripts(BuildContext context, String flag) =>
    _on(context.read<OnboardingBloc?>(), flag) ? _transcriptsOf(context) : null;

bool _on(OnboardingBloc? b, String flag) =>
    b?.state.enabledFeatures.contains(flag) ?? false;

ChatTranscripts? _transcriptsOf(BuildContext context) {
  try {
    return RepositoryProvider.of<ChatTranscripts>(context, listen: false);
  } on ProviderNotFoundException {
    return null;
  } on FlutterError {
    // flutter_bloc reports a missing repository as a FlutterError.
    return null;
  }
}

/// Holds the [SpeechFlow] of one voice message while it shows, and gives it to
/// [builder]: null where there is no such thing for it.
class VoiceTranscriptHost extends StatefulWidget {
  const VoiceTranscriptHost({
    super.key,
    required this.scope,
    required this.attachment,
    required this.messageId,
    required this.builder,
  });

  final ChatScope scope;
  final pb.MessageAttachment attachment;

  /// '' while the message is not sent, or may not be opened yet: no transcript.
  final String messageId;
  final Widget Function(
    BuildContext context,
    SpeechService? speech,
    SpeechFlow? flow,
  )
  builder;

  @override
  State<VoiceTranscriptHost> createState() => _VoiceTranscriptHostState();
}

class _VoiceTranscriptHostState extends State<VoiceTranscriptHost> {
  ChatTranscripts? _transcripts;
  SpeechFlow? _flow;

  void _use(ChatTranscripts? transcripts, {required bool available}) {
    final wanted = available && widget.messageId.isNotEmpty
        ? transcripts
        : null;
    if (wanted == _transcripts) return;
    _close(widget);
    _transcripts = wanted;
    _flow = wanted?.open(widget.scope, widget.messageId, widget.attachment);
  }

  void _close(VoiceTranscriptHost of) {
    _transcripts?.close(of.scope, of.messageId);
    _transcripts = null;
    _flow = null;
  }

  @override
  void didUpdateWidget(VoiceTranscriptHost old) {
    super.didUpdateWidget(old);
    if (old.messageId != widget.messageId || old.scope != widget.scope) {
      _close(old);
    }
  }

  @override
  void dispose() {
    _close(widget);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final transcripts = watchTranscripts(context, kFeatureLocalVoiceTranscribe);
    if (transcripts == null) {
      _use(null, available: false);
      return widget.builder(context, null, null);
    }
    unawaited(transcripts.speech.check());
    return ValueListenableBuilder(
      valueListenable: transcripts.speech.available,
      builder: (context, available, _) {
        _use(transcripts, available: available ?? false);
        return widget.builder(context, transcripts.speech, _flow);
      },
    );
  }
}

/// The button beside a waveform that writes the message down. Gone once that
/// was asked for.
class VoiceTranscribeButton extends StatelessWidget {
  const VoiceTranscribeButton({
    super.key,
    required this.speech,
    required this.flow,
    required this.color,
  });

  final SpeechService speech;
  final SpeechFlow flow;
  final Color color;

  static const buttonKey = ValueKey('voice-transcribe');

  @override
  Widget build(BuildContext context) {
    final onMobileData = watchOnMobileData(context);
    return ValueListenableBuilder(
      valueListenable: flow,
      builder: (context, state, _) => state is SpeechIdle
          ? AppIconButton(
              key: buttonKey,
              icon: DzIcons.text,
              tooltip: SpeechCopy.transcribe,
              color: color,
              onPressed: () => unawaited(
                startSpeech(context, speech, flow, onMobileData: onMobileData),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

/// Under the waveform: how far the transcript is, then the transcript, and its
/// translation while that is turned on.
class VoiceTranscriptView extends StatelessWidget {
  const VoiceTranscriptView({
    super.key,
    required this.speech,
    required this.flow,
    required this.color,
    required this.translations,
    required this.playbackId,
    required this.playback,
    required this.onPlayFrom,
  });

  final SpeechService speech;
  final SpeechFlow flow;
  final Color color;

  /// Where those of this message are kept.
  final TranslationCache Function() translations;

  /// The id this message plays under, and what plays now.
  final String playbackId;
  final ValueListenable<VoicePlayback>? playback;

  /// Null where nothing can be played.
  final ValueChanged<Duration>? onPlayFrom;

  @override
  Widget build(BuildContext context) {
    final onMobileData = watchOnMobileData(context);
    return SpeechPipelineHost(
      flow: flow,
      cache: translations,
      builder: (context, pipeline, view) => SpeechFlowView(
        flow: flow,
        speech: speech,
        color: color,
        onMobileData: onMobileData,
        showIdle: false,
        soFar: view == null || view.segments.isEmpty
            ? null
            : (_) => TranslatedSegments(
                view: view,
                color: color,
                source: (segment) => SpokenText(
                  words: segment.words,
                  language: speechLanguageOf(segment.detectedLang)!,
                  color: color,
                ),
              ),
        done: (context, done) => _Transcript(
          done: done,
          color: color,
          pipeline: pipeline,
          view: view,
          onMobileData: onMobileData,
          playbackId: playbackId,
          playback: playback,
          onPlayFrom: onPlayFrom,
          onChange: () => unawaited(_change(context, done.language)),
        ),
      ),
    );
  }

  Future<void> _change(BuildContext context, SpeechLanguage now) async {
    final spoken = await speech.spoken.read();
    if (!context.mounted) return;
    final language = await showSpeechLanguageSheet(
      context,
      first: spoken,
      selected: now,
    );
    if (language != null && language != now) await flow.start(language);
  }
}

class _Transcript extends StatefulWidget {
  const _Transcript({
    required this.done,
    required this.color,
    required this.pipeline,
    required this.view,
    required this.onMobileData,
    required this.playbackId,
    required this.playback,
    required this.onPlayFrom,
    required this.onChange,
  });

  final SpeechDone done;
  final Color color;

  /// Both null where nothing can be translated.
  final SpeechPipeline? pipeline;
  final SpeechView? view;
  final bool onMobileData;
  final String playbackId;
  final ValueListenable<VoicePlayback>? playback;
  final ValueChanged<Duration>? onPlayFrom;
  final VoidCallback onChange;

  @override
  State<_Transcript> createState() => _TranscriptState();
}

class _TranscriptState extends State<_Transcript> {
  /// A message of five minutes would fill several screens.
  static const _shortLength = 400;
  static const _shortLines = 8;

  static const _copy = 'Copy';

  bool _open = false;

  /// Whether [segment] is what is heard [at] this moment.
  static bool _within(SpeechView view, SpeechSegment segment, Duration? at) {
    if (at == null || at.inMilliseconds < segment.startMs) return false;
    final next = view.segments.indexOf(segment) + 1;
    return next >= view.segments.length ||
        at.inMilliseconds < view.segments[next].startMs;
  }

  @override
  Widget build(BuildContext context) {
    final words = widget.done.words;
    final color = widget.color;
    final long = speechText(words).length > _shortLength;
    final pipeline = widget.pipeline;
    final on = (widget.view?.mode ?? SpeechMode.sttOnly) != SpeechMode.sttOnly;
    // A message in the person's own language is a transcript like any other.
    final view = on && widget.view!.stage is! TranslationOff
        ? widget.view
        : null;
    Widget text(VoicePlayback playback) {
      final at =
          playback.id == widget.playbackId && playback.position > Duration.zero
          ? playback.position
          : null;
      return view == null
          ? SpokenText(
              words: words,
              language: widget.done.language,
              color: color,
              maxLines: long && !_open ? _shortLines : null,
              at: at,
              onTapWord: widget.onPlayFrom,
            )
          : TranslatedSegments(
              view: view,
              color: color,
              longest: long && !_open ? _shortLength : null,
              source: (segment) => SpokenText(
                words: segment.words,
                language: widget.done.language,
                color: color,
                at: _within(view, segment, at) ? at : null,
                onTapWord: widget.onPlayFrom,
              ),
            );
    }

    final playback = widget.playback;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (playback == null)
            text(const VoicePlayback())
          else
            ValueListenableBuilder(
              valueListenable: playback,
              builder: (context, now, _) => text(now),
            ),
          if (view != null)
            TranslationStageView(
              pipeline: pipeline!,
              view: view,
              color: color,
              onMobileData: widget.onMobileData,
            ),
          Wrap(
            spacing: AppSpacing.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (long && !_open)
                SpeechAction(
                  label: kMessageReadMore,
                  color: color,
                  onTap: () => setState(() => _open = true),
                ),
              Text(
                widget.done.language.name,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: color.withValues(alpha: 0.85)),
              ),
              SpeechAction(
                label: SpeechCopy.change,
                color: color,
                onTap: widget.onChange,
              ),
              if (pipeline != null)
                SpeechAction(
                  label: on
                      ? TranslationCopy.translation
                      : TranslationCopy.translate,
                  color: color,
                  onTap: () => unawaited(
                    showTranslationSheet(context, pipeline.service),
                  ),
                ),
              SpeechAction(
                label: _copy,
                color: color,
                onTap: () => unawaited(
                  copyMessageText(
                    context,
                    view == null ? speechText(words) : shownSpeech(view),
                    private: true,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// What was said: a tap on a word plays from there ([onTapWord]), and the word
/// heard [at] this moment is marked. One text for a screen reader, which seeks
/// in the waveform instead.
class SpokenText extends StatelessWidget {
  const SpokenText({
    super.key,
    required this.words,
    required this.language,
    required this.color,
    this.at,
    this.maxLines,
    this.onTapWord,
  });

  final List<SpeechWord> words;
  final SpeechLanguage language;
  final Color color;
  final Duration? at;
  final int? maxLines;
  final ValueChanged<Duration>? onTapWord;

  static const textKey = ValueKey('spoken-text');

  /// The last of [starts] that is not after [at], or -1.
  static int _lastBefore(int length, int at, int Function(int i) start) {
    var from = 0;
    var to = length;
    while (from < to) {
      final middle = (from + to) ~/ 2;
      start(middle) <= at ? from = middle + 1 : to = middle;
    }
    return from - 1;
  }

  void _tap(BuildContext context, List<int> starts, TapUpDetails tap) {
    RenderParagraph? text;
    void find(RenderObject object) =>
        object is RenderParagraph ? text = object : object.visitChildren(find);
    context.findRenderObject()?.visitChildren(find);
    if (text case final text?) {
      final offset = text.getPositionForOffset(tap.localPosition).offset;
      final word = _lastBefore(starts.length, offset, (i) => starts[i]);
      if (word >= 0) {
        onTapWord!(Duration(milliseconds: words[word].startMs));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final (:text, :starts) = placedWords(words);
    final now = switch (at?.inMilliseconds) {
      null => -1,
      final ms => _lastBefore(words.length, ms, (i) => words[i].startMs),
    };
    final style = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: color);
    final end = now < 0 ? 0 : starts[now] + words[now].text.length;
    final spoken = RichText(
      key: textKey,
      textDirection: language.rightToLeft
          ? TextDirection.rtl
          : TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: maxLines,
      overflow: maxLines == null ? TextOverflow.clip : TextOverflow.ellipsis,
      text: TextSpan(
        style: style,
        children: [
          if (now < 0)
            TextSpan(text: text)
          else ...[
            TextSpan(text: text.substring(0, starts[now])),
            TextSpan(
              text: text.substring(starts[now], end),
              style: TextStyle(backgroundColor: color.withValues(alpha: 0.22)),
            ),
            TextSpan(text: text.substring(end)),
          ],
        ],
      ),
    );
    return Semantics(
      label: text,
      container: true,
      excludeSemantics: true,
      child: onTapWord == null
          ? spoken
          : Builder(
              builder: (context) => GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (tap) => _tap(context, starts, tap),
                child: spoken,
              ),
            ),
    );
  }
}
