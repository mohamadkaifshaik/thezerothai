import 'dart:async';

import 'package:flutter/foundation.dart';

import '../speech/named_language.dart';
import '../speech/speech_flow.dart';
import '../speech/speech_languages.dart';
import '../speech/speech_segment.dart';
import '../speech/speech_source.dart';
import 'translation_engine.dart';
import 'translation_languages.dart';
import 'translation_service.dart';
import 'translation_settings.dart';

/// Where the translation of one recording is.
sealed class TranslationStage {
  const TranslationStage();
}

/// There is none: translation is off, nothing was said yet, or it was said in
/// the person's own language.
class TranslationOff extends TranslationStage {
  const TranslationOff();
}

/// The final segments are translated one after the other, or all are.
class TranslationRunning extends TranslationStage {
  const TranslationRunning();
}

/// It was said in [language], which cannot be translated.
class TranslationUnsupported extends TranslationStage {
  const TranslationUnsupported(this.language);
  final NamedLanguage language;
}

/// The models of [languages] are not on this device. The person decides.
class TranslationNeedsModels extends TranslationStage {
  const TranslationNeedsModels(this.languages);
  final List<TranslationLanguage> languages;
}

class TranslationDownloading extends TranslationStage {
  const TranslationDownloading(this.languages);
  final List<TranslationLanguage> languages;
}

class TranslationFailed extends TranslationStage {
  const TranslationFailed(this.problem);
  final TranslationProblem problem;
}

/// What a screen shows of a recording: its [segments] in order, each with its
/// translation once there is one. Holds text: no `toString`.
class SpeechView {
  const SpeechView({
    required this.segments,
    required this.mode,
    required this.target,
    required this.stage,
  });

  final List<SpeechSegment> segments;
  final SpeechMode mode;
  final TranslationLanguage target;
  final TranslationStage stage;
}

/// Keeps the translations of one text.
abstract interface class TranslationCache {
  /// A text for each segment, or null.
  Future<List<String>?> read(TranslationLanguage target);

  /// Keeps [texts], one for each segment of [of].
  Future<void> keep(
    SpeechDone of,
    TranslationLanguage target,
    List<String> texts,
  );
}

/// Brings what is said and its translation together for the screen.
///
/// The [SpeechSource] is the only one that makes segments. This listens to them
/// twice over: each one shows at once, and each final one is also translated
/// and then takes its own place again, found by its id. A flow nobody looks at
/// in this way works as ever.
///
/// Speech to text only asks neither the cache nor ML Kit for anything.
class SpeechPipeline extends ValueNotifier<SpeechView> {
  SpeechPipeline(
    this._source, {
    required this.service,
    TranslationCache? cache,
    TranslationPreferences? settings,
  }) : _cache = cache,
       _preferences = settings ?? service.settings,
       _settings = (settings ?? service.settings).value,
       super(
         SpeechView(
           segments: const [],
           mode: (settings ?? service.settings).value.mode,
           target: (settings ?? service.settings).value.targetLanguage,
           stage: const TranslationOff(),
         ),
       ) {
    _take = _source.take;
    _hearing = _source.segments.listen(_heard);
    _source.addListener(_moved);
    _preferences.addListener(_chosen);
    service.models.addListener(_modelsMoved);
    service.enter();
    unawaited(_preferences.load());
  }

  final SpeechSource _source;
  final TranslationService service;

  /// Null for a text that is kept nowhere.
  final TranslationCache? _cache;
  final TranslationPreferences _preferences;
  late final StreamSubscription<SpeechSegment> _hearing;
  TranslationSettings _settings;

  /// The text of the source this is about (`SpeechSource.take`).
  late int _take;

  /// By id, in the order they were said.
  final _segments = <String, SpeechSegment>{};

  /// The translations, by the id of their segment.
  final _texts = <String, String>{};

  /// The ids that were given to the service. One that failed stays among them
  /// until the person tries again.
  final _asked = <String>{};
  final _failed = <String>{};

  TranslationStage _stage = const TranslationOff();

  /// Counts the translations begun: another text, another language, or off.
  /// What belongs to an older one says nothing more.
  int _run = 0;

  /// Whether [_begin] is at work, or done for this [_run].
  bool _begun = false;

  /// Both models are here: every final segment can go to the service.
  bool _ready = false;

  /// The cache has all of it.
  bool _kept = false;
  bool _closed = false;

  void _heard(SpeechSegment segment) {
    if (_take != _source.take) _forget();
    // One of a text that is over, still on its way.
    if (!segment.id.startsWith('$_take-')) return;
    _segments[segment.id] = segment;
    _translate();
    _show();
  }

  void _moved() {
    if (_take != _source.take) _forget();
    // Of somebody who still speaks, the engine may take words back.
    final said = {for (final segment in _source.said) segment.id};
    _segments.removeWhere((id, _) => !said.contains(id));
    _keep();
    _show();
  }

  void _chosen() {
    final before = _settings;
    final now = _settings = _preferences.value;
    if (before.isTranslationEnabled != now.isTranslationEnabled ||
        before.targetLanguage != now.targetLanguage) {
      _restart();
      _translate();
    }
    _show();
  }

  void _forget() {
    _take = _source.take;
    _segments.clear();
    _restart();
  }

  void _restart() {
    _run++;
    _texts.clear();
    _asked.clear();
    _failed.clear();
    _begun = _ready = _kept = false;
    _missing = const [];
    _stage = const TranslationOff();
  }

  void _show() {
    if (_closed) return;
    value = SpeechView(
      segments: [
        for (final MapEntry(key: id, value: segment) in _segments.entries)
          switch (_texts[id]) {
            final text? => segment.withTranslation(text),
            null => segment,
          },
      ],
      mode: _settings.mode,
      target: _settings.targetLanguage,
      stage: _stage,
    );
  }

  void _say(TranslationStage stage) {
    _stage = stage;
    _show();
  }

  /// Translates what is final and not translated yet.
  void _translate() {
    final heard = _segments.values.firstOrNull?.detectedLang;
    if (!service.supported || !_settings.isTranslationEnabled) return;
    if (heard == null) return;
    final from = translationLanguageOf(heard);
    final to = _settings.targetLanguage;
    if (from == null) {
      _stage = TranslationUnsupported(speechLanguageOf(heard)!);
    } else if (from == to) {
      _stage = const TranslationOff();
    } else if (_ready) {
      for (final segment in _segments.values) {
        if (segment.isFinal &&
            !_texts.containsKey(segment.id) &&
            _asked.add(segment.id)) {
          unawaited(_one(segment, from, to));
        }
      }
    } else if (!_begun) {
      _begun = true;
      _stage = const TranslationRunning();
      unawaited(_begin(from, to));
    }
  }

  /// What was kept, or else the models.
  Future<void> _begin(TranslationLanguage from, TranslationLanguage to) async {
    final run = _run;
    try {
      // Only a text that is complete can have been kept.
      if (_cache case final cache? when _source.done != null) {
        final kept = await cache.read(to);
        if (_closed || run != _run) return;
        final said = _source.said;
        if (kept != null && kept.length == said.length) {
          for (final (i, segment) in said.indexed) {
            _texts[segment.id] = kept[i];
          }
          _ready = _kept = true;
          return _say(const TranslationRunning());
        }
      }
      final missing = await service.missing(from, to);
      if (_closed || run != _run) return;
      if (missing.isNotEmpty) return _wait(missing);
    } on Object {
      if (!_closed && run == _run) {
        _say(const TranslationFailed(TranslationProblem.failed));
      }
      return;
    }
    _ready = true;
    _say(const TranslationRunning());
    _translate();
  }

  Future<void> _one(
    SpeechSegment segment,
    TranslationLanguage from,
    TranslationLanguage to,
  ) async {
    final run = _run;
    bool wanted() => !_closed && run == _run;
    try {
      final text = await service.translate(
        segment.sourceText,
        from: from,
        to: to,
        wanted: wanted,
      );
      if (!wanted()) return;
      // The translator was closed for somebody else, to delete a model.
      if (text == null) return _again(segment.id);
      // It has no words for a sigh or a number of its own.
      _texts[segment.id] = text.trim().isEmpty ? segment.sourceText : text;
      _keep();
      _show();
    } on TranslationException catch (e) {
      if (!wanted()) return;
      if (e.problem == TranslationProblem.missing) return _again(segment.id);
      _failed.add(segment.id);
      _say(TranslationFailed(e.problem));
    }
  }

  /// Looks at the models once more before [id] is asked for again.
  void _again(String id) {
    _asked.remove(id);
    if (_ready) _ready = _begun = false;
    _translate();
  }

  void _keep() {
    final done = _source.done;
    if (_kept || done == null || !_ready) return;
    final texts = [for (final segment in _source.said) ?_texts[segment.id]];
    if (texts.isEmpty || texts.length != _source.said.length) return;
    _kept = true;
    unawaited(_cache?.keep(done, _settings.targetLanguage, texts));
  }

  void _wait(List<TranslationLanguage> missing) {
    final states = [
      for (final language in missing) service.models.value[language.code],
    ];
    _missing = missing;
    _say(switch (states) {
      _ when states.contains(TranslationModel.downloading) =>
        TranslationDownloading(missing),
      _ when states.contains(TranslationModel.failed) =>
        const TranslationFailed(TranslationProblem.download),
      _ => TranslationNeedsModels(missing),
    });
  }

  /// What is waited for, or empty.
  List<TranslationLanguage> _missing = const [];

  void _modelsMoved() {
    final missing = _missing;
    if (missing.isEmpty || _ready) return;
    final models = service.models.value;
    if (missing.any((l) => models[l.code] != TranslationModel.ready)) {
      return _wait(missing);
    }
    _missing = const [];
    _begun = false;
    _translate();
  }

  /// The person wants the models that are missing.
  Future<void> download() async {
    try {
      await service.download(_missing);
    } on TranslationException {
      // The state of the model says it.
    }
  }

  /// Once more, what did not work.
  Future<void> retry() async {
    if (_missing.isNotEmpty) return download();
    _asked.removeAll(_failed);
    _failed.clear();
    _begun = _ready;
    _say(const TranslationRunning());
    _translate();
  }

  /// The person takes what could not be translated as it was said: what failed,
  /// or all that is final while there is no model.
  void takeAsSaid() {
    final ids = _failed.isNotEmpty
        ? {..._failed}
        : {
            for (final segment in _segments.values)
              if (segment.isFinal && !_texts.containsKey(segment.id))
                segment.id,
          };
    for (final id in ids) {
      if (_segments[id] case final segment?) _texts[id] = segment.sourceText;
    }
    if (_failed.isNotEmpty) _stage = const TranslationRunning();
    _failed.clear();
    _show();
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(_hearing.cancel());
    _source.removeListener(_moved);
    _preferences.removeListener(_chosen);
    service.models.removeListener(_modelsMoved);
    service.leave();
    super.dispose();
  }
}
