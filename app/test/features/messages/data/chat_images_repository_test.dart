import 'dart:io';
import 'dart:typed_data';

import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/messages/data/chat_images_repository.dart';
import 'package:dzeroth/features/messages/domain/chat_images.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:mocktail/mocktail.dart';

class _Api extends Mock implements ApiClient {}

void main() {
  late HttpServer server;
  late http.Client client;
  late int status;
  late List<(Map<String, String>, List<int>)> got;

  setUp(() async {
    status = 200;
    got = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final body = await request.fold<List<int>>([], (a, b) => a..addAll(b));
      got.add((
        {
          for (final h in ['content-length', 'content-md5', 'authorization'])
            h: ?request.headers.value(h),
        },
        body,
      ));
      request.response.statusCode = status;
      await request.response.close();
    });
    client = IOClient(HttpClient());
  });
  tearDown(() async {
    client.close();
    await server.close(force: true);
  });

  ChatImagesRepository repository() => ChatImagesRepository(
    apiClient: _Api(),
    gate: ServiceFeatureGate(isEnabled: () => true),
    httpClient: client,
  );

  test('the file goes up in pieces that say how far it is, with its exact '
      'length and only the signed headers', () async {
    final body = Uint8List.fromList(List.generate(100000, (i) => i % 251));
    final told = <double>[];
    await repository().put(
      'http://127.0.0.1:${server.port}/o',
      {'Content-MD5': 'abc'},
      Stream.fromIterable([body.sublist(0, 60000), body.sublist(60000)]),
      body.length,
      onProgress: told.add,
    );
    expect(got.single.$2, body);
    expect(got.single.$1, {'content-length': '100000', 'content-md5': 'abc'});
    expect(told.first, 0);
    expect(told.last, 1);
    expect(told, hasLength(5));
    expect(told, [...told]..sort());
  });

  test('one that is there already is sent; a refusal and no network are '
      'told apart', () async {
    Future<void> put(String url) =>
        repository().put(url, {}, Stream.value(Uint8List(10)), 10);
    final url = 'http://127.0.0.1:${server.port}/o';
    status = 412;
    await put(url);
    status = 403;
    await expectLater(put(url), throwsA(isA<ChatImageException>()));
    await server.close(force: true);
    await expectLater(put(url), throwsA(isA<NetworkException>()));
  });

  test('a range asks for exactly its bytes; the whole file in its place is '
      'refused', () async {
    final ranges = <String?>[];
    var partial = true;
    final storage = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => storage.close(force: true));
    storage.listen((request) async {
      ranges.add(request.headers.value('range'));
      request.response
        ..statusCode = partial ? 206 : 200
        ..add([1, 2, 3]);
      await request.response.close();
    });
    final url = 'http://127.0.0.1:${storage.port}/o';
    expect(await repository().get(url, maxBytes: 3, from: 10), [1, 2, 3]);
    partial = false;
    await expectLater(
      repository().get(url, maxBytes: 3, from: 10),
      throwsA(isA<NetworkException>()),
    );
    expect(await repository().get(url, maxBytes: 3), [1, 2, 3]);
    expect(ranges, ['bytes=10-12', 'bytes=10-12', null]);
  });
}
