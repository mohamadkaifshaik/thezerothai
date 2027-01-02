import '../../../core/speech/named_language.dart';
import '../../../core/translation/translation_engine.dart';
import '../../../core/translation/translation_settings.dart';
import 'speech_copy.dart';

/// What the app says about the translation of speech, wherever that is.
abstract final class TranslationCopy {
  /// Google asks for these words on the way to a translation.
  static const translate = 'Translate with Google';
  static const translation = 'Translation';

  static const title = 'Translate what is said';
  static const how =
      'This device translates. What is said is not sent to Google.';

  /// Every word of it follows https://developers.google.com/ml-kit/android-data-disclosure.
  /// Raise `kTranslationNotice` when it has to say more.
  static const told =
      'Google does get usage data from its translator: the two languages, how '
      'long the texts are, how well it worked, your phone model, and an ID for '
      'this app on this phone.';
  static const turnOn = 'Turn on';
  static const turnOff = 'Turn off';

  /// For who speaks.
  static const dictate = 'Translate what you dictate';
  static const dictateHow =
      'Speak your language, and the message is written in another one. This '
      'device translates. What is said is not sent to Google.';
  static const asSaid = 'Insert as said';
  static const without = 'Without translation';
  static const ready = 'Downloaded. You can speak now.';
  static const speak = 'Start speaking';

  static String pair(NamedLanguage from, NamedLanguage to) =>
      '${from.name} \u2192 ${to.name}';

  static String speaking(NamedLanguage from, NamedLanguage to) =>
      'Listening in ${from.name}, translating into ${to.name}';
  static const show = 'What to show';
  static const target = 'Translate into';
  static const models = 'Downloaded for translation';

  static const working = 'Translating\u2026';
  static const patience = 'This can take a few minutes.';

  static String mode(SpeechMode mode) => switch (mode) {
    SpeechMode.sttOnly => 'Transcript',
    SpeechMode.dual => 'Both',
    SpeechMode.translationOnly => 'Translation',
  };

  static String unsupported(NamedLanguage language) =>
      "${language.name} can't be translated yet.";

  static String _names(List<NamedLanguage> languages) =>
      [for (final l in languages) l.name].join(' and ');

  static String needs(List<NamedLanguage> languages) =>
      'To translate, download ${_names(languages)} '
      '(about ${SpeechCopy.size(kTranslationModelBytes * languages.length)}).';

  static String downloading(List<NamedLanguage> languages) =>
      'Downloading ${_names(languages)}\u2026 $patience';

  static String failed(TranslationProblem problem) => switch (problem) {
    TranslationProblem.download || TranslationProblem.missing =>
      "Couldn't download it. Check your connection and try again.",
    TranslationProblem.failed => "Couldn't translate all of it. Try again.",
  };

  /// What Google wants to be read somewhere in the app, word for word.
  static const disclaimer =
      'THIS SERVICE MAY CONTAIN TRANSLATIONS POWERED BY GOOGLE. GOOGLE '
      'DISCLAIMS ALL WARRANTIES RELATED TO THE TRANSLATIONS, EXPRESS OR '
      'IMPLIED, INCLUDING ANY WARRANTIES OF ACCURACY, RELIABILITY, AND ANY '
      'IMPLIED WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE '
      'AND NONINFRINGEMENT.';
}
