import 'dart:io';

import 'package:google_mlkit_translation/google_mlkit_translation.dart';

import 'translation_engine.dart';
import 'translation_languages.dart';

/// Android has it. ML Kit knows iOS as well, but nothing writes speech down
/// there.
TranslationEngine createPlatformTranslationEngine() =>
    MlKitTranslationEngine(supported: Platform.isAndroid);

/// Google ML Kit's on-device translation. The only file that knows it.
class MlKitTranslationEngine implements TranslationEngine {
  MlKitTranslationEngine({this.supported = true});

  @override
  final bool supported;

  late final _models = OnDeviceTranslatorModelManager();

  @override
  Future<bool> has(TranslationLanguage language) => _or(
    TranslationProblem.failed,
    () => _models.isModelDownloaded(language.code),
  );

  @override
  Future<void> download(TranslationLanguage language) =>
      _or(TranslationProblem.download, () async {
        // The person said yes to the size. Waiting for Wi-Fi, which is what the
        // plugin does unless told otherwise, could take for ever.
        final done = await _models.downloadModel(
          language.code,
          isWifiRequired: false,
        );
        if (!done) {
          throw const TranslationException(TranslationProblem.download);
        }
      });

  @override
  Future<void> delete(TranslationLanguage language) =>
      _or(TranslationProblem.failed, () => _models.deleteModel(language.code));

  @override
  Translator openTranslator(TranslationLanguage from, TranslationLanguage to) =>
      _MlKitTranslator(
        OnDeviceTranslator(
          sourceLanguage: _ofMlKit(from),
          targetLanguage: _ofMlKit(to),
        ),
      );

  static TranslateLanguage _ofMlKit(TranslationLanguage language) =>
      BCP47Code.fromRawValue(language.code)!;
}

class _MlKitTranslator implements Translator {
  _MlKitTranslator(this._translator);

  final OnDeviceTranslator _translator;

  @override
  Future<String> translate(String text) =>
      _or(TranslationProblem.failed, () => _translator.translateText(text));

  @override
  Future<void> close() => _or(TranslationProblem.failed, _translator.close);
}

/// [work], or [problem] in the place of its error, which may hold the text.
Future<T> _or<T>(TranslationProblem problem, Future<T> Function() work) async {
  try {
    return await work();
  } on Object {
    throw TranslationException(problem);
  }
}
