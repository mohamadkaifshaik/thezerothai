import 'package:dzeroth/features/keys/domain/device_code.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Golden vectors, computed independently (Python hashlib) from
  // SHA-256('dzeroth:device-code:v1' || key): four 40-bit big-endian slices,
  // each mod 100000, zero-padded to five digits.
  test('matches the golden vectors', () {
    expect(
      deviceCode(List<int>.generate(32, (i) => i)),
      '97684 48328 03464 50829',
    );
    expect(deviceCode(List<int>.filled(32, 0)), '95139 48803 29360 55349');
    expect(
      deviceCode([1, ...List<int>.filled(31, 0)]),
      '29517 28421 92368 58161',
    );
  });

  test('is four groups of five digits, and one changed bit changes it', () {
    final a = deviceCode(List<int>.filled(32, 7))!;
    expect(a, matches(RegExp(r'^\d{5} \d{5} \d{5} \d{5}$')));
    final b = deviceCode([6, ...List<int>.filled(31, 7)])!;
    expect(b, isNot(a));
  });

  test('is null for a key that is not 32 bytes', () {
    expect(deviceCode(const []), isNull);
    expect(deviceCode(List<int>.filled(31, 0)), isNull);
    expect(deviceCode(List<int>.filled(33, 0)), isNull);
  });
}
