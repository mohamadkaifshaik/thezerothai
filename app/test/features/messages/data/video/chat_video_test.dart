import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dzeroth/features/media/data/video/video_conversion.dart';
import 'package:dzeroth/features/media/data/video/video_source.dart';
import 'package:dzeroth/features/media/domain/image_processor.dart';
import 'package:dzeroth/features/media/domain/processing_cancellation.dart';
import 'package:dzeroth/features/messages/data/video/chat_video_stage_native.dart';
import 'package:dzeroth/features/messages/data/video/device_chat_video_picker.dart';
import 'package:dzeroth/features/messages/domain/chat_file_format.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:dzeroth/features/messages/domain/chat_videos.dart';
import 'package:dzeroth/features/messages/domain/e2ee/sender/message_attachment.dart';
import 'package:dzeroth/gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import 'package:fixnum/fixnum.dart' show Int64;
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/fake_chat_media.dart';

class _Pipeline extends Mock implements PostVideoPipeline {}

class _Processor extends Mock implements ImageProcessor {}

void main() {
  final still = Uint8List.fromList([
    ...pngOf(640, 360),
    ...List.generate(867, (i) => 255 - i % 200),
  ]);
  final film = Uint8List.fromList(
    List.generate(3 * kChatFilePart, (i) => (i * 3 + i ~/ 777) % 251),
  );
  final prepared = PreparedChatVideo(
    video: film,
    poster: still,
    width: 1280,
    height: 720,
    duration: const Duration(seconds: 10),
    blurhash: '',
  );

  late FakeChatMedia media;
  late pb.MessageAttachment attachment;
  late ChatVideoReader reader;

  setUp(() async {
    media = FakeChatMedia();
    final sealed = await media.images.sealParts(
      'video/mp4',
      prepared.length,
      prepared.read,
    );
    media.api.objects['c/x/v'] = Uint8List.fromList([
      for (final p in sealed.pieces) ...p,
    ]);
    attachment = pb.MessageAttachment(
      kind: kVideoAttachment,
      media: sealed.media..objectId = 'c/x/v',
      durationMs: 10000,
      posterBytes: still.length,
    );
    reader = ChatVideoReader(
      media.images,
      const ChatScope.conversation('x'),
      attachment,
    );
  });

  test(
    'read by position: the still, and any stretch, each part once',
    () async {
      expect(reader.length, film.length);
      expect(await reader.poster(), still);
      expect(await reader.read(0, 100), film.sublist(0, 100));
      expect(media.api.ranges, hasLength(1));
      final edge = reader.partEnd(0);
      expect(edge, kChatFilePart - still.length);
      expect(reader.partEnd(edge), edge + kChatFilePart);
      expect(reader.partEnd(film.length - 1), film.length);
      expect(
        await reader.read(edge - 5, edge + 5),
        film.sublist(edge - 5, edge + 5),
      );
      expect(await reader.read(0, film.length), film);
      expect(media.api.ranges, hasLength(4));
    },
  );

  test('a still that would unpack to far more pixels is damaged', () async {
    final bomb = pngOf(60000, 60000);
    final sealed = await media.images.sealParts(
      'video/mp4',
      bomb.length,
      (from, to) async => Uint8List.sublistView(bomb, from, to),
    );
    media.api.objects['c/x/v'] = Uint8List.fromList([
      for (final p in sealed.pieces) ...p,
    ]);
    final video = ChatVideoReader(
      media.images,
      const ChatScope.conversation('x'),
      attachment.deepCopy()
        ..media = (sealed.media..objectId = 'c/x/v')
        ..posterBytes = bomb.length,
    );
    await expectLater(video.poster(), throwsA(isA<ChatImageException>()));
  });

  test('a part that could not be loaded is asked for again', () async {
    final object = media.api.objects.remove('c/x/v')!;
    await expectLater(reader.poster(), throwsA(isA<ChatImageException>()));
    media.api.objects['c/x/v'] = object;
    expect(await reader.poster(), still);
  });

  test('which videos of others are taken', () {
    expect(validAttachment(attachment), isTrue);
    expect(attachmentLine(attachment, ''), '🎬 Video (0:10)');
    for (final bad in [
      attachment.deepCopy()..posterBytes = 0,
      attachment.deepCopy()..posterBytes = kMaxVideoPosterBytes + 1,
      attachment.deepCopy()..durationMs = 0,
      attachment.deepCopy()..media.mimeType = 'video/webm',
      attachment.deepCopy()
        ..media.sizeBytes = Int64(sealedChatFileSize(kMaxChatVideoBytes) + 1),
      attachment.deepCopy()..media.sizeBytes = Int64(500),
    ]) {
      expect(validAttachment(bad), isFalse);
    }
    // The server's limit (backend/internal/messaging/chat_media.go).
    expect(sealedChatFileSize(kMaxChatVideoBytes), 100665984);
  });

  group('the address on this device', () {
    late StagedChatVideo staged;
    late HttpClient client;
    setUp(() async {
      staged = await const LoopbackChatVideoStage().open(reader);
      client = HttpClient();
    });
    tearDown(() async {
      client.close(force: true);
      await staged.close();
    });

    Future<(HttpClientResponse, List<int>)> get(
      Uri uri, {
      String? range,
      String method = 'GET',
    }) async {
      final request = await client.openUrl(method, uri);
      if (range != null) request.headers.set('range', range);
      final response = await request.close();
      return (response, await response.expand((b) => b).toList());
    }

    test('serves the video, and stretches of it, from memory', () async {
      expect(staged.address.host, '127.0.0.1');
      expect(staged.address.path, matches(RegExp(r'^/[0-9a-f]{32}\.mp4$')));
      final (all, bytes) = await get(staged.address);
      expect(all.statusCode, 200);
      expect(all.headers.contentType?.mimeType, 'video/mp4');
      expect(bytes, film);
      final (some, stretch) = await get(
        staged.address,
        range: 'bytes=1048570-1048600',
      );
      expect(some.statusCode, 206);
      expect(
        some.headers.value('content-range'),
        'bytes 1048570-1048600/${film.length}',
      );
      expect(stretch, film.sublist(1048570, 1048601));
      final (tail, end) = await get(staged.address, range: 'bytes=-10');
      expect(tail.statusCode, 206);
      expect(end, film.sublist(film.length - 10));
      final (head, none) = await get(staged.address, method: 'HEAD');
      expect(head.contentLength, film.length);
      expect(none, isEmpty);
      final (past, _) = await get(
        staged.address,
        range: 'bytes=${film.length}-',
      );
      expect(past.statusCode, 416);
    });

    test('answers nothing to who does not know it, and to nobody once it is '
        'closed', () async {
      for (final path in ['/', '/video.mp4', '${staged.address.path}x']) {
        final (response, bytes) = await get(staged.address.replace(path: path));
        expect(response.statusCode, 404);
        expect(bytes, isEmpty);
      }
      final (post, _) = await get(staged.address, method: 'POST');
      expect(post.statusCode, 404);
      await staged.close();
      await expectLater(get(staged.address), throwsA(isA<IOException>()));
    });

    test('a file that cannot be loaded breaks the connection, never a short '
        'video that looks whole', () async {
      media.api.objects.clear();
      await expectLater(get(staged.address), throwsA(isA<HttpException>()));
    });
  });

  group('the picker', () {
    late _Pipeline pipeline;
    late _Processor processor;
    late Directory cache;
    late XFile file;

    setUpAll(() {
      registerFallbackValue(Uint8List(0));
      registerFallbackValue(ImagePurpose.chat);
      registerFallbackValue(ProcessingCancellation());
    });

    setUp(() {
      pipeline = _Pipeline();
      processor = _Processor();
      cache = Directory.systemTemp.createTempSync('picked');
      addTearDown(() => cache.deleteSync(recursive: true));
      file = XFile('${cache.path}/a.mov');
      when(() => pipeline.choose(fromFiles: false))
          .thenAnswer((_) async => file);
      when(
        () => processor.process(
          any(),
          any(),
          cancellation: any(named: 'cancellation'),
        ),
      ).thenAnswer((_) async => testPhoto(1));
    });

    DeviceChatVideoPicker picker({
      String seconds = '71.6',
      Object? fails,
      void Function(ClipEdit edit)? seen,
    }) => DeviceChatVideoPicker(
      processor: () => processor,
      pipeline: pipeline,
      convert: (f, c, {edit = const ClipEdit()}) async {
        seen?.call(edit);
        if (fails != null) throw fails;
        return (
          video: film,
          poster: still,
          metadata: jsonEncode({
            'streams': [
              {'width': 720, 'height': 1280},
            ],
            'format': {'duration': seconds},
          }),
          fullMd5: '',
        );
      },
    );

    test('re-encodes it for a chat', () async {
      late ClipEdit edit;
      var preparing = false;
      final video = (await picker(
        seen: (e) => edit = e,
      ).pick(ProcessingCancellation(), onPreparing: () => preparing = true))!;
      expect(preparing, isTrue);
      expect((edit.maxEdge, edit.bitrate), (1280, 1800000));
      expect((video.width, video.height), (720, 1280));
      expect(video.duration.inMilliseconds, 71600);
      expect(await video.read(890, 910), [
        ...still.sublist(890),
        ...film.sublist(0, 10),
      ]);
    });

    test('nothing picked, cancelled, too long, unreadable', () async {
      Future<Object?> of(DeviceChatVideoPicker p) async {
        try {
          return await p.pick(ProcessingCancellation());
        } on ChatVideoException catch (e) {
          return e.message;
        }
      }

      expect(await of(picker(fails: const ImageProcessingCancelled())), isNull);
      expect(
        await of(picker(seconds: '301.0')),
        'Choose a clip up to 5 minutes.',
      );
      expect(
        await of(picker(fails: const FormatException(unreadableClip))),
        unreadableClip,
      );
      when(() => pipeline.choose(fromFiles: false))
          .thenAnswer((_) async => null);
      expect(await of(picker()), isNull);
    });
  });

  test('a post keeps its own size and rate', () {
    expect(const ClipEdit().maxEdge, 1920);
    expect(
      const ClipEdit(length: Duration(seconds: 20)).bitrate,
      videoBitrateFor(const Duration(seconds: 20)),
    );
    expect(
      encodeClip(
        'i',
        'o',
        web: true,
        edit: DeviceChatVideoPicker.edit,
      ).join(' '),
      allOf(contains('min(1280,iw)'), contains('-maxrate 2016k')),
    );
  });
}
