import 'dart:async';
import 'dart:typed_data';

import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/network/auth_token_provider.dart';
import 'package:dzeroth/core/network/service_paused_cubit.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart' as http_testing;
import 'package:mocktail/mocktail.dart';

class _Auth extends Mock implements AuthTokenProvider {}

class _AppCheck extends Mock implements AppCheckTokenProvider {}

/// A fake network layer under the REAL connect-dart transport.
connect.HttpClient _front(int status, {String? contentType, String body = ''}) {
  return (req) async {
    final headers = connect.Headers();
    if (contentType != null) headers.set('content-type', [contentType]);
    return connect.HttpResponse(
      status,
      headers,
      Stream.value(Uint8List.fromList(body.codeUnits)),
      connect.Headers(),
    );
  };
}

void main() {
  late int paused;

  ApiClient client(connect.HttpClient httpClient) {
    final auth = _Auth();
    final appCheck = _AppCheck();
    when(auth.getIdToken).thenAnswer((_) async => null);
    when(appCheck.getAppCheckToken).thenAnswer((_) async => null);
    return ApiClient(
      baseUrl: 'https://api.example.test',
      authTokens: auth,
      appCheckTokens: appCheck,
      httpClient: httpClient,
      sessionUid: () => null,
      onServicePaused: () => paused++,
    );
  }

  Future<Object?> callGetMe(ApiClient api) async {
    try {
      await guardApiCall(() => api.identity.getMe(identity.GetMeRequest()));
    } on AppException catch (e) {
      return e;
    }
    return null;
  }

  setUp(() => paused = 0);

  group('real connect-dart transport', () {
    test('HTML 403 (Google front end) -> ServicePausedException', () async {
      final e = await callGetMe(
        client(_front(403, contentType: 'text/html', body: '<html>Forbidden')),
      );
      expect(e, isA<ServicePausedException>());
      expect(paused, 1);
    });

    test(
      'empty 403 without a content type -> ServicePausedException',
      () async {
        final e = await callGetMe(client(_front(403)));
        expect(e, isA<ServicePausedException>());
        expect(paused, 1);
      },
    );

    test(
      'a real Connect PERMISSION_DENIED (JSON body) is not paused',
      () async {
        final e = await callGetMe(
          client(
            _front(
              403,
              contentType: 'application/json',
              body: '{"code":"permission_denied","message":"nope"}',
            ),
          ),
        );
        expect(e, isA<AccountRestrictedException>());
        expect(paused, 0);
      },
    );

    test('a transport failure (offline) is a NetworkException', () async {
      final e = await callGetMe(
        client((req) async => throw Exception('XMLHttpRequest error.')),
      );
      expect(e, isA<NetworkException>());
      expect(paused, 0);
    });
  });

  group('ServicePausedCubit', () {
    test('a recheck that still sees 403 stays paused', () async {
      final cubit = ServicePausedCubit(probe: () async => true);
      cubit.markPaused();
      expect(cubit.state, ServicePauseStatus.paused);
      await cubit.recheck();
      expect(cubit.state, ServicePauseStatus.paused);
    });

    test('a recheck that gets an answer lifts the screen', () async {
      final cubit = ServicePausedCubit(probe: () async => false)..markPaused();
      final seen = <ServicePauseStatus>[];
      final sub = cubit.stream.listen(seen.add);
      await cubit.recheck();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(seen, [ServicePauseStatus.checking, ServicePauseStatus.running]);
    });

    test('only a check started after the latest refusal can resume', () async {
      final first = Completer<bool>();
      var calls = 0;
      final cubit = ServicePausedCubit(
        probe: () => ++calls == 1 ? first.future : Future.value(false),
      )..markPaused();
      addTearDown(cubit.close);
      final states = <ServicePauseStatus>[];
      final subscription = cubit.stream.listen(states.add);
      final check = cubit.recheck();
      cubit.markPaused();
      cubit.markPaused();
      expect(cubit.state, ServicePauseStatus.checking);
      first.complete(false);
      await check;
      expect(cubit.state, ServicePauseStatus.paused);
      expect(calls, 1);
      await cubit.recheck();
      expect(cubit.state, ServicePauseStatus.running);
      expect(calls, 2);
      await Future<void>.delayed(Duration.zero);
      await subscription.cancel();
      expect(states, [
        ServicePauseStatus.checking,
        ServicePauseStatus.paused,
        ServicePauseStatus.checking,
        ServicePauseStatus.running,
      ]);
    });

    test('overlapping retries share one pending result', () async {
      final answer = Completer<bool>();
      var calls = 0;
      final cubit = ServicePausedCubit(
        probe: () {
          calls++;
          return answer.future;
        },
      )..markPaused();
      addTearDown(cubit.close);
      final first = cubit.recheck();
      final second = cubit.recheck();
      expect(calls, 1);
      expect(second, same(first));
      answer.complete(false);
      await second;
      expect(cubit.state, ServicePauseStatus.running);
      await cubit.recheck();
      expect(calls, 1);
    });

    test('missing and throwing probes keep the pause visible', () async {
      for (final cubit in [
        ServicePausedCubit(),
        ServicePausedCubit(probe: () => throw StateError('offline')),
      ]) {
        addTearDown(cubit.close);
        cubit.markPaused();
        await cubit.recheck();
        expect(cubit.state, ServicePauseStatus.paused);
      }
    });

    test('closing during a check ignores late results and refusals', () async {
      final answer = Completer<bool>();
      final cubit = ServicePausedCubit(probe: () => answer.future)
        ..markPaused();
      final check = cubit.recheck();
      await cubit.close();
      answer.complete(false);
      await check;
      cubit.markPaused();
      await cubit.recheck();
      expect(cubit.state, ServicePauseStatus.checking);
    });
  });

  group('probeServicePaused', () {
    Future<bool> probe(int status) => probeServicePaused(
      http_testing.MockClient((_) async => http.Response('', status)),
      'https://api.example.test',
    );

    test('only the health handler’s 200 confirms recovery', () async {
      expect(await probe(200), isFalse);
      for (final status in [302, 401, 403, 404, 429, 500, 503]) {
        expect(await probe(status), isTrue, reason: 'HTTP $status');
      }
    });

    test('a network error keeps the screen', () async {
      final r = await probeServicePaused(
        http_testing.MockClient((_) async => throw Exception('offline')),
        'https://api.example.test',
      );
      expect(r, isTrue);
    });
  });
}
