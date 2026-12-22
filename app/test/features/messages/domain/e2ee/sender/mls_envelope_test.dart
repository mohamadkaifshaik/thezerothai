import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final reportKey = List<int>.filled(32, 0xAB);

  // messaging.proto MessageContentType: 8-63 are content, 64 and above are
  // control payloads.
  group('a type this build does not know', () {
    pb.MessageContent typed(int type, {String text = ''}) {
      final known = pb.MessageContent(text: text, reportKey: reportKey);
      // Field 9, varint: written by hand, as a newer app would write it.
      return pb.MessageContent.fromBuffer([
        ...known.writeToBuffer(),
        0x48,
        if (type >= 128) ...[(type & 0x7f) | 0x80, type >> 7] else type,
      ]);
    }

    /// The first number from [from] that no type has yet.
    int unused(int from) {
      while (pb.MessageContentType.valueOf(from) != null) {
        from++;
      }
      return from;
    }

    test('below 64 is content to show', () {
      for (final type in [unused(1), 63]) {
        final c = typed(type, text: 'caption');
        expect(unknownEnvelopeType(c), type);
        expect(isControlEnvelope(c), isFalse);
        expect(controlKindForEnvelope(c), StoredMessageControlKind.none);
        final d = decodeMessageContentLenient(c.writeToBuffer());
        expect((d.wireOk, d.unknownType, d.text), (true, true, 'caption'));
      }
    });

    test('64 and above is a control', () {
      for (final type in [unused(64), 200]) {
        final c = typed(type);
        expect(isControlEnvelope(c), isTrue);
        expect(controlKindForEnvelope(c), StoredMessageControlKind.unknown);
        expect(isControlContent(c.writeToBuffer()), isTrue);
      }
    });

    test('every known type is known', () {
      for (final type in pb.MessageContentType.values) {
        final c = typed(type.value, text: 't');
        expect(unknownEnvelopeType(c), isNull, reason: '$type');
        expect(
          decodeMessageContentLenient(c.writeToBuffer()).unknownType,
          isFalse,
        );
      }
      expect(
        decodeMessageContentLenient(
          pb.MessageContent(text: 'no type').writeToBuffer(),
        ).unknownType,
        isFalse,
      );
    });
  });

  group('MLS Envelope v1 & v2 compatibility', () {
    test('legacy v1 text payload infers TEXT type', () {
      final legacy = pb.MessageContent(text: 'hello', reportKey: reportKey);
      final parsed = pb.MessageContent.fromBuffer(legacy.writeToBuffer());
      expect(parsed.schemaVersion, 0);
      expect(
        resolveEnvelopeType(parsed),
        pb.MessageContentType.MESSAGE_CONTENT_TYPE_TEXT,
      );
      expect(isControlEnvelope(parsed), isFalse);
      expect(controlKindForEnvelope(parsed), StoredMessageControlKind.none);
    });

    test('legacy v1 delete payload infers DELETE control type', () {
      final legacy = pb.MessageContent(
        reportKey: reportKey,
        delete: pb.MessageDelete(targetMessageId: 'msg-1'),
      );
      final parsed = pb.MessageContent.fromBuffer(legacy.writeToBuffer());
      expect(
        resolveEnvelopeType(parsed),
        pb.MessageContentType.MESSAGE_CONTENT_TYPE_DELETE,
      );
      expect(isControlEnvelope(parsed), isTrue);
      expect(controlKindForEnvelope(parsed), StoredMessageControlKind.delete);
    });

    test('v2 text builder preserves TTL and expires_at', () {
      final msg = MlsEnvelopeBuilder.text(
        text: 'secret',
        reportKey: reportKey,
        ttlSeconds: 300,
        expiresAtUnixMs: 1700000300000,
      );
      final parsed = pb.MessageContent.fromBuffer(msg.writeToBuffer());
      expect(parsed.schemaVersion, kMlsEnvelopeSchemaVersion);
      expect(
        resolveEnvelopeType(parsed),
        pb.MessageContentType.MESSAGE_CONTENT_TYPE_TEXT,
      );
      expect(parsed.ttlSeconds, Int64(300));
      expect(
        resolveExpiresAtMicros(parsed, createdAtMicros: 1700000000000000),
        1700000300000000,
      );
    });

    test('v2 receipt builder round-trips DELIVERED and READ batches', () {
      final msg = MlsEnvelopeBuilder.receipt(
        kind: pb.MessageReceiptKind.MESSAGE_RECEIPT_KIND_READ,
        reportKey: reportKey,
        messageIds: const ['m1', 'm2'],
        watermarkUnixMs: 1700000000500,
      );
      final parsed = pb.MessageContent.fromBuffer(msg.writeToBuffer());
      expect(
        resolveEnvelopeType(parsed),
        pb.MessageContentType.MESSAGE_CONTENT_TYPE_RECEIPT,
      );
      expect(isControlEnvelope(parsed), isTrue);
      expect(controlKindForEnvelope(parsed), StoredMessageControlKind.receipt);
      expect(parsed.receipt.messageIds, ['m1', 'm2']);
      expect(parsed.receipt.watermarkUnixMs, Int64(1700000000500));
    });

    test('v2 ttlUpdate builder round-trips conversation timer', () {
      final msg = MlsEnvelopeBuilder.ttlUpdate(
        ttlSeconds: 3600,
        reportKey: reportKey,
      );
      final parsed = pb.MessageContent.fromBuffer(msg.writeToBuffer());
      expect(
        resolveEnvelopeType(parsed),
        pb.MessageContentType.MESSAGE_CONTENT_TYPE_TTL_UPDATE,
      );
      expect(isControlEnvelope(parsed), isTrue);
      expect(
        controlKindForEnvelope(parsed),
        StoredMessageControlKind.ttlUpdate,
      );
      expect(parsed.ttlUpdate.ttlSeconds, Int64(3600));
    });

    test('resolveExpiresAtMicros falls back to createdAt + ttlSeconds', () {
      final msg = MlsEnvelopeBuilder.text(
        text: 'ephemeral',
        reportKey: reportKey,
        ttlSeconds: 60,
      );
      expect(resolveExpiresAtMicros(msg, createdAtMicros: 1000000), 61000000);
    });
  });
}
