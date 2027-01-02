import 'translation_engine_web.dart'
    if (dart.library.io) 'translation_engine_io.dart'
    as impl;
import 'translation_languages.dart';

/// Translates text on this device. The text is not sent; what Google is told is
/// in `docs/design/ON_DEVICE_TRANSLATION.md`.
abstract interface class TranslationEngine {
  /// Whether this device can do it at all. Asking loads nothing.
  bool get supported;

  /// Whether the model of [language] is on this device.
  Future<bool> has(TranslationLanguage language);

  /// Gets the model of [language], on any connection. It cannot say how far it
  /// is, and cannot be stopped.
  Future<void> download(TranslationLanguage language);
  Future<void> delete(TranslationLanguage language);

  /// Opens a translator. Both models must be here ([has]): with one missing it
  /// would download it without a word. Close it after use.
  Translator openTranslator(TranslationLanguage from, TranslationLanguage to);
}

/// One pair of languages, with its models in memory from the first text on.
abstract interface class Translator {
  /// Never ends when the translator is closed meanwhile.
  Future<String> translate(String text);

  /// Lets go of the memory. It must not be used again: that would load it once
  /// more, and nobody would close it.
  Future<void> close();
}

/// What a model takes, as Google says it. The real size is not told.
const kTranslationModelBytes = 30000000;

enum TranslationProblem {
  /// A model is not on this device.
  missing,

  /// A model could not be downloaded.
  download,

  /// It did not work.
  failed,
}

/// Says what did not work, and never what was translated or between which
/// languages.
class TranslationException implements Exception {
  const TranslationException(this.problem);
  final TranslationProblem problem;

  @override
  String toString() => 'TranslationException(${problem.name})';
}

/// The engine of this platform.
TranslationEngine createTranslationEngine() =>
    impl.createPlatformTranslationEngine();
