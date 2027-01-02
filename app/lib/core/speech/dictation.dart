import 'package:flutter/widgets.dart';

import 'field_dictation.dart';
import 'speech_engine.dart';
import 'speech_languages.dart';
import 'spoken_text.dart';

export 'field_dictation.dart' show DictationProblem;

/// Speaking into a text field instead of typing. The words go in where the
/// cursor was; the last few may still change until the engine is sure.
///
/// The text is always the person's: as soon as they type, send or clear it,
/// this ends and writes nothing more.
class Dictation extends FieldDictation {
  Dictation(
    super.speech, {
    required super.field,
    super.onChanged,
    this.onEnd,
    this.stopAtPause = false,
  });

  /// It ended with something said, and this is the text now.
  final ValueChanged<String>? onEnd;

  /// One phrase: a short pause ends it (a search).
  final bool stopAtPause;

  static final _sentenceEnd = RegExp(r'[.?!,।۔。？！]+$');
  static const _pause = Duration(milliseconds: 1500);

  /// The field as it was when it began, and what was said since.
  TextEditingValue _before = TextEditingValue.empty;
  final _words = <SpeechWord>[];

  /// What this wrote last, to tell it from what is typed.
  String _written = '';

  @override
  void begin(SpeechLanguage language) {
    _before = field.value;
    _written = field.text;
    _words.clear();
  }

  @override
  void heard(SpeechLive now) {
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
      field.value = value;
      onChanged?.call(value.text);
    } else if (!any) {
      return;
    }
    stopAtPause ? rest(_pause) : rest();
  }

  @override
  void over() {
    final said = _words.isNotEmpty;
    end(null);
    if (said) onEnd?.call(field.text);
  }

  @override
  void typed() {
    if (listening != null && field.text != _written) end(null);
  }
}
