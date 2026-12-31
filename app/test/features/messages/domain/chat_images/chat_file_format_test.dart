import 'dart:convert';
import 'dart:typed_data';

import 'package:dzeroth/features/messages/domain/chat_file_format.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fakes/fake_chat_media.dart';
import '../../../../support/fakes/fake_crypto_engine.dart';

const _chat = ChatScope.conversation('c');
const _type = 'application/pdf';

void main() {
  test('sizes: a part more only when there is a byte in it', () {
    for (final (bytes, parts) in [
      (1, 1),
      (kChatFilePart, 1),
      (kChatFilePart + 1, 2),
      (2 * kChatFilePart, 2),
      (kMaxChatFileBytes, 25),
    ]) {
      final sealed = sealedChatFileSize(bytes);
      expect(chatFileParts(bytes), parts);
      expect(sealed, bytes + 28 * parts);
      expect(sealedChatFileParts(sealed), parts);
      expect(chatFileSizeOf(sealed), bytes);
      expect(possibleSealedSize(sealed), isTrue);
    }
    // The server's limit (backend/internal/messaging/chat_media.go).
    expect(sealedChatFileSize(kMaxChatFileBytes), 26215100);
    for (final impossible in [0, 28, kSealedChatFilePart + 28]) {
      expect(possibleSealedSize(impossible), isFalse);
    }
  });

  group('a file of three parts', () {
    late ScriptedChatImagesApi api;
    late MemoryChatMediaStore store;
    late ChatImages images;
    late pb.MessageMedia media;
    final plain = Uint8List.fromList(
      List.generate(2 * kChatFilePart + 500, (i) => (i * 7 + i ~/ 1000) % 251),
    );

    setUp(() async {
      api = ScriptedChatImagesApi();
      store = MemoryChatMediaStore();
      images = ChatImages(api: api, engine: FakeCryptoEngine.new, store: store);
      final sealed = await images.sealParts(
        _type,
        plain.length,
        (from, to) async => Uint8List.sublistView(plain, from, to),
      );
      expect(sealed.pieces, hasLength(3));
      final id = await images.upload(
        _chat,
        sealed.media.sizeBytes.toInt(),
        (i) async => sealed.pieces[i],
        idempotencyKey: 'k',
      );
      media = sealed.media.deepCopy()..objectId = id;
    });

    test('comes back part by part, each loaded by itself and then kept for '
        'its message', () async {
      final last = await images.openPart(_chat, media, 2, messageId: 'm1');
      expect(last, plain.sublist(2 * kChatFilePart));
      expect(api.ranges, [(2 * kSealedChatFilePart, 528)]);
      await pumpEventQueue();
      final out = BytesBuilder();
      for (var i = 0; i < 3; i++) {
        out.add(await images.openPart(_chat, media, i, messageId: 'm1'));
      }
      expect(out.takeBytes(), plain);
      expect(api.ranges, hasLength(3), reason: 'the last was here already');
      await pumpEventQueue();
      api.objects.clear();
      expect(
        await images.openPart(_chat, media, 1),
        plain.sublist(kChatFilePart, 2 * kChatFilePart),
      );
    });

    test('parts that were swapped, left out or taken from another file do not '
        'open', () async {
      final object = api.objects[media.objectId]!;
      final first = object.sublist(0, kSealedChatFilePart);
      final second = object.sublist(
        kSealedChatFilePart,
        2 * kSealedChatFilePart,
      );
      Matcher damaged() => throwsA(isA<ChatImageException>());
      api.objects[media.objectId] = Uint8List.fromList([
        ...second,
        ...first,
        ...object.sublist(2 * kSealedChatFilePart),
      ]);
      await expectLater(images.openPart(_chat, media, 0), damaged());
      await expectLater(images.openPart(_chat, media, 1), damaged());
      // The first part alone, passed off as the whole file.
      api.objects[media.objectId] = first;
      await expectLater(
        images.openPart(
          _chat,
          media.deepCopy()..sizeBytes = Int64(kSealedChatFilePart),
          0,
        ),
        damaged(),
      );
    });

    test('a file that changes while it is read is not sent; nor is an empty '
        'or a too large one', () async {
      for (final (length, read) in [
        (100, Uint8List(99)),
        (0, Uint8List(0)),
        (kMaxChatFileBytes + 1, Uint8List(1)),
      ]) {
        await expectLater(
          images.sealParts(_type, length, (_, _) async => read),
          throwsA(isA<ChatImageException>()),
        );
      }
    });
  });

  test('a name: no path, nothing that hides its end, not too long', () {
    for (final (name, safe) in [
      ('report.pdf', 'report.pdf'),
      ('../../etc/passwd', 'passwd'),
      (r'C:\Users\me\a.txt', 'a.txt'),
      ('invoice\u202Efdp.exe', 'invoicefdp.exe'),
      ('a\u0000b\n.txt', 'ab.txt'),
      ('  ..hidden. ', 'hidden'),
      ('what?.md', 'what.md'),
      ('', 'file'),
      ('...', 'file'),
      ('مرحبا.pdf', 'مرحبا.pdf'),
    ]) {
      expect(safeFileName(name), safe);
    }
    final long = safeFileName('${'é' * 300}.tar.gz');
    expect(utf8.encode(long).length, lessThanOrEqualTo(kMaxFileNameBytes));
    expect(long, endsWith('é.gz'));
    expect(fileSizeText(999), '999 B');
    expect(fileSizeText(820400), '820 KB');
    expect(fileSizeText(3440000), '3.4 MB');
    expect(fileFactsText('a.b.pdf', 999), 'PDF · 999 B');
    expect(fileFactsText('README', 999), '999 B');
  });

  // The name comes with the message, and a bubble reads it on every build.
  test('a file name of dots and spaces is read at once', () {
    final watch = Stopwatch()..start();
    expect(safeFileName('${'. ' * 20000}x'), hasLength(kMaxFileNameBytes));
    expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
  });

  test('a file in a message: what is taken and what is not', () {
    pb.MessageAttachment file() => pb.MessageAttachment(
      kind: kFileAttachment,
      media: pb.MessageMedia(
        objectId: 'c/x/y',
        mediaKey: Uint8List(32),
        mimeType: _type,
        sizeBytes: Int64(sealedChatFileSize(kMaxChatFileBytes)),
      ),
      fileName: 'report.pdf',
    );
    expect(validAttachment(file()), isTrue);
    expect(attachmentLine(file(), ''), '📎 report.pdf');
    for (final bad in [
      file()..fileName = '',
      file()..media.mimeType = 'text/html; x',
      file()
        ..media.sizeBytes = Int64(sealedChatFileSize(kMaxChatFileBytes) + 1),
      file()..media.sizeBytes = Int64(kSealedChatFilePart + 1),
      file()..media.objectId = 'x/y/z',
    ]) {
      expect(validAttachment(bad), isFalse);
    }
  });
}
