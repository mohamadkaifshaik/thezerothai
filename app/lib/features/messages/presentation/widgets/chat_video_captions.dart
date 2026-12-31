import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../../../../core/speech/speech_flow.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/speech/speech_copy.dart';
import '../../../../shared/widgets/speech/speech_flow_view.dart';
import '../../../../shared/widgets/speech/speech_language_sheet.dart';
import '../../../media/domain/speech_captions.dart';
import '../../../media/domain/video_edit.dart' show VideoCaption;
import '../../domain/chat_transcripts.dart';
import '../../domain/chat_videos.dart';

/// The captions over a video message while it plays, from what was written down
/// of it before or written down now. Taken off the screen, it stops the work.
class ChatVideoCaptions extends StatefulWidget {
  const ChatVideoCaptions({
    super.key,
    required this.transcripts,
    required this.video,
    required this.source,
    required this.player,
    required this.onOff,
  });

  final ChatTranscripts transcripts;
  final ChatVideoReader video;

  /// Where [player] has the video from. The sound is read from there as well, a
  /// part at a time, so that the video is never in memory.
  final String source;
  final VideoPlayerController player;

  /// The person decided against it.
  final VoidCallback onOff;

  @override
  State<ChatVideoCaptions> createState() => _ChatVideoCaptionsState();
}

class _ChatVideoCaptionsState extends State<ChatVideoCaptions> {
  late final SpeechFlow _flow = widget.transcripts.ofVideo(
    widget.video.scope,
    widget.video.messageId,
    widget.source,
    widget.player.value.duration,
  );

  /// The lines of the last [SpeechDone].
  List<VideoCaption> _lines = const [];

  @override
  void initState() {
    super.initState();
    _flow.addListener(_moved);
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_begin()));
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  Future<void> _begin() async {
    final kept = await widget.transcripts.kept(
      widget.video.scope,
      widget.video.messageId,
    );
    if (!mounted) return;
    if (kept != null) return _flow.show(kept.language, kept.words);
    await startSpeech(
      context,
      widget.transcripts.speech,
      _flow,
      onMobileData: readOnMobileData(context),
    );
    if (mounted && _flow.value is SpeechIdle) widget.onOff();
  }

  void _moved() {
    switch (_flow.value) {
      case SpeechDone(:final words):
        _lines = captionsOf(words);
      case SpeechIdle():
        widget.onOff();
      default:
    }
  }

  Future<void> _change(SpeechDone done) async {
    final spoken = await widget.transcripts.speech.spoken.read();
    if (!mounted) return;
    final language = await showSpeechLanguageSheet(
      context,
      first: spoken,
      selected: done.language,
    );
    if (language != null && language != done.language) {
      await _flow.start(language);
    }
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _flow,
    builder: (context, state, _) => switch (state) {
      SpeechIdle() || SpeechGone() => const SizedBox.shrink(),
      SpeechDone() => ValueListenableBuilder(
        valueListenable: widget.player,
        builder: (context, now, _) => _playing(context, state, now),
      ),
      _ => _patch(
        SpeechFlowView(
          flow: _flow,
          speech: widget.transcripts.speech,
          color: AppColors.onPhotoBackground,
          onMobileData: watchOnMobileData(context),
          done: (_, _) => const SizedBox.shrink(),
        ),
      ),
    },
  );

  Widget _playing(BuildContext context, SpeechDone done, VideoPlayerValue now) {
    final style = Theme.of(context).textTheme.titleMedium
        ?.copyWith(color: AppColors.onPhotoBackground);
    String? line;
    for (final caption in _lines) {
      if (caption.start <= now.position && now.position < caption.end) {
        line = caption.text;
      }
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (line != null)
          _patch(
            Text(
              line,
              style: style,
              textAlign: TextAlign.center,
              textDirection: done.language.rightToLeft
                  ? TextDirection.rtl
                  : TextDirection.ltr,
            ),
          ),
        if (!now.isPlaying)
          _patch(
            Wrap(
              spacing: AppSpacing.md,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  done.language.name,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppColors.onPhotoBackground),
                ),
                SpeechAction(
                  label: SpeechCopy.change,
                  color: AppColors.onPhotoBackground,
                  onTap: () => unawaited(_change(done)),
                ),
              ],
            ),
          ),
      ],
    );
  }

  /// Dark enough to read on any picture.
  static Widget _patch(Widget child) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      0,
      AppSpacing.md,
      AppSpacing.sm,
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.photoBackground.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.smd,
          vertical: AppSpacing.xs,
        ),
        child: child,
      ),
    ),
  );
}
