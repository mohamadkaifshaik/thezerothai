import 'dart:typed_data';

import 'package:dzeroth/core/speech/adts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// A frame of silence, mono: 1024 samples in 13 bytes.
  Uint8List frame({int rate = 8, int blocks = 1}) {
    const payload = [0x00, 0xc8, 0x00, 0x80, 0x23, 0x80];
    const length = 7 + 6;
    return Uint8List.fromList([
      0xff, 0xf1, //
      1 << 6 | rate << 2, 1 << 6 | length >> 11,
      length >> 3 & 0xff, (length & 7) << 5 | 0x1f, 0xfc | (blocks - 1),
      ...payload,
    ]);
  }

  Uint8List times(int n, Uint8List frame) =>
      Uint8List.fromList([for (var i = 0; i < n; i++) ...frame]);

  const second = Duration(seconds: 1);

  test('a recording that is short enough is taken as it is', () {
    final sound = times(15, frame()); // 0.96 s at 16 kHz
    expect(adtsUpTo(sound, second), sound);
  });

  test('a longer one is cut at a frame: hours of silence in a small file '
      'stay out of the memory', () {
    final day = times(100000, frame());
    expect(day.length, lessThan(1500000));
    expect(adtsUpTo(day, second)!.length, 15 * 13);
    // The rate, and how many blocks a frame has, count too.
    expect(adtsUpTo(times(1000, frame(rate: 3)), second)!.length, 46 * 13);
    expect(adtsUpTo(times(1000, frame(blocks: 4)), second)!.length, 3 * 13);
  });

  test('anything else is not for the browser to decode unseen', () {
    expect(adtsUpTo(Uint8List(0), second), isNull);
    expect(adtsUpTo(Uint8List.fromList('OggS....'.codeUnits), second), isNull);
    // MP3 has the same first bits.
    expect(
      adtsUpTo(Uint8List.fromList([0xff, 0xfb, 0x90, 0, 0, 0, 0, 0]), second),
      isNull,
    );
    // Something else after the first frame, a cut one, one without a length, a
    // rate that does not exist.
    expect(adtsUpTo(Uint8List.fromList([...frame(), 1, 2, 3]), second), isNull);
    expect(adtsUpTo(Uint8List.sublistView(frame(), 0, 10), second), isNull);
    expect(
      adtsUpTo(
        Uint8List.fromList([0xff, 0xf1, 0x60, 0x40, 0, 0x1f, 0xfc]),
        second,
      ),
      isNull,
    );
    expect(adtsUpTo(frame(rate: 15), second), isNull);
  });
}
