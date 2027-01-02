import 'package:flutter/foundation.dart' show listEquals;

import 'speech_engine.dart';

/// A piece of what was said, about a sentence long. The engine's flow is the
/// only one that makes them; who shows or translates them listens
/// (`SpeechFlow.segments`).
///
/// It never changes. What comes later of the same piece, more words or its
/// translation, is a new one with the same [id]. Holds text: no `toString`.
class SpeechSegment {
  SpeechSegment({
    required this.id,
    required List<SpeechWord> words,
    required this.detectedLang,
    required this.isFinal,
    this.translatedText,
  }) : assert(words.isNotEmpty),
       words = List.unmodifiable(words);

  /// The same as long as it is the same piece of the same text.
  final String id;

  /// Its words with their times: a tap plays from there.
  final List<SpeechWord> words;

  /// The `SpeechLanguage.code` it was heard in.
  final String detectedLang;

  /// Whether it is complete. One that is not may still grow, and is never
  /// translated.
  final bool isFinal;

  /// What it says in the person's language, once that is known.
  final String? translatedText;

  late final String sourceText = speechText(words).trim();

  int get startMs => words.first.startMs;
  int get endMs => words.last.endMs;

  /// This one, saying [text] in the other language.
  SpeechSegment withTranslation(String? text) => SpeechSegment(
    id: id,
    words: words,
    detectedLang: detectedLang,
    isFinal: isFinal,
    translatedText: text,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpeechSegment &&
          other.id == id &&
          other.detectedLang == detectedLang &&
          other.isFinal == isFinal &&
          other.translatedText == translatedText &&
          listEquals(other.words, words);

  @override
  int get hashCode =>
      Object.hash(id, detectedLang, isFinal, translatedText, words.length);
}
