import 'speech_languages.dart';

/// One answer of the language detector: its code and how sure it is, 0 to 1.
typedef SpeechGuess = ({String detectorCode, double confidence});

/// How sure the detector must be to be believed without asking.
///
/// Measured on 386 clips of 13 languages: at 0.8 it was right 99 times in 100,
/// but only for about half of the clips. Below, it takes Punjabi and Odia for
/// their neighbours more often than not, and a wrong pack is a download of
/// 38 MB.
const double kSureOfLanguage = 0.8;

/// What to do about the language of a recording.
sealed class SpeechChoice {
  const SpeechChoice();
}

/// Write it in [language].
class UseLanguage extends SpeechChoice {
  const UseLanguage(this.language);
  final SpeechLanguage language;
}

/// Nobody knows: the person says it. [suggestions]: at most four, the likely
/// ones first.
class AskLanguage extends SpeechChoice {
  const AskLanguage(this.suggestions);
  final List<SpeechLanguage> suggestions;
}

/// It is [name], which no pack writes.
class LanguageUnsupported extends SpeechChoice {
  const LanguageUnsupported(this.name);
  final String name;
}

/// Chooses from the [guesses] of the detector (best first), the language the
/// person last chose in this chat, and the languages they said they hear.
SpeechChoice chooseSpeechLanguage({
  required List<SpeechGuess> guesses,
  required SpeechLanguage? chatLanguage,
  required List<SpeechLanguage> spoken,
}) {
  SpeechLanguage? written(String detectorCode) {
    bool speaks(SpeechLanguage l) => l.detectorCode == detectorCode;
    return spoken.where(speaks).firstOrNull ??
        kSpeechLanguages.where(speaks).firstOrNull;
  }

  final best = guesses.firstOrNull;
  if (best != null && best.confidence >= kSureOfLanguage) {
    final language = written(best.detectorCode);
    if (language != null) return UseLanguage(language);
    final name = kUnsupportedSpeech[best.detectorCode];
    if (name != null) return LanguageUnsupported(name);
  }
  if (chatLanguage != null) return UseLanguage(chatLanguage);
  if (spoken.length == 1 && _plausible(spoken.single, guesses)) {
    return UseLanguage(spoken.single);
  }
  return AskLanguage(
    {
      ...spoken,
      for (final guess in guesses) ?written(guess.detectorCode),
    }.take(4).toList(),
  );
}

/// Whether the detector does not speak against [language]. It takes Punjabi for
/// Hindi half of the time, but still thinks of Punjabi then. A phone that is only
/// set to English gets messages in Punjabi too, and English is not among those
/// guesses.
bool _plausible(SpeechLanguage language, List<SpeechGuess> guesses) =>
    guesses.isEmpty ||
    guesses.any(
      (g) => g.detectorCode == language.detectorCode && g.confidence >= 0.1,
    );
