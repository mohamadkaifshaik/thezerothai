import 'dart:async';
import 'dart:ui' show Locale;

import 'package:dzeroth/core/translation/translation_engine.dart';
import 'package:dzeroth/core/translation/translation_languages.dart';
import 'package:dzeroth/core/translation/translation_service.dart';
import 'package:dzeroth/core/translation/translation_settings.dart';

/// Translates "x" into "en:x", and writes down everything it is asked.
class FakeTranslationEngine implements TranslationEngine {
  FakeTranslationEngine({Iterable<String> here = const []}) : here = {...here};

  @override
  bool supported = true;

  /// The codes of the models on the device.
  final Set<String> here;
  final checked = <String>[];
  final downloaded = <String>[];
  final deleted = <String>[];
  final opened = <FakeTranslator>[];

  /// Set: a download waits for it.
  Completer<void>? downloading;
  bool downloadFails = false;

  /// Set: a translation waits for it.
  Completer<void>? hold;

  /// Texts that cannot be translated.
  final fails = <String>{};

  /// Texts that are translated into nothing.
  final empties = <String>{};

  /// Nothing at all was asked of it.
  bool get untouched => checked.isEmpty && downloaded.isEmpty && opened.isEmpty;

  List<String> get translated => [for (final t in opened) ...t.texts];
  Iterable<FakeTranslator> get open => opened.where((t) => !t.closed);

  @override
  Future<bool> has(TranslationLanguage language) async {
    checked.add(language.code);
    return here.contains(language.code);
  }

  @override
  Future<void> download(TranslationLanguage language) async {
    downloaded.add(language.code);
    await downloading?.future;
    if (downloadFails) {
      throw const TranslationException(TranslationProblem.download);
    }
    here.add(language.code);
  }

  @override
  Future<void> delete(TranslationLanguage language) async {
    deleted.add(language.code);
    here.remove(language.code);
  }

  @override
  Translator openTranslator(TranslationLanguage from, TranslationLanguage to) {
    final translator = FakeTranslator(this, from.code, to.code);
    opened.add(translator);
    return translator;
  }
}

class FakeTranslator implements Translator {
  FakeTranslator(this._engine, this.from, this.to);

  final FakeTranslationEngine _engine;
  final String from;
  final String to;
  final texts = <String>[];
  bool closed = false;

  @override
  Future<String> translate(String text) async {
    if (closed) throw StateError('a closed translator was used');
    texts.add(text);
    // As the plugin: one that is closed meanwhile never answers.
    await _engine.hold?.future;
    if (closed) return Completer<String>().future;
    if (_engine.fails.contains(text)) {
      throw const TranslationException(TranslationProblem.failed);
    }
    return _engine.empties.contains(text) ? ' ' : '$to:$text';
  }

  @override
  Future<void> close() async => closed = true;
}

/// A [TranslationService] over a [FakeTranslationEngine].
class FakeTranslation {
  FakeTranslation({
    Iterable<String> here = const [],
    SpeechMode mode = SpeechMode.sttOnly,
    String target = 'en',
    bool noticed = true,
  }) : engine = FakeTranslationEngine(here: here) {
    settings = TranslationPreferences(
      read: (key) async => stored[key],
      write: (key, value) async => stored[key] = value,
      device: () => const [Locale('en')],
    );
    settings.value = TranslationSettings(
      isTranslationEnabled: mode != SpeechMode.sttOnly,
      showSourceText: mode != SpeechMode.translationOnly,
      targetLanguage: translationLanguageOf(target)!,
      noticeAccepted: noticed,
    );
    dictation = TranslationPreferences(
      key: TranslationPreferences.dictationKey,
      read: (key) async => stored[key],
      write: (key, value) async => stored[key] = value,
      device: () => const [Locale('hi')],
    );
    service = TranslationService(engine, settings, dictation: dictation);
  }

  final stored = <String, String>{};
  final FakeTranslationEngine engine;
  late final TranslationPreferences settings;
  late final TranslationPreferences dictation;
  late final TranslationService service;
}
