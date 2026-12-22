import 'dart:typed_data';

import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/features/messages/domain/message_pins.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

PinChange _change(int at, String target, {bool pinned = true, String? id}) => (
  atMicros: at,
  id: id ?? 'c$at',
  content: MlsEnvelopeBuilder.pin(
    targetMessageId: target,
    pinned: pinned,
    reportKey: const [],
  ).writeToBuffer(),
);

void main() {
  test('the newest change about a message counts, in whatever order they come; '
      'the last pinned is first', () {
    final changes = [
      _change(1, 'a'),
      _change(2, 'b'),
      _change(3, 'a', pinned: false),
      _change(4, 'c'),
      _change(5, 'a'),
      _change(6, 'b', pinned: false),
    ];
    expect(pinnedAfter(changes), ['a', 'c']);
    expect(pinnedAfter(changes.reversed), ['a', 'c']);
  });

  test('two at one time: the greater id counts, on every device', () {
    final on = _change(1, 'a', id: 'x1');
    final off = _change(1, 'a', pinned: false, id: 'x2');
    expect(pinnedAfter([on, off]), isEmpty);
    expect(pinnedAfter([off, on]), isEmpty);
  });

  test('what is no pin is passed over', () {
    expect(
      pinnedAfter([
        (atMicros: 1, id: 'a', content: null),
        (atMicros: 2, id: 'b', content: [255, 255]),
        (
          atMicros: 3,
          id: 'c',
          content: pb.MessageContent(text: 'hi').writeToBuffer(),
        ),
        _change(4, ''),
      ]),
      isEmpty,
    );
  });

  test('a pin is a control, which an app that does not know it ignores', () {
    final pin = MlsEnvelopeBuilder.pin(
      targetMessageId: 'a',
      pinned: true,
      reportKey: const [],
    );
    expect(isControlEnvelope(pin), isTrue);
    expect(pin.type.value, greaterThanOrEqualTo(kFirstUnknownControlType));
  });

  test('forwarded: only said when it is so', () {
    pb.MessageContent content({required bool forwarded}) =>
        pb.MessageContent.fromBuffer(
          encodeMessageContent(
            text: 'hi',
            reportKey: Uint8List(32),
            forwarded: forwarded,
          ),
        );
    expect(content(forwarded: false).hasForwarded(), isFalse);
    final bytes = content(forwarded: true).writeToBuffer();
    expect(decodeMessageContentLenient(bytes).forwarded, isTrue);
    expect(decodeMessageContentLenient(bytes).wireOk, isTrue);
  });
}
