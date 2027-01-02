import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import 'translation_engine.dart';
import 'translation_languages.dart';
import 'translation_settings.dart';

/// Where the model of a language is.
enum TranslationModel { absent, downloading, ready, failed }

/// Translates for the whole app: one text at a time, with one translator open.
///
/// While translation is off it asks the engine nothing. The translator is
/// closed at once when it is turned off or nobody is left who shows a text, and
/// after a while without work. It never downloads a model by itself.
class TranslationService {
  TranslationService(this._engine, this.settings, {required this.dictation}) {
    for (final one in [settings, dictation]) {
      one.addListener(() {
        // For both: who still needs it opens another one.
        if (!one.value.isTranslationEnabled) unawaited(close());
      });
    }
  }

  final TranslationEngine _engine;

  /// How the person wants to read what others say.
  final TranslationPreferences settings;

  /// What becomes of what the person dictates.
  final TranslationPreferences dictation;

  bool get _on =>
      settings.value.isTranslationEnabled ||
      dictation.value.isTranslationEnabled;

  /// The person read what Google is told, at either of the two places.
  bool get noticeAccepted =>
      settings.value.noticeAccepted || dictation.value.noticeAccepted;

  /// How long it keeps the models in memory without work, like the speech
  /// engine.
  static const _idle = Duration(minutes: 2);

  /// How long one text may take. The plugin does not answer every failure.
  static const _patience = Duration(seconds: 30);

  /// How long a download may take. Without a connection it waits for one, and
  /// says nothing.
  static const _downloadPatience = Duration(minutes: 10);

  bool get supported => _engine.supported;

  final _models = ValueNotifier<Map<String, TranslationModel>>(const {});

  /// The state of every model that was looked at or asked for, by code.
  ValueListenable<Map<String, TranslationModel>> get models => _models;

  void _tell(TranslationLanguage language, TranslationModel state) {
    if (_models.value[language.code] == state) return;
    _models.value = {..._models.value, language.code: state};
  }

  /// Which of the two models are not on this device.
  Future<List<TranslationLanguage>> missing(
    TranslationLanguage from,
    TranslationLanguage to,
  ) async {
    final out = <TranslationLanguage>[];
    for (final language in {from, to}) {
      final here = await _engine.has(language);
      if (!here) out.add(language);
      if (_downloads.containsKey(language.code)) continue;
      _tell(language, here ? TranslationModel.ready : TranslationModel.absent);
    }
    return out;
  }

  final _downloads = <String, Future<void>>{};

  /// Gets the models of [languages], because the person said so. Joins a
  /// download that already runs. Once started it goes on, whoever watches.
  Future<void> download(Iterable<TranslationLanguage> languages) =>
      Future.wait([
        for (final language in languages)
          _downloads[language.code] ??= _download(language),
      ]);

  Future<void> _download(TranslationLanguage language) async {
    _tell(language, TranslationModel.downloading);
    try {
      await _engine
          .download(language)
          .timeout(
            _downloadPatience,
            onTimeout: () =>
                throw const TranslationException(TranslationProblem.download),
          );
      _tell(language, TranslationModel.ready);
    } on Object {
      _tell(language, TranslationModel.failed);
      rethrow;
    } finally {
      unawaited(_downloads.remove(language.code));
    }
  }

  /// The models on this device that can be deleted: English is a part of ML Kit
  /// itself. None for somebody who never turned translation on, without asking.
  Future<List<TranslationLanguage>> stored() async {
    if (!supported || !noticeAccepted) return const [];
    return [
      for (final language in kTranslationLanguages)
        if (language.code != 'en' && await _engine.has(language)) language,
    ];
  }

  Future<void> delete(TranslationLanguage language) async {
    // It may have the file open.
    await close();
    await _engine.delete(language);
    _tell(language, TranslationModel.absent);
  }

  int _users = 0;

  /// Somebody shows a text that may be translated, until they [leave].
  void enter() => _users++;

  /// With the last one the translator is closed at once.
  void leave() {
    if (--_users == 0) unawaited(close());
  }

  final _jobs = Queue<_Job>();
  bool _working = false;

  /// Counts the times it was closed: an answer to an older one is late.
  int _run = 0;
  Completer<void> _closing = Completer();
  Timer? _rest;

  Translator? _translator;
  (TranslationLanguage, TranslationLanguage)? _pair;

  /// [text] in the language [to], or null when it is no longer wanted:
  /// translation was turned off, or [wanted] says no when its turn comes. Fails
  /// with a [TranslationException].
  Future<String?> translate(
    String text, {
    required TranslationLanguage from,
    required TranslationLanguage to,
    required bool Function() wanted,
  }) {
    if (!supported || !_on) return Future.value();
    final job = _Job(text, from, to, wanted);
    _jobs.add(job);
    unawaited(_work());
    return job.answer.future;
  }

  Future<void> _work() async {
    if (_working) return;
    _working = true;
    _rest?.cancel();
    while (_jobs.isNotEmpty) {
      await _do(_jobs.removeFirst());
    }
    _working = false;
    if (_translator != null) _rest = Timer(_idle, () => unawaited(close()));
  }

  Future<void> _do(_Job job) async {
    if (!job.wanted()) return job.answer.complete();
    final run = _run;
    final late = Completer<String?>();
    final patience = Timer(_patience, () {
      _letGo();
      late.completeError(const TranslationException(TranslationProblem.failed));
    });
    try {
      final text = await Future.any([
        _answer(job, run),
        _closing.future.then((_) => null),
        late.future,
      ]);
      job.answer.complete(run == _run ? text : null);
    } on Object catch (e) {
      if (run != _run) return job.answer.complete();
      job.answer.completeError(
        e is TranslationException
            ? e
            : const TranslationException(TranslationProblem.failed),
      );
    } finally {
      patience.cancel();
    }
  }

  Future<String?> _answer(_Job job, int run) async {
    if (_pair != (job.from, job.to)) {
      _letGo();
      if ((await missing(job.from, job.to)).isNotEmpty) {
        throw const TranslationException(TranslationProblem.missing);
      }
      if (run != _run) return null;
      _translator = _engine.openTranslator(job.from, job.to);
      _pair = (job.from, job.to);
    }
    return _translator!.translate(job.text);
  }

  void _letGo() {
    final translator = _translator;
    _translator = null;
    _pair = null;
    translator?.close().ignore();
  }

  /// Closes the translator now and answers all who wait with null. The next
  /// text opens a new one.
  Future<void> close() async {
    _run++;
    _rest?.cancel();
    _letGo();
    for (final job in _jobs) {
      job.answer.complete();
    }
    _jobs.clear();
    _closing.complete();
    _closing = Completer();
  }
}

class _Job {
  _Job(this.text, this.from, this.to, this.wanted);

  final String text;
  final TranslationLanguage from;
  final TranslationLanguage to;
  final bool Function() wanted;
  final answer = Completer<String?>();
}
