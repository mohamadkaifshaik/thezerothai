import 'dart:typed_data';

import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/media/data/upload/media_repository.dart';
import 'package:dzeroth/features/media/data/upload/video_parts.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/media/v1/media.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../../../support/fakes/fake_transport.dart';
import '../../../../support/fixtures/media_fixtures.dart';
import '../../../../support/fixtures/posts_fixtures.dart';

const _create = '/dzeroth.media.v1.MediaService/CreateUpload';
const _finalize = '/dzeroth.media.v1.MediaService/FinalizeUpload';

void main() {
  late FakeTransport transport;
  late Object Function(String procedure, Object input) answer;
  connect.Headers Function(String procedure, Object input)? responseHeaders;
  late List<Object> requests;
  late List<http.BaseRequest> puts;
  late int putStatus;
  late bool enabled;
  late int disabledCalls;
  late List<Object> reported;
  late MediaRepository repo;
  var putThrows = false;

  setUp(() {
    enabled = true;
    putStatus = 200;
    putThrows = false;
    requests = [];
    puts = [];
    disabledCalls = 0;
    reported = [];
    responseHeaders = null;
    answer = (_, _) => throw StateError('unscripted');
    transport = FakeTransport(
      (procedure, input) async {
        requests.add(input);
        final r = answer(procedure, input);
        if (r is Exception) throw r;
        return r;
      },
      responseHeaders: (procedure, input) =>
          responseHeaders?.call(procedure, input) ?? connect.Headers(),
    );
    repo = MediaRepository(
      apiClient: ApiClient.withTransport(transport),
      httpClient: MockClient((request) async {
        puts.add(request);
        if (putThrows) throw http.ClientException('socket closed');
        return http.Response('', putStatus);
      }),
      isMediaEnabled: () => enabled,
      onFeatureDisabled: () => disabledCalls++,
      onUnexpectedError: (error, _) => reported.add(error),
    );
  });

  group('createUpload', () {
    test('scheduled photos require server confirmation before PUT', () async {
      answer = (_, _) => pb.CreateUploadResponse(targets: [uploadTarget('m1')]);
      await expectLater(
        repo.createUpload(
          idempotencyKey: 'k',
          purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
          scheduled: true,
          images: [fakeProcessed('a')],
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(transport.calledOptions.single?.headers?['X-Dz-Scheduled'], '1');
      expect(puts, isEmpty);
    });

    for (final headerName in ['X-Dz-Scheduled', 'x-dz-scheduled']) {
      test(
        'scheduled photos succeed when server confirms via $headerName',
        () async {
          answer = (_, _) =>
              pb.CreateUploadResponse(targets: [uploadTarget('m1')]);
          responseHeaders = (_, _) => connect.Headers()..[headerName] = '1';
          final targets = await repo.createUpload(
            idempotencyKey: 'k',
            purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
            scheduled: true,
            images: [fakeProcessed('a')],
          );
          expect(targets.single.mediaId, 'm1');
          expect(
            transport.calledOptions.single?.headers?['X-Dz-Scheduled'],
            '1',
          );
        },
      );
    }

    test('sends sizes, types and md5 and returns the targets', () async {
      answer = (_, _) => pb.CreateUploadResponse(targets: [uploadTarget('m1')]);

      final targets = await repo.createUpload(
        idempotencyKey: 'k',
        purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
        images: [fakeProcessed('a')],
      );

      expect(targets.single.mediaId, 'm1');
      final sent = requests.single as pb.CreateUploadRequest;
      expect(sent.idempotencyKey, 'k');
      expect(sent.purpose, pb.MediaPurpose.MEDIA_PURPOSE_POST);
      final item = sent.items.single;
      expect(item.contentType, 'image/jpeg');
      expect(item.fullSizeBytes.toInt(), 40);
      expect(item.thumbSizeBytes.toInt(), fakeProcessed('a').thumbBytes.length);
      expect(item.fullMd5, 'full-a');
      expect(item.width, 800);
    });

    test('a video in parts sends the part MD5s and CRC32C, no whole-file '
        'MD5', () async {
      answer = (_, _) => pb.CreateUploadResponse(
        targets: [
          uploadTarget('m1')
            ..fullParts.addAll([pb.SignedUpload(), pb.SignedUpload()]),
        ],
      );
      const parts = VideoParts(md5s: ['p0', 'p1'], crc32c: 'crc');

      final targets = await repo.createUpload(
        idempotencyKey: 'k',
        purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
        images: [fakeProcessed('a')],
        parts: [parts],
      );

      expect(targets.single.fullParts, hasLength(2));
      final item = (requests.single as pb.CreateUploadRequest).items.single;
      expect(item.fullMd5, isEmpty);
      expect(item.fullPartMd5s, ['p0', 'p1']);
      expect(item.fullCrc32c, 'crc');
    });

    test('a response whose part URLs do not match the parts is refused '
        'and reported', () async {
      answer = (_, _) => pb.CreateUploadResponse(
        targets: [uploadTarget('m1')..fullParts.add(pb.SignedUpload())],
      );

      await expectLater(
        repo.createUpload(
          idempotencyKey: 'k',
          purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
          images: [fakeProcessed('a')],
          parts: [
            const VideoParts(md5s: ['p0', 'p1'], crc32c: 'crc'),
          ],
        ),
        throwsA(isA<UnknownApiException>()),
      );
      expect(reported, hasLength(1));
    });

    test('flag off: no RPC is sent', () async {
      enabled = false;

      await expectLater(
        repo.createUpload(
          idempotencyKey: 'k',
          purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
          images: [fakeProcessed()],
        ),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(transport.calledProcedures, isEmpty);
    });

    test(
      'a RATE_LIMITED answer is thrown and does not block the next call',
      () async {
        answer = (_, _) => serverError(
          connect.Code.resourceExhausted,
          common.ErrorReason.ERROR_REASON_RATE_LIMITED,
          metadata: {'limit': 'post_create_minute'},
        );

        await expectLater(
          repo.createUpload(
            idempotencyKey: 'k',
            purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
            images: [fakeProcessed()],
          ),
          throwsA(isA<RateLimitedException>()),
        );

        await expectLater(
          repo.createUpload(
            idempotencyKey: 'k',
            purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
            images: [fakeProcessed()],
          ),
          throwsA(isA<RateLimitedException>()),
        );
        expect(requests, hasLength(2));
      },
    );

    test('server FEATURE_DISABLED asks the app to refresh the flags', () async {
      answer = (_, _) => serverError(
        connect.Code.failedPrecondition,
        common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
        metadata: {'feature': 'media'},
      );

      await expectLater(
        repo.createUpload(
          idempotencyKey: 'k',
          purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
          images: [fakeProcessed()],
        ),
        throwsA(isA<FeatureDisabledException>()),
      );
      expect(disabledCalls, 1);
    });

    test('a target count that does not match is an unexpected error', () async {
      answer = (_, _) => pb.CreateUploadResponse();

      await expectLater(
        repo.createUpload(
          idempotencyKey: 'k',
          purpose: pb.MediaPurpose.MEDIA_PURPOSE_POST,
          images: [fakeProcessed()],
        ),
        throwsA(isA<UnknownApiException>()),
      );
      expect(reported, hasLength(1), reason: 'reported exactly once');
    });
  });

  group('putObject', () {
    test('streams a large body and reports the bytes sent', () async {
      final target = uploadTarget('m1').full;
      final bytes = Uint8List.fromList(
        List.generate(200 * 1024, (i) => i % 251),
      );
      final sent = <int>[];

      await repo.putObject(target, bytes, onSent: sent.add);

      final request = puts.single as http.Request;
      expect(request.bodyBytes, bytes);
      expect(request.contentLength, bytes.length);
      expect(request.headers['Content-MD5'], 'md5-m1');
      expect(sent.length, greaterThan(1));
      expect(sent, orderedEquals([...sent]..sort()));
      expect(sent.last, bytes.length);
    });

    test(
      'PUTs the bytes with exactly the signed headers and no auth',
      () async {
        final target = uploadTarget('m1').full;

        await repo.putObject(target, Uint8List.fromList([1, 2, 3]));

        final request = puts.single as http.Request;
        expect(request.method, 'PUT');
        expect(request.url.toString(), target.url);
        expect(request.bodyBytes, [1, 2, 3]);
        expect(request.headers['Content-MD5'], 'md5-m1');
        expect(request.headers['x-goog-content-length-range'], '0,2097152');
        expect(request.headers['x-goog-if-generation-match'], '0');
        expect(
          request.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('authorization')),
        );
        expect(
          request.headers.keys.map((k) => k.toLowerCase()),
          isNot(contains('x-firebase-appcheck')),
        );
      },
    );

    test(
      'a 412 (create-only: the first PUT already landed) is success',
      () async {
        putStatus = 412;

        await repo.putObject(uploadTarget('m1').full, Uint8List(1));

        expect(puts, hasLength(1));
        expect(reported, isEmpty);
      },
    );

    test('a 403 (expired URL) is a refusal, not reported', () async {
      putStatus = 403;

      await expectLater(
        repo.putObject(uploadTarget('m1').full, Uint8List(1)),
        throwsA(
          isA<StorageRefusedException>().having((e) => e.status, 'status', 403),
        ),
      );
      expect(reported, isEmpty);
    });

    test('another 4xx is a refusal and is reported', () async {
      putStatus = 400;

      await expectLater(
        repo.putObject(uploadTarget('m1').full, Uint8List(1)),
        throwsA(isA<StorageRefusedException>()),
      );
      expect(reported, hasLength(1));
    });

    test('a 5xx is a transient UnknownApiException, reported', () async {
      putStatus = 503;

      await expectLater(
        repo.putObject(uploadTarget('m1').full, Uint8List(1)),
        throwsA(isA<UnknownApiException>()),
      );
      expect(reported, hasLength(1));
    });

    test('a dropped connection is a NetworkException', () async {
      putThrows = true;

      await expectLater(
        repo.putObject(uploadTarget('m1').full, Uint8List(1)),
        throwsA(isA<NetworkException>()),
      );
    });
  });

  group('finalizeUpload', () {
    test('sends media ids and blurhashes, returns the results', () async {
      answer = (_, _) =>
          pb.FinalizeUploadResponse(results: [readyResult('m1')]);

      final results = await repo.finalizeUpload(
        idempotencyKey: 'f1',
        items: const [FinalizeRequestItem(mediaId: 'm1', blurhash: 'LEHV')],
      );

      expect(results.single.status, pb.MediaStatus.MEDIA_STATUS_READY);
      final sent = requests.single as pb.FinalizeUploadRequest;
      expect(sent.idempotencyKey, 'f1');
      expect(sent.items.single.blurhash, 'LEHV');
      expect(transport.calledProcedures, [_finalize]);
      expect(_create, isNotEmpty);
    });
  });
}
