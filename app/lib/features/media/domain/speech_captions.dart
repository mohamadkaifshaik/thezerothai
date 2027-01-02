import '../../../core/speech/speech_engine.dart';
import '../../../core/speech/speech_segments.dart';
import 'video_edit.dart';

/// What was said as the captions of a video. [words] were heard in the part of
/// it that begins at [offset]; no caption goes on after [end].
List<VideoCaption> captionsOf(
  List<SpeechWord> words, {
  Duration offset = Duration.zero,
  Duration? end,
}) {
  final captions = <VideoCaption>[];
  final (:closed, :open) = cutSpeech(words, kCaptionLimits);
  for (final line in [...closed, if (open.isNotEmpty) open]) {
    final start = offset + Duration(milliseconds: line.first.startMs);
    var stop = offset + Duration(milliseconds: line.last.endMs);
    if (end != null && start >= end) continue;
    if (end != null && stop > end) stop = end;
    // The engine may give a short word no length.
    if (stop <= start) stop = start + const Duration(milliseconds: 1);
    captions.add((start: start, end: stop, text: speechText(line).trim()));
  }
  return captions;
}
