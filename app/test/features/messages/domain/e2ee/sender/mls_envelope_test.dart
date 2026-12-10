import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/mls_envelope.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final reportKey = List<int>.filled(32, 0xAB);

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
      expect(
        resolveExpiresAtMicros(msg, createdAtMicros: 1000000),
        61000000,
      );
    });
  });
}
