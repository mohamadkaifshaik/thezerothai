import 'dart:async';

import 'package:flutter/widgets.dart';

import 'mic_samples.dart';
import 'speech_engine.dart';
import 'speech_languages.dart';
import 'speech_service.dart';
import 'spoken_text.dart';

enum DictationProblem { denied, unavailable, failed }

/// Speaking into a text field instead of typing. The words go in where the
/// cursor was; the last few may still change until the engine is sure.
///
/// The text is always the person's: as soon as they type, send or clear it,
/// this ends and writes nothing more. The microphone is also off in the
/// background, and after half a minute in which nothing was said.
class Dictation extends ChangeNotifier with WidgetsBindingObserver {
  Dictation(
    this._speech, {
    required TextEditingController field,
    this.onChanged,
    this.onEnd,
    this.stopAtPause = false,
  }) : _field = field {
    _field.addListener(_typed);
    WidgetsBinding.instance.addObserver(this);
  }

  final SpeechService _speech;
  final TextEditingController _field;

  /// The field's own does not fire for text that is not typed.
  final ValueChanged<String>? onChanged;

  /// It ended with something said, and this is the text now.
  final ValueChanged<String>? onEnd;

  /// One phrase: a short pause ends it (a search).
  final bool stopAtPause;

  static final _sentenceEnd = RegExp(r'[.?!,।۔。？！]+$');
  static const _pause = Duration(milliseconds: 1500);
  static const _silence = Duration(seconds: 30);

  /// Counts what was begun: what belongs to an older number says nothing more.
  int _run = 0;
  bool _closed = false;

  StreamSubscription<SpeechLive>? _hearing;
  Timer? _rest;

  /// The field as it was when it began, and what was said since.
  TextEditingValue _before = TextEditingValue.empty;
  final _words = <SpeechWord>[];

  /// What this wrote last, to tell it from what is typed.
  String _written = '';

  SpeechLanguage? _listening;

  /// The language it listens for, or null while it is off.
  SpeechLanguage? get listening => _listening;

  DictationProblem? _problem;

  /// Why it did not work, until the next try.
  DictationProblem? get problem => _problem;

  Future<void> start(SpeechLanguage language) async {
    _cancel();
    final run = ++_run;
    _problem = null;
    final (answer, sound) = await _speech.mic.start();
    if (_closed || run != _run) return _speech.mic.stop();
    switch (answer) {
      case MicStart.denied:
        return _end(DictationProblem.denied);
      case MicStart.unavailable:
        return _end(DictationProblem.unavailable);
      case MicStart.listening:
        break;
    }
    _before = _field.value;
    _written = _field.text;
    _words.clear();
    _listening = language;
    _rest = Timer(_silence, stop);
    _hearing = _speech.engine
        .follow(sound, language)
        .listen(
          _heard,
          onError: (Object _) => _end(DictationProblem.failed),
          onDone: () {
            final said = _words.isNotEmpty;
            _end(null);
            if (said) onEnd?.call(_field.text);
          },
        );
    notifyListeners();
  }

  /// Ends it; what was said last still comes.
  Future<void> stop() async {
    _rest?.cancel();
    await _speech.mic.stop();
  }

  void _heard(SpeechLive now) {
    final any = now.finished.isNotEmpty || now.open.isNotEmpty;
    // One paragraph: a line break would send, submit or split what it is in.
    _words.addAll(now.finished.where((word) => word.text.trim().isNotEmpty));
    var said = TextEditingValue(text: speechText(_words));
    if (now.open.isNotEmpty) said = withSpoken(said, now.open);
    // A phrase is no sentence: nobody searches for the full stop.
    final text = stopAtPause
        ? said.text.replaceFirst(_sentenceEnd, '')
        : said.text;
    if (text.isEmpty) return;
    final value = withSpoken(_before, text);
    if (value.text != _written) {
      _written = value.text;
      _field.value = value;
      onChanged?.call(value.text);
    } else if (!any) {
      return;
    }
    _rest?.cancel();
    _rest = Timer(stopAtPause ? _pause : _silence, stop);
  }

  void _typed() {
    if (_listening != null && _field.text != _written) _end(null);
  }

  /// The microphone is off and nothing more is written.
  void _end(DictationProblem? problem) {
    _cancel();
    _problem = problem;
    if (!_closed) notifyListeners();
  }

  void _cancel() {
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
    _cancel();
    _field.removeListener(_typed);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
