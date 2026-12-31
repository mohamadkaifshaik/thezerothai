import 'package:flutter/services.dart' show TextEditingValue, TextSelection;

/// Scripts that put no space between words.
final _noSpaces = RegExp(
  r'[\u0e00-\u0eff\u1000-\u109f\u1780-\u17ff\u3000-\u30ff\u3400-\u9fff\uff00-\uffef]',
);
final _space = RegExp(r'\s');

/// [field] with [said] in the place of its selection, or at its end when it has
/// none, and the cursor after it. A space goes where two words would touch.
TextEditingValue withSpoken(TextEditingValue field, String said) {
  final text = field.text;
  final at = field.selection.isValid
      ? field.selection
      : TextSelection.collapsed(offset: text.length);
  if (said.isEmpty) return field.copyWith(selection: at);
  final before = text.substring(0, at.start);
  final after = text.substring(at.end);
  final head = '$before${_between(before, said)}$said';
  return TextEditingValue(
    text: '$head${_between(said, after)}$after',
    selection: TextSelection.collapsed(offset: head.length),
  );
}

String _between(String left, String right) {
  if (left.isEmpty || right.isEmpty) return '';
  final last = left[left.length - 1];
  final first = right[0];
  bool open(String c) => _space.hasMatch(c) || _noSpaces.hasMatch(c);
  return open(last) || open(first) ? '' : ' ';
}
