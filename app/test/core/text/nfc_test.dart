import 'package:dzeroth/core/text/nfc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('letters and marks are put together, as the server does', () {
    expect(nfc('Cafe\u0301'), 'Caf\u00E9');
    expect(nfc('\u1112\u1161\u11AB'), '\uD55C');
    // Excluded from composition: it stays in two.
    expect(nfc('\u0958'), '\u0915\u093C');
    expect(nfc('\u212B'), '\u00C5');
  });

  test('the order of marks is settled', () {
    expect(nfc('q\u0307\u0323'), nfc('q\u0323\u0307'));
  });

  test('a text that is in form already comes back as it is', () {
    for (final text in ['', 'abc', 'नमस्ते', '👩‍👩‍👧', 'ﬁ']) {
      expect(nfc(nfc(text)), nfc(text));
    }
    expect(nfc('ﬁ'), 'ﬁ');
  });
}
