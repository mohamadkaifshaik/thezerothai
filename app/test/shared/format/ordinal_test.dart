import 'package:dzeroth/shared/format/ordinal.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a place in words', () {
    expect(
      [1, 2, 3, 4, 10, 11, 12, 13, 21, 22, 23, 101, 111].map(formatOrdinal),
      [
        '1st', '2nd', '3rd', '4th', '10th', '11th', '12th', '13th', //
        '21st', '22nd', '23rd', '101st', '111th',
      ],
    );
  });
}
