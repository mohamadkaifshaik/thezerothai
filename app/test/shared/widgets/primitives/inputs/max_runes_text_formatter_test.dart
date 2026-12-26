import 'package:dzeroth/shared/widgets/primitives/inputs/max_runes_text_formatter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const formatter = MaxRunesTextFormatter(5);

  TextEditingValue value(String text) => TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );

  test('keeps an edit within the limit', () {
    expect(
      formatter.formatEditUpdate(value('abcd'), value('abcde')).text,
      'abcde',
    );
  });

  test('keeps what fits of a paste that runs over', () {
    final result = formatter.formatEditUpdate(value('ab'), value('abcdefgh'));
    expect(result.text, 'abcde');
    expect(result.selection, const TextSelection.collapsed(offset: 5));
  });

  test('a keystroke on a full field does nothing', () {
    expect(
      formatter.formatEditUpdate(value('abcde'), value('abcdef')).text,
      'abcde',
    );
  });

  test('counts code points, as the server does, not visible characters', () {
    // A family emoji is one visible character but seven code points: four
    // people joined by three zero-width joiners.
    const family = '\u{1F468}\u200D\u{1F469}\u200D\u{1F467}\u200D\u{1F466}';
    expect(family.runes.length, 7);
    final kept = formatter.formatEditUpdate(value(''), value(family)).text;
    expect(kept.runes.length, 5);
  });

  test('lets text that is already over the limit get shorter', () {
    expect(
      formatter.formatEditUpdate(value('abcdefg'), value('abcdef')).text,
      'abcdef',
    );
  });
}
