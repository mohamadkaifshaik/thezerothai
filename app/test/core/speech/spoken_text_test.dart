import 'package:dzeroth/core/speech/spoken_text.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TextEditingValue field(String text, [int? from, int? to]) => TextEditingValue(
    text: text,
    selection: from == null
        ? const TextSelection.collapsed(offset: -1)
        : TextSelection(baseOffset: from, extentOffset: to ?? from),
  );

  test('it goes in at the cursor, with a space where words would touch', () {
    void goes(TextEditingValue into, String said, String out, int caret) {
      final value = withSpoken(into, said);
      expect(value.text, out);
      expect(value.selection, TextSelection.collapsed(offset: caret));
    }

    goes(field(''), 'Hello', 'Hello', 5);
    goes(field('I say'), 'hello', 'I say hello', 11);
    goes(field('I say '), 'hello', 'I say hello', 11);
    goes(field('ab', 1), 'x', 'a x b', 3);
    goes(field('one two', 4, 7), 'three', 'one three', 9);
    goes(field('one', 0), 'zero', 'zero one', 4);
    goes(field('line\n'), 'next', 'line\nnext', 9);
    goes(field('kept'), '', 'kept', 4);
  });
}
