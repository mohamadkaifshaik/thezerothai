import '../../../core/speech/speech_engine.dart';
import 'video_edit.dart';

// The lines are cut like the server's (`timedCues` in
// backend/internal/media/captions.go), and also where a sentence ends.
const _longestLine = 100;
const _longestTime = Duration(seconds: 5);
const _pause = Duration(seconds: 1);
final _sentenceEnd = RegExp(r'[.?!।۔。？！]$');

/// What was said as the captions of a video. [words] were heard in the part of
/// it that begins at [offset]; no caption goes on after [end].
List<VideoCaption> captionsOf(
  List<SpeechWord> words, {
  Duration offset = Duration.zero,
  Duration? end,
}) {
  final captions = <VideoCaption>[];
  final line = <SpeechWord>[];

  void flush() {
    if (line.isEmpty) return;
    final start = offset + Duration(milliseconds: line.first.startMs);
    var stop = offset + Duration(milliseconds: line.last.endMs);
    if (end != null && stop > end) stop = end;
    // The engine may give a short word no length.
    if (stop <= start) stop = start + const Duration(milliseconds: 1);
    final text = speechText(line).trim();
    line.clear();
    if (text.isEmpty || (end != null && start >= end)) return;
    captions.add((start: start, end: stop, text: text));
  }

  for (final word in words) {
    if (word.text.trim().isEmpty) {
      flush(); // a paragraph
      continue;
    }
    if (line.isNotEmpty) {
      final silence = word.startMs - line.last.endMs;
      final time = word.endMs - line.first.startMs;
      if (silence > _pause.inMilliseconds ||
          time > _longestTime.inMilliseconds ||
          speechText([...line, word]).runes.length > _longestLine) {
        flush();
      }
    }
    line.add(word);
    if (_sentenceEnd.hasMatch(word.text)) flush();
  }
  flush();
  return captions;
}
