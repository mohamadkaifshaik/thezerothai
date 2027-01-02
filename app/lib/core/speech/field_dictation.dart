import 'dart:async';

import 'package:flutter/widgets.dart';

import 'mic_samples.dart';
import 'speech_engine.dart';
import 'speech_languages.dart';
import 'speech_service.dart';

enum DictationProblem { denied, unavailable, failed }

/// Speaking into a text field: the microphone, and when it goes off. What is
/// heard becomes text in a subclass: `Dictation` types it, and
/// `TranslatedDictation` what it means in another language.
///
/// The microphone is also off in the background, and after half a minute in
/// which nothing was said.
abstract class FieldDictation extends ChangeNotifier
    with WidgetsBindingObserver {
  FieldDictation(this._speech, {required this.field, this.onChanged}) {
    field.addListener(typed);
    WidgetsBinding.instance.addObserver(this);
  }

  final SpeechService _speech;

  @protected
  final TextEditingController field;

  /// The field's own does not fire for text that is not typed.
  final ValueChanged<String>? onChanged;

  static const _silence = Duration(seconds: 30);

  /// Counts what was begun: what belongs to an older number says nothing more.
  int _run = 0;
  bool _closed = false;

  StreamSubscription<SpeechLive>? _hearing;
  Timer? _rest;

  SpeechLanguage? _listening;

  /// The language it listens for, or null while the microphone is off.
  SpeechLanguage? get listening => _listening;

  /// Whether something of it may still go into the field.
  bool get open => _listening != null;

  DictationProblem? _problem;

  /// Why it did not work, until the next try.
  DictationProblem? get problem => _problem;

  Future<void> start(SpeechLanguage language) async {
    cancel();
    final run = ++_run;
    _problem = null;
    final (answer, sound) = await _speech.mic.start();
    if (_closed || run != _run) return _speech.mic.stop();
    switch (answer) {
      case MicStart.denied:
        return end(DictationProblem.denied);
      case MicStart.unavailable:
        return end(DictationProblem.unavailable);
      case MicStart.listening:
        break;
    }
    begin(language);
    _listening = language;
    rest();
    _hearing = _speech.engine
        .follow(sound, language)
        .listen(heard, onError: (Object _) => failed(), onDone: over);
    notifyListeners();
  }

  /// Ends it; what was said last still comes.
  Future<void> stop() async {
    _rest?.cancel();
    await _speech.mic.stop();
  }

  /// The microphone is on for a new text.
  @protected
  void begin(SpeechLanguage language);

  @protected
  void heard(SpeechLive now);

  /// The last words were [heard].
  @protected
  void over();

  /// The engine could not go on.
  @protected
  void failed() => end(DictationProblem.failed);

  /// The field has changed, by whoever did it.
  @protected
  void typed();

  /// It stops when nothing is said for [after] from now on.
  @protected
  void rest([Duration after = _silence]) {
    _rest?.cancel();
    _rest = Timer(after, stop);
  }

  /// The microphone is off and nothing more is written.
  @protected
  void end(DictationProblem? problem) {
    cancel();
    tell(problem);
  }

  @protected
  void tell(DictationProblem? problem) {
    _problem = problem;
    if (!_closed) notifyListeners();
  }

  /// Hears nothing more, without a word.
  @protected
  @mustCallSuper
  void cancel() {
    _run++;
    _rest?.cancel();
    final hearing = _hearing;
    _hearing = null;
    if (hearing != null) {
      unawaited(hearing.cancel());
      unawaited(_speech.mic.stop());
    }
    _listening = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused && _listening != null) {
      unawaited(stop());
    }
  }

  @override
  void dispose() {
    _closed = true;
    cancel();
    field.removeListener(typed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
