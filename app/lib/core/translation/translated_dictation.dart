import 'dart:async';

import 'package:flutter/foundation.dart';

import '../speech/field_dictation.dart';
import '../speech/speech_engine.dart';
import '../speech/speech_flow.dart';
import '../speech/speech_languages.dart';
import '../speech/speech_segment.dart';
import '../speech/speech_segments.dart';
import '../speech/speech_source.dart';
import '../speech/spoken_text.dart';
import 'speech_pipeline.dart';
import 'translation_service.dart';

/// Speaking one language into a text field that gets another one.
///
/// A sentence goes in when it is over and translated, where the cursor is then;
/// until that it is [waiting], for the pill beside the field. So nothing that
/// was written changes again, and the person can type between two sentences.
/// They go in as they were said: one that fails holds back those after it, and
/// the person decides. Sending or clearing the field ends it.
///
/// Both models must be here before it starts.
class TranslatedDictation extends FieldDictation {
  TranslatedDictation(
    super.speech, {
    required super.field,
    required this.translation,
    super.onChanged,
  });

  final TranslationService translation;

  /// The engine has no open word any more: how long until the sentence is taken
  /// for finished, also without a full stop. It waited for silence itself.
  static const _pause = Duration(milliseconds: 600);

  /// Nothing goes in so soon after a keystroke: the next one may come.
  static const _hands = Duration(milliseconds: 700);

  _Heard? _heard;
  SpeechPipeline? _pipeline;

  /// How many segments are in the field.
  int _written = 0;

  /// The microphone is off, and something is still [waiting].
  bool _finishing = false;

  /// Waits until all that was said is in the field. False when it ended in
  /// another way: what the person wanted before that is over as well.
  Future<bool> get finished => _done?.future ?? Future.value(true);
  Completer<bool>? _done;

  Timer? _sentence;
  Timer? _typing;
  String _text = '';
  bool _mine = false;

  @override
  bool get open => super.open || _finishing;

  /// What [waiting] shows with: where the translation is.
  SpeechView? get view => _pipeline?.value;

  SpeechPipeline? get pipeline => _pipeline;

  /// What was said and is not in the field yet.
  List<SpeechSegment> get waiting =>
      _pipeline?.value.segments.skip(_written).toList() ?? const [];

  Future<void> retry() async => _pipeline?.retry();

  /// The person takes what could not be translated as it was said.
  void takeAsSaid() => _pipeline?.takeAsSaid();

  @override
  void begin(SpeechLanguage language) {
    _done = Completer();
    final heard = _heard = _Heard(language);
    _written = 0;
    _text = field.text;
    _pipeline = SpeechPipeline(
      heard,
      service: translation,
      settings: translation.dictation,
    )..addListener(_write);
  }

  @override
  void heard(SpeechLive now) {
    if (now.finished.isEmpty && now.open.isEmpty && !_heard!.hasWord) return;
    final any = now.finished.isNotEmpty || now.open.isNotEmpty;
    _heard!.hear(now);
    if (any) {
      rest();
      _sentence?.cancel();
      _sentence = null;
    }
    if (now.open.isEmpty && _heard!.hasWord) {
      _sentence ??= Timer(_pause, () {
        _sentence = null;
        _heard?.close();
      });
    }
  }

  @override
  void over() => _finish(null);

  @override
  void failed() => _finish(DictationProblem.failed);

  void _finish(DictationProblem? problem) {
    final pipeline = _pipeline;
    super.cancel();
    _sentence?.cancel();
    _sentence = null;
    _finishing = pipeline != null;
    _heard?.close();
    tell(problem);
    _write();
  }

  /// Takes every sentence that is ready into the field, in order.
  void _write() {
    final heard = _heard;
    final pipeline = _pipeline;
    if (heard == null || pipeline == null) return;
    // Who hears of a sentence may end it all.
    while (_pipeline == pipeline && !(_typing?.isActive ?? false)) {
      final view = pipeline.value;
      if (_written >= view.segments.length) break;
      final segment = view.segments[_written];
      if (!segment.isFinal) break;
      // Turned off meanwhile: it is what was said that is wanted.
      final plain =
          view.stage is TranslationOff || view.stage is TranslationUnsupported;
      final text =
          segment.translatedText ?? (plain ? segment.sourceText : null);
      if (text == null) break;
      _written++;
      _mine = true;
      field.value = withSpoken(field.value, text);
      _mine = false;
      _text = field.text;
      onChanged?.call(_text);
    }
    if (_pipeline != pipeline) return;
    if (_finishing && _written >= heard.said.length) {
      _done?.complete(true);
      _done = null;
      return end(problem);
    }
    tell(problem);
  }

  @override
  void typed() {
    if (_mine || !open || field.text == _text) return;
    final cleared = field.text.isEmpty;
    _text = field.text;
    if (cleared) return end(null);
    _typing?.cancel();
    _typing = Timer(_hands, _write);
  }

  @override
  void cancel() {
    super.cancel();
    _finishing = false;
    _sentence?.cancel();
    _sentence = null;
    _typing?.cancel();
    final heard = _heard;
    final pipeline = _pipeline;
    _heard = null;
    _pipeline = null;
    _done?.complete(false);
    _done = null;
    if (pipeline == null) return;
    pipeline.removeListener(_write);
    // Not from inside its own notification.
    scheduleMicrotask(() {
      pipeline.dispose();
      heard!.dispose();
    });
  }
}

/// What the microphone hears, as segments. The last one is open until its
/// sentence, or the speech, is over.
class _Heard extends ChangeNotifier implements SpeechSource {
  _Heard(this._language);

  final SpeechLanguage _language;
  final _feed = SegmentFeed();
  final _sentences = <List<SpeechWord>>[];

  /// Of the sentence that is still said: the words that stay, and the text that
  /// may still change.
  List<SpeechWord> _words = [];
  String _open = '';

  bool get hasWord => _words.isNotEmpty || _open.isNotEmpty;

  void hear(SpeechLive now) {
    _open = now.open.trim();
    final (:closed, :open) = cutSpeech([
      ..._words,
      ...now.finished,
    ], kSentenceLimits);
    _sentences.addAll(closed);
    _words = open;
    _tell();
  }

  /// The sentence is over.
  void close() {
    if (_words.isNotEmpty) _sentences.add(_words);
    _words = [];
    _open = '';
    _tell();
  }

  void _tell() {
    final end = _words.lastOrNull?.endMs ?? _sentences.lastOrNull?.last.endMs;
    final said = [
      ..._sentences,
      if (hasWord)
        [
          ..._words,
          if (_open.isNotEmpty)
            (text: _open, startMs: end ?? 0, endMs: end ?? 0, join: false),
        ],
    ];
    _feed.tell([
      for (final (i, words) in said.indexed)
        SpeechSegment(
          id: '$take-$i',
          words: words,
          detectedLang: _language.code,
          isFinal: i < _sentences.length,
        ),
    ]);
    notifyListeners();
  }

  @override
  int get take => _feed.take;

  @override
  List<SpeechSegment> get said => _feed.said;

  @override
  Stream<SpeechSegment> get segments => _feed.segments;

  @override
  SpeechDone? get done => null;

  @override
  void dispose() {
    _feed.close();
    super.dispose();
  }
}
