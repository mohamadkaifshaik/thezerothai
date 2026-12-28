import 'dart:convert';
import 'dart:typed_data';

import 'package:dzeroth/features/keys/domain/key_limits.dart';
import 'package:dzeroth/features/keys/domain/pending_upload.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _json(Map<String, Object?> value) =>
    Uint8List.fromList(utf8.encode(jsonEncode(value)));

/// The decode time the tests pass (a record without `lastResortAt` reads
/// its last-resort package as generated then).
const int _nowMicros = 7000;

PendingUpload _decode(Uint8List bytes) =>
    PendingUpload.decode(bytes, nowMicros: _nowMicros);

Map<String, Object?> _record({
  List<Object?>? oneTime,
  Object? lastResort = 'AQ==',
  Object? countBefore = 3,
  Object? outcome = 'unknown',
}) => {
  'v': 1,
  'oneTime': oneTime ?? ['AQI='],
  'lastResort': lastResort,
  'countBefore': countBefore,
  'outcome': outcome,
};

void main() {
  test('round trip keeps packages, count, outcome and the last-resort '
      'generation time', () {
    final p = PendingUpload(
      [
        Uint8List.fromList([1, 2]),
      ],
      Uint8List.fromList([3]),
      7,
      failed: true,
      lastResortMicros: 1234,
    );
    final back = _decode(p.encode());
    expect(back.oneTime, p.oneTime);
    expect(back.lastResort, p.lastResort);
    expect(back.countBefore, 7);
    expect(back.failed, isTrue);
    expect(back.lastResortMicros, 1234);
    expect(_decode(_json(_record())).failed, isFalse);
  });

  test('a record without lastResortAt reads its last-resort package as '
      'generated at decode', () {
    expect(_decode(_json(_record())).lastResortMicros, _nowMicros);
    expect(
      _decode(_json({..._record(), 'lastResortAt': null})).lastResortMicros,
      _nowMicros,
    );
    expect(
      _decode(_json(_record(lastResort: null))).lastResortMicros,
      0,
      reason: 'no last-resort package, no time',
    );
  });

  test('a lastResortAt that is not a positive integer is unreadable', () {
    for (final at in [0, -1, 1.5, '3']) {
      expect(
        () => _decode(_json({..._record(), 'lastResortAt': at})),
        throwsFormatException,
        reason: '$at',
      );
    }
  });

  test('the largest record encode() can write decodes', () {
    final max = Uint8List(kMaxKeyPackageBytes)..fillRange(0, 4096, 255);
    final p = PendingUpload(
      List.filled(kKeyPackagePoolTarget, max),
      max,
      100,
      failed: true,
      lastResortMicros: 1 << 62,
    );
    final back = _decode(p.encode());
    expect(back.oneTime, hasLength(kKeyPackagePoolTarget));
    expect(back.lastResort, hasLength(kMaxKeyPackageBytes));
  });

  test('a record with no packages is empty', () {
    expect(_decode(PendingUpload.empty.encode()).isEmpty, isTrue);
  });

  test('bad base64 is unreadable', () {
    expect(
      () => _decode(_json(_record(oneTime: ['not base64!']))),
      throwsFormatException,
    );
    expect(
      () => _decode(_json(_record(lastResort: '%%%'))),
      throwsFormatException,
    );
  });

  test('more than $kKeyPackagePoolTarget one-time packages is unreadable', () {
    final ok = List.filled(kKeyPackagePoolTarget, 'AQ==');
    expect(
      _decode(_json(_record(oneTime: ok))).oneTime,
      hasLength(kKeyPackagePoolTarget),
    );
    expect(
      () => _decode(_json(_record(oneTime: [...ok, 'AQ==']))),
      throwsFormatException,
    );
  });

  test('an oversize package or record is unreadable', () {
    final max = base64Encode(Uint8List(4096));
    expect(
      _decode(_json(_record(oneTime: [max]))).oneTime.single,
      hasLength(4096),
    );
    expect(
      () => _decode(_json(_record(oneTime: [base64Encode(Uint8List(4097))]))),
      throwsFormatException,
    );
    expect(
      () => _decode(_json(_record(oneTime: ['']))),
      throwsFormatException,
      reason: 'an empty package',
    );
  });

  test('a valid record padded with JSON whitespace past the limit is '
      'unreadable; padded to the limit it decodes', () {
    Uint8List padded(int length) {
      final valid = utf8.encode(jsonEncode(_record()));
      return Uint8List.fromList([
        ...valid,
        ...List.filled(length - valid.length, 0x20),
      ]);
    }

    expect(_decode(padded(kMaxPendingUploadBytes)).countBefore, 3);
    expect(
      () => _decode(padded(kMaxPendingUploadBytes + 1)),
      throwsFormatException,
    );
  });

  test('a missing lastResort key is unreadable (null is not)', () {
    final record = _record()..remove('lastResort');
    expect(() => _decode(_json(record)), throwsFormatException);
    expect(_decode(_json(_record(lastResort: null))).lastResort, isNull);
  });

  test('an outcome other than failed or unknown is unreadable', () {
    for (final outcome in ['ok', null, 1]) {
      expect(
        () => _decode(_json(_record(outcome: outcome))),
        throwsFormatException,
        reason: '$outcome',
      );
    }
  });

  test('a count of 0..100 (MaxPoolSize) is read', () {
    for (final count in [0, 100]) {
      expect(_decode(_json(_record(countBefore: count))).countBefore, count);
    }
  });

  test('a negative, oversize or non-integer count is unreadable', () {
    for (final count in [-1, 101, 1 << 62, 1.5, '3', null]) {
      expect(
        () => _decode(_json(_record(countBefore: count))),
        throwsFormatException,
        reason: '$count',
      );
    }
  });

  test('another version or shape is unreadable', () {
    expect(() => _decode(_json({..._record(), 'v': 2})), throwsFormatException);
    expect(
      () => _decode(Uint8List.fromList(utf8.encode('[]'))),
      throwsFormatException,
    );
    expect(
      () => _decode(Uint8List.fromList(utf8.encode('{'))),
      throwsFormatException,
    );
  });
}
