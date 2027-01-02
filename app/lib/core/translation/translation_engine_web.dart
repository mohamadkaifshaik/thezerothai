import 'translation_engine.dart';
import 'translation_languages.dart';

/// ML Kit has no translation for the browser.
TranslationEngine createPlatformTranslationEngine() =>
    const NoTranslationEngine();

class NoTranslationEngine implements TranslationEngine {
  const NoTranslationEngine();

  static const _never = TranslationException(TranslationProblem.failed);

  @override
  bool get supported => false;

  @override
  Future<bool> has(TranslationLanguage language) async => false;

  @override
  Future<void> download(TranslationLanguage language) async => throw _never;

  @override
  Future<void> delete(TranslationLanguage language) async {}

  @override
  Translator openTranslator(TranslationLanguage from, TranslationLanguage to) =>
      throw _never;
}
