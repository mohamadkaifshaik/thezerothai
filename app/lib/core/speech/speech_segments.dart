import 'speech_engine.dart';
import 'speech_segment.dart';

/// How long a piece of speech may get, in time and in characters.
typedef SpeechLimits = ({Duration time, int length});

/// A sentence that is read, and translated as a whole. Nobody speaks longer
/// without a pause; the limit is for an engine that sets no full stops.
const SpeechLimits kSentenceLimits = (time: Duration(seconds: 20), length: 300);

/// A line over a video, cut like the server's (`timedCues` in
/// backend/internal/media/captions.go), and also where a sentence ends.
const SpeechLimits kCaptionLimits = (time: Duration(seconds: 5), length: 100);

const _pause = Duration(seconds: 1);
final _sentenceEnd = RegExp(r'[.?!।۔。？！]$');

/// Cuts [words] where a sentence or a paragraph ends, at a pause, and before a
/// piece gets longer than [limits]. The [open] piece at the end may still grow
/// (empty: none). A closed one stays the same whatever is said later.
({List<List<SpeechWord>> closed, List<SpeechWord> open}) cutSpeech(
  Iterable<SpeechWord> words,
  SpeechLimits limits,
) {
  final closed = <List<SpeechWord>>[];
  var piece = <SpeechWord>[];
  void close() {
    if (piece.isNotEmpty) closed.add(piece);
    piece = [];
  }

  for (final word in words) {
    if (word.text.trim().isEmpty) {
      close(); // a paragraph
      continue;
    }
    if (piece.isNotEmpty) {
      final silence = word.startMs - piece.last.endMs;
      final time = word.endMs - piece.first.startMs;
      if (silence > _pause.inMilliseconds ||
          time > limits.time.inMilliseconds ||
          speechText([...piece, word]).runes.length > limits.length) {
        close();
      }
    }
    piece.add(word);
    if (_sentenceEnd.hasMatch(word.text)) close();
  }
  return (closed: closed, open: piece);
}

/// [words], heard in [language], as segments. Their ids count from 0 in this
/// [take] of the text. All are final once it is [done].
List<SpeechSegment> segmentsOf(
  Iterable<SpeechWord> words, {
  required int take,
  required String language,
  required bool done,
  SpeechLimits limits = kSentenceLimits,
}) {
  final (:closed, :open) = cutSpeech(words, limits);
  return [
    for (final (i, piece) in [...closed, if (open.isNotEmpty) open].indexed)
      SpeechSegment(
        id: '$take-$i',
        words: piece,
        detectedLang: language,
        isFinal: done || i < closed.length,
      ),
  ];
}
