import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dzeroth/core/speech/speech_pack_downloader.dart';
import 'package:dzeroth/core/speech/speech_pack_store.dart';
import 'package:dzeroth/core/speech/speech_pack_store_io.dart';
import 'package:dzeroth/core/speech/speech_packs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A server that hands out its file in pieces, as told.
typedef Answer = Stream<List<int>> Function();

void main() {
  late Directory dir;
  late FileSpeechPackStore store;
  final content = Uint8List.fromList(List.generate(50000, (i) => i * 7 % 251));
  final zipped = Uint8List.fromList(gzip.encode(content));
  SpeechPack packOf(List<int> zipped, {String id = 'hi-mr-ur'}) => SpeechPack(
    id: id,
    file: '$id.tzf.gz',
    bytes: zipped.length,
    sha256: sha256.convert(zipped).toString(),
  );
  final pack = packOf(zipped);
  final asked = <Uri>[];
  final base = Uri.parse('https://storage.googleapis.com/demo-speech/v1/');

  setUp(() {
    dir = Directory.systemTemp.createTempSync('speech');
    store = FileSpeechPackStore(() async => Directory('${dir.path}/speech'));
    asked.clear();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  SpeechPackDownloader downloader(Answer answer, {int status = 200}) =>
      SpeechPackDownloader(
        store: store,
        base: base,
        client: MockClient.streaming((request, _) async {
          asked.add(request.url);
          return http.StreamedResponse(answer(), status);
        }),
      );
  Stream<List<int>> pieces(List<int> bytes, {int of = 1000}) async* {
    for (var at = 0; at < bytes.length; at += of) {
      yield bytes.sublist(at, (at + of).clamp(0, bytes.length));
      await Future<void>.delayed(Duration.zero);
    }
  }

  StreamMatcher fails(SpeechPackProblem problem) => emitsThrough(
    emitsError(
      isA<SpeechPackException>().having((e) => e.problem, 'problem', problem),
    ),
  );
  List<String> onDisk() => [
    for (final f in dir.listSync(recursive: true).whereType<File>())
      f.uri.pathSegments.last,
  ];

  test(
    'the right bytes are unzipped and kept, and progress ends at 1',
    () async {
      final progress = await downloader(() => pieces(zipped))
          .install(pack)
          .toList();
      expect(progress.last, 1);
      expect(progress, orderedEquals([...progress]..sort()));
      expect(asked, [Uri.parse('${base}hi-mr-ur.tzf.gz')]);
      expect(await store.installed(), {pack.key: content.length});
      expect(await File((await store.locate(pack))!).readAsBytes(), content);
    },
  );

  test('one wrong byte: nothing is kept', () async {
    final wrong = Uint8List.fromList(zipped)..[zipped.length - 3] ^= 1;
    await expectLater(
      downloader(() => pieces(wrong)).install(pack),
      fails(SpeechPackProblem.damaged),
    );
    expect(await store.installed(), isEmpty);
    expect(await store.locate(pack), isNull);
    expect(onDisk(), isEmpty);
  });

  test(
    'an answer that is another file, or endless, is refused early',
    () async {
      var sent = 0;
      Stream<List<int>> endless() async* {
        while (true) {
          yield List.filled(1000, 1);
          sent += 1000;
          await Future<void>.delayed(Duration.zero);
        }
      }

      await expectLater(
        downloader(endless).install(pack),
        fails(SpeechPackProblem.damaged),
      );
      expect(sent, lessThan(pack.bytes + 5000));
      expect(onDisk(), isEmpty);
    },
  );

  test('cut off half-way: nothing stays, and the next try works', () async {
    var tries = 0;
    final d = downloader(() async* {
      if (++tries > 1) {
        yield* pieces(zipped);
        return;
      }
      yield zipped.sublist(0, zipped.length ~/ 2);
      throw http.ClientException('Connection closed');
    });
    await expectLater(d.install(pack), fails(SpeechPackProblem.offline));
    expect(onDisk(), isEmpty);
    await d.install(pack).drain<void>();
    expect(await store.installed(), contains(pack.key));
  });

  test('an answer that ends too soon counts as a lost connection', () async {
    await expectLater(
      downloader(() => pieces(zipped.sublist(0, zipped.length - 10)))
          .install(pack),
      fails(SpeechPackProblem.offline),
    );
    expect(onDisk(), isEmpty);
  });

  test('a refusal by the server is no pack', () async {
    await expectLater(
      downloader(() => pieces(zipped), status: 404).install(pack),
      fails(SpeechPackProblem.offline),
    );
    expect(onDisk(), isEmpty);
  });

  test('a full disk is said as such, and leaves nothing', () async {
    final full = FileSpeechPackStore(
      () async => Directory('${dir.path}/speech'),
      write: (file, bytes) async => throw const FileSystemException(
        'write',
        'x',
        OSError('No space left on device', 28),
      ),
    );
    final d = SpeechPackDownloader(
      store: full,
      base: base,
      client: MockClient.streaming(
        (_, _) async => http.StreamedResponse(pieces(zipped), 200),
      ),
    );
    await expectLater(d.install(pack), fails(SpeechPackProblem.noSpace));
    expect(onDisk(), isEmpty);
  });

  test('two that want one pack share one download', () async {
    final d = downloader(() => pieces(zipped));
    final first = d.install(pack).last;
    await Future<void>.delayed(Duration.zero);
    expect(d.running(pack), isTrue);
    expect(await Future.wait<double>([first, d.install(pack).last]), [1, 1]);
    expect(asked, hasLength(1));
    expect(d.running(pack), isFalse);
  });

  test('nobody watching: it goes on', () async {
    final d = downloader(() => pieces(zipped));
    final sub = d.install(pack).listen((_) {});
    await sub.cancel();
    await d.install(pack).last;
    expect(asked, hasLength(1));
    expect(await store.installed(), contains(pack.key));
  });

  test('stopped, it leaves nothing', () async {
    final d = downloader(() => pieces(zipped, of: 100));
    final failed = expectLater(
      d.install(pack),
      fails(SpeechPackProblem.stopped),
    );
    await Future<void>.delayed(const Duration(milliseconds: 1));
    d.stop(pack);
    await failed;
    expect(onDisk(), isEmpty);
  });

  test('what is here is not asked for again', () async {
    final d = downloader(() => pieces(zipped));
    await d.install(pack).drain<void>();
    expect(await d.install(pack).last, 1);
    expect(asked, hasLength(1));
  });

  test(
    'a newer pack takes the place of the old one, and of no other',
    () async {
      final newer = Uint8List.fromList(gzip.encode(content.sublist(1)));
      var next = zipped;
      final d = downloader(() => pieces(next));
      await d.install(pack).drain<void>();
      await d.install(packOf(zipped, id: 'hi')).drain<void>();
      next = newer;
      await d.install(packOf(newer)).drain<void>();
      expect((await store.installed()).keys, {
        packOf(newer).key,
        packOf(zipped, id: 'hi').key,
      });
    },
  );

  test('a half-written file of an app that was killed is swept away', () async {
    final folder = Directory('${dir.path}/speech')..createSync();
    File('${folder.path}/${pack.key}.part').writeAsBytesSync([1, 2, 3]);
    expect(await store.installed(), isEmpty);
    expect(onDisk(), isEmpty);
  });

  test('a deleted pack is gone', () async {
    await downloader(() => pieces(zipped)).install(pack).drain<void>();
    await store.delete(pack.key);
    await store.delete(pack.key);
    expect(await store.installed(), isEmpty);
  });

  test('stopped on a connection that says nothing more, it ends at once, and '
      'can be started again', () async {
    var asked = 0;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final answer = request.response..contentLength = zipped.length;
      if (asked++ == 0) {
        // The first part, and then silence.
        answer.add(zipped.sublist(0, 200));
        await answer.flush();
        return;
      }
      answer.add(zipped);
      await answer.close();
    });
    final downloads = SpeechPackDownloader(
      store: store,
      base: Uri.parse('http://127.0.0.1:${server.port}/'),
      client: http.Client(),
    );
    final first = expectLater(
      downloads.install(pack),
      fails(SpeechPackProblem.stopped),
    );
    while (asked == 0 || onDisk().isEmpty) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    downloads.stop(pack);
    // Before the first one had time to end: a tap on Cancel, then on Download.
    final again = await downloads
        .install(pack)
        .toList()
        .timeout(const Duration(seconds: 5));
    await first;
    expect(again.last, 1);
    expect(asked, 2);
    expect(await store.installed(), {pack.key: content.length});
    expect(onDisk(), [pack.key]);
  });
}
