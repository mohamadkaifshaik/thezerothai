import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show md5;
import 'package:dzeroth/core/vault/secure_vault.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/processed_image.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/e2ee/conversation/thread_view.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_content_codec.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../../../../support/fakes/fake_chat_media.dart' show allBytes, pngOf;
import '../../../../support/fakes/fake_crypto_engine.dart';

/// The storage and the two RPCs in memory: what was PUT is what GET answers.
class _FakeApi implements ChatImagesApi {
  final objects = <String, Uint8List>{};
  final creates = <pb.CreateChatMediaUploadRequest>[];
  final downloads = <pb.GetChatMediaDownloadRequest>[];
  var next = 0;

  @override
  Future<pb.CreateChatMediaUploadResponse> createUpload(
    pb.CreateChatMediaUploadRequest request,
  ) async {
    creates.add(request);
    final prefix = request.conversationId.isNotEmpty
        ? 'c/${request.conversationId}'
        : 'g/${request.groupId}';
    final id = '$prefix/obj${next++}';
    return pb.CreateChatMediaUploadResponse(
      objectId: id,
      uploadUrl: 'https://storage.test/put/$id',
      uploadHeaders: {'Content-MD5': request.contentMd5}.entries,
    );
  }

  @override
  Future<String> downloadUrl(pb.GetChatMediaDownloadRequest request) async {
    downloads.add(request);
    return 'https://storage.test/get/${request.objectId}';
  }

  @override
  Future<void> put(
    String url,
    Map<String, String> headers,
    Stream<Uint8List> body,
    int length, {
    void Function(double sent)? onProgress,
  }) async {
    final all = await allBytes(body, length);
    expect(headers['Content-MD5'], base64.encode(md5.convert(all).bytes));
    objects[url.replaceFirst('https://storage.test/put/', '')] = all;
  }

  @override
  Future<Uint8List> get(String url, {required int maxBytes, int? from}) async {
    final body = objects[url.replaceFirst('https://storage.test/get/', '')];
    if (body == null) throw const ChatImageException('This photo has expired.');
    return body;
  }
}

ProcessedImage _image(Uint8List bytes) => ProcessedImage(
  fullBytes: bytes,
  thumbBytes: Uint8List(0),
  width: 640,
  height: 480,
  fullMd5: '',
  thumbMd5: '',
  blurhash: 'LEHV6nWB2yk8pyo0adR*.7kCMdnj',
);

/// The photo sent as `ChatMediaSends` does it: sealed, uploaded, named.
Future<pb.MessageMedia> send(
  ChatImages images,
  ChatScope scope,
  Uint8List bytes, {
  String key = 'k',
}) async {
  final sealed = await images.seal(_image(bytes));
  final id = await images.upload(
    scope,
    sealed.media.sizeBytes.toInt(),
    (i) async => sealed.pieces[i],
    idempotencyKey: key,
  );
  images.remember(id, bytes);
  return sealed.media.deepCopy()..objectId = id;
}

void main() {
  final engine = FakeCryptoEngine();
  late _FakeApi api;
  late ChatImages sender;
  late ChatImages receiver;

  setUp(() {
    api = _FakeApi();
    sender = ChatImages(api: api, engine: () => engine);
    receiver = ChatImages(api: api, engine: () => engine);
  });

  final photo = Uint8List.fromList([
    ...pngOf(640, 480),
    ...List.generate(5000, (i) => i % 251),
  ]);

  test(
    'upload stores only ciphertext and the message carries the key',
    () async {
      final media = await send(sender, const ChatScope.group('g1'), photo);
      expect(media.objectId, startsWith('g/g1/'));
      expect(media.mediaKey, hasLength(32));
      expect(media.mimeType, 'image/jpeg');
      expect(media.width, 640);
      expect(media.height, 480);
      final stored = api.objects[media.objectId]!;
      expect(stored.length, photo.length + 28);
      expect(media.sizeBytes.toInt(), stored.length);
      expect(media.nonce, stored.sublist(0, 12));
      // The server's request names the chat, the size and the MD5 only.
      final create = api.creates.single;
      expect(create.groupId, 'g1');
      expect(create.conversationId, isEmpty);
      expect(create.sizeBytes.toInt(), stored.length);
      expect(create.idempotencyKey, 'k');
      // No plaintext run of the photo appears in what was stored.
      expect(_contains(stored, photo.sublist(100, 140)), isFalse);
      expect(validMessageMedia(media), isTrue);
    },
  );

  test('another device opens it with the message key, once', () async {
    final media = await send(
      sender,
      const ChatScope.conversation('conv1'),
      photo,
    );
    expect(media.objectId, startsWith('c/conv1/'));
    expect(receiver.cached(media), isNull);
    final opened = await receiver.open(
      const ChatScope.conversation('conv1'),
      media,
    );
    expect(opened, photo);
    await receiver.open(const ChatScope.conversation('conv1'), media);
    expect(
      api.downloads,
      hasLength(1),
      reason: 'the second open is from memory',
    );
    expect(api.downloads.single.conversationId, 'conv1');
  });

  test('the sender sees its own photo without a download', () async {
    final media = await send(sender, const ChatScope.group('g1'), photo);
    expect(sender.cached(media), photo);
    expect(await sender.open(const ChatScope.group('g1'), media), photo);
    expect(api.downloads, isEmpty);
  });

  test(
    'a file first opened as something else is still checked as a photo',
    () async {
      const scope = ChatScope.group('g1');
      final photo = await send(sender, scope, pngOf(60000, 60000));
      // The same file sent as a voice message, which nothing unpacks.
      final voice = photo.deepCopy()..mimeType = 'audio/aac';
      final sealed = await sender.sealFile(pngOf(60000, 60000), 'audio/aac');
      api.objects[photo.objectId] = sealed.pieces.single;
      voice.mediaKey = sealed.media.mediaKey;
      expect(await receiver.open(scope, voice), isNotEmpty);

      expect(receiver.cached(photo), isNull);
      await expectLater(
        receiver.open(scope, photo),
        throwsA(isA<ChatImageException>()),
      );
      expect(receiver.cached(voice), isNotNull);
    },
  );

  // A file of a few hundred bytes can declare billions of pixels, and showing
  // it would unpack them all: whoever opens the chat runs out of memory.
  for (final (name, bytes, shown) in [
    ('of the size every app sends', pngOf(1600, 1200), true),
    ('of more pixels than any app sends', pngOf(60000, 60000), false),
    ('too wide', pngOf(16777217, 1), false),
    ('of no pixels', pngOf(0, 10), false),
    ('of a kind no app sends', Uint8List.fromList(utf8.encode('BM6')), false),
  ]) {
    test('a photo $name ${shown ? 'opens' : 'is damaged'}', () async {
      final media = await send(sender, const ChatScope.group('g1'), bytes);
      final opened = receiver.open(const ChatScope.group('g1'), media);
      if (shown) {
        expect(await opened, bytes);
      } else {
        await expectLater(opened, throwsA(isA<ChatImageException>()));
        expect(receiver.cached(media), isNull);
      }
    });
  }

  test('a wrong key, a changed file or a wrong size is damaged', () async {
    final media = await send(sender, const ChatScope.group('g1'), photo);
    final wrongKey = media.deepCopy()..mediaKey = Uint8List(32);
    await expectLater(
      receiver.open(const ChatScope.group('g1'), wrongKey),
      throwsA(isA<ChatImageException>()),
    );
    final wrongType = media.deepCopy()..mimeType = 'image/png';
    await expectLater(
      receiver.open(const ChatScope.group('g1'), wrongType),
      throwsA(isA<ChatImageException>()),
      reason: 'the content type is bound as associated data',
    );
    final wrongSize = media.deepCopy()
      ..sizeBytes = Int64(media.sizeBytes.toInt() - 1);
    await expectLater(
      receiver.open(const ChatScope.group('g1'), wrongSize),
      throwsA(isA<ChatImageException>()),
    );
    api.objects[media.objectId]![40] ^= 1;
    await expectLater(
      receiver.open(const ChatScope.group('g1'), media),
      throwsA(isA<ChatImageException>()),
    );
  });

  test('an expired object says so', () async {
    final media = await send(sender, const ChatScope.group('g1'), photo);
    api.objects.clear();
    await expectLater(
      receiver.open(const ChatScope.group('g1'), media),
      throwsA(
        isA<ChatImageException>().having(
          (e) => e.message,
          'message',
          'This photo has expired.',
        ),
      ),
    );
  });

  test('a file over 1 MiB is refused before anything is sent', () async {
    await expectLater(
      send(
        sender,
        const ChatScope.group('g1'),
        Uint8List(kMaxChatImageBytes + 1),
      ),
      throwsA(isA<ChatImageException>()),
    );
    expect(api.creates, isEmpty);
  });

  test('the memory cache drops the oldest past its budget', () async {
    final small = ChatImages(api: api, engine: () => engine, cacheBytes: 12000);
    final a = await send(small, const ChatScope.group('g1'), photo);
    final b = await send(small, const ChatScope.group('g1'), photo);
    final c = await send(small, const ChatScope.group('g1'), photo);
    expect(small.cached(a), isNull);
    expect(small.cached(b), isNotNull);
    expect(small.cached(c), isNotNull);
    small.clear();
    expect(small.cached(c), isNull);
  });

  test('a caption longer than 1024 bytes is not sent with a photo', () {
    expect(photoCaptionOf('hi'), 'hi');
    expect(photoCaptionOf('a' * kMaxPhotoCaptionBytes), hasLength(1024));
    expect(photoCaptionOf('a' * (kMaxPhotoCaptionBytes + 1)), '');
    expect(photoCaptionOf('é' * 600), '', reason: '1,200 bytes');
  });

  group('message content', () {
    pb.MessageMedia media0() => pb.MessageMedia(
      objectId: 'c/0123456789abcdef0123456789abcdef/aa11bb22',
      mediaKey: Uint8List(32)..[0] = 7,
      nonce: Uint8List(12),
      mimeType: 'image/jpeg',
      sizeBytes: Int64(5028),
      blurhash: 'LEHV6nWB2yk8pyo0adR*.7kCMdnj',
      width: 640,
      height: 480,
    );

    test('a photo round-trips with its caption, and fits a full caption', () {
      final bytes = encodeMessageContent(
        text: 'x' * kMaxPhotoCaptionBytes,
        reportKey: Uint8List(kReportKeyBytes),
        attachment: imageAttachment(media0()),
      );
      final d = decodeMessageContentLenient(bytes);
      expect(d.wireOk, isTrue);
      expect(d.text, hasLength(kMaxPhotoCaptionBytes));
      expect(d.attachment, imageAttachment(media0()));
    });

    test('an invalid photo is refused on send and ignored on receive', () {
      for (final bad in [
        media0()..objectId = 'x/123/456',
        media0()..objectId = 'c/../etc',
        media0()..mediaKey = Uint8List(16),
        media0()..mimeType = 'text/html',
        media0()..sizeBytes = Int64(2 << 20),
        media0()..width = 100000,
        media0()..blurhash = 'x' * 65,
      ]) {
        expect(validMessageMedia(bad), isFalse, reason: bad.toString());
        expect(
          () => encodeMessageContent(
            text: '',
            reportKey: Uint8List(kReportKeyBytes),
            attachment: imageAttachment(bad),
          ),
          throwsArgumentError,
        );
        final raw = (pb.MessageContent(
          text: 'caption',
          reportKey: Uint8List(kReportKeyBytes),
          media: bad,
        )).writeToBuffer();
        final d = decodeMessageContentLenient(raw);
        expect(d.wireOk, isTrue);
        expect(d.text, 'caption');
        expect(d.attachment, isNull);
      }
    });

    test('bytes that are not a media message leave the rest readable', () {
      final raw = Uint8List.fromList([
        ...pb.MessageContent(
          text: 'hi',
          reportKey: Uint8List(32),
        ).writeToBuffer(),
        // field 14, length 3, three bytes of a broken nested message.
        0x72, 3, 0x0a, 0xff, 0xff,
      ]);
      final d = decodeMessageContentLenient(raw);
      expect(d.wireOk, isTrue);
      expect(d.text, 'hi');
      expect(d.attachment, isNull);
    });

    pb.MessageAttachment voice() => pb.MessageAttachment(
      kind: kVoiceAttachment,
      media: media0()
        ..mimeType = 'audio/aac'
        ..clearBlurhash()
        ..clearWidth()
        ..clearHeight(),
      durationMs: 7400,
      waveform: List.filled(kVoiceWaveformBars, 90),
    );

    test('a voice message goes under a type that an older app answers with '
        '"update the app"; a photo as every app reads it', () {
      final bytes = encodeMessageContent(
        text: '',
        reportKey: Uint8List(kReportKeyBytes),
        attachment: voice(),
      );
      expect(decodeMessageContentLenient(bytes).attachment, voice());
      final raw = pb.MessageContent.fromBuffer(bytes);
      expect(raw.type.value, 8);
      expect(raw.hasMedia(), isFalse);

      final photo = pb.MessageContent.fromBuffer(
        encodeMessageContent(
          text: '',
          reportKey: Uint8List(kReportKeyBytes),
          attachment: imageAttachment(media0()),
        ),
      );
      expect(photo.hasType(), isFalse);
      expect(photo.media, media0());
      expect(photo.attachments, isEmpty);
    });

    test('a voice message that is not valid is refused on send and left out '
        'on receive; the first one this app knows is taken', () {
      for (final bad in [
        voice()..media.mimeType = 'image/png',
        voice()..durationMs = 0,
        voice()..durationMs = 11 * 60 * 1000,
        voice()..waveform = Uint8List(65),
        voice()..media.sizeBytes = Int64(2 << 20),
        voice()..kind = pb.MessageAttachmentKind.MESSAGE_ATTACHMENT_KIND_FILE,
      ]) {
        expect(
          () => encodeMessageContent(
            text: '',
            reportKey: Uint8List(kReportKeyBytes),
            attachment: bad,
          ),
          throwsArgumentError,
        );
        DecodedContent read(List<pb.MessageAttachment> all) =>
            decodeMessageContentLenient(
              pb.MessageContent(
                text: 'hi',
                reportKey: Uint8List(kReportKeyBytes),
                attachments: all,
              ).writeToBuffer(),
            );
        expect(read([bad]).attachment, isNull);
        expect(read([bad]).text, 'hi');
        expect(read([bad, voice()]).attachment, voice());
      }
    });

    test('one line for each kind', () {
      expect(attachmentLine(null, 'hi'), 'hi');
      expect(attachmentLine(voice(), ''), '🎤 Voice message (0:07)');
      expect(attachmentLine(imageAttachment(media0()), ' x '), '📷 x');
      expect(clockOf(const Duration(minutes: 12, seconds: 5)), '12:05');
    });

    test('the inbox preview of a photo reads Photo, or its caption', () {
      StoredMessage row(String text) => StoredMessage(
        conversationId: '0123456789abcdef0123456789abcdef',
        messageId: 'm1',
        createdAtMicros: 1,
        mine: false,
        state: StoredMessageState.visible,
        generation: 1,
        epoch: 1,
        content: encodeMessageContent(
          text: text,
          reportKey: Uint8List(kReportKeyBytes),
          attachment: imageAttachment(media0()),
        ),
        check: StoredMessageCheck.ok,
        kind: StoredMessageKind.message,
      );
      expect(previewOf(row(''), genericOnly: false).text, '📷 Photo');
      expect(previewOf(row('Look\nhere'), genericOnly: false).text, '📷 Look');
      final entry = entryOfStored(row('Look'));
      expect(entry.attachment, imageAttachment(media0()));
      expect(entry.text, 'Look');
    });
  });

  test('a chat photo is re-encoded within 1 MiB and 1600 px', () {
    final source = img.Image(width: 3000, height: 2000);
    for (final p in source) {
      p
        ..r = (p.x * 7 + p.y * 3) % 256
        ..g = (p.x * p.y) % 256
        ..b = (p.y * 11) % 256;
    }
    final out = processImageSync(
      Uint8List.fromList(img.encodeJpg(source, quality: 95)),
      ImagePurpose.chat,
    );
    expect(out.width, 1600);
    expect(out.height, 1067);
    expect(out.fullBytes.length, lessThanOrEqualTo(kMaxChatImageBytes));
    expect(out.blurhash, isNotEmpty);
  });
}

bool _contains(Uint8List hay, Uint8List needle) {
  outer:
  for (var i = 0; i + needle.length <= hay.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (hay[i + j] != needle[j]) continue outer;
    }
    return true;
  }
  return false;
}
