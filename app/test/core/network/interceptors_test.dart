import 'dart:async';
import 'dart:io' show HttpException, SocketException;

import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/app_build.dart';
import 'package:dzeroth/core/network/auth_token_provider.dart';
import 'package:dzeroth/core/network/http_client_io.dart' show kConnectTimeout;
import 'package:dzeroth/core/network/interceptors.dart';
import 'package:dzeroth/core/network/request_session.dart';
import 'package:dzeroth/core/network/service_paused_cubit.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../support/helpers/session_tokens.dart';

class MockAuthTokenProvider extends Mock implements AuthTokenProvider {}

class MockAppCheckTokenProvider extends Mock implements AppCheckTokenProvider {}

String _android() => 'android';
String _web() => 'web';
String _ios() => 'ios';

connect.UnaryRequest<String, String> _request({
  connect.AbortSignal? signal,
  connect.Idempotency? kind,
}) {
  return connect.UnaryRequest<String, String>(
    connect.Spec<String, String>(
      '/test.Service/Method',
      connect.StreamType.unary,
      () => '',
      () => '',
      idempotency: kind,
    ),
    'https://example.test/test.Service/Method',
    connect.Headers(),
    '',
    signal ?? connect.CancelableSignal(),
  );
}

connect.UnaryResponse<String, String> _echoResponse(
  connect.Request<String, String> request,
) {
  return connect.UnaryResponse<String, String>(
    request.spec,
    connect.Headers(),
    '',
    connect.Headers(),
  );
}

class _Signal extends Mock implements connect.AbortSignal {}

void main() {
  group('DeadlineInterceptor (audit H3)', () {
    // A transport that never answers: it fails only when the signal aborts.
    Future<connect.Response<String, String>> hang(
      connect.Request<String, String> request,
    ) => request.signal.future.then((e) => throw e);

    Matcher deadlineExceeded() => throwsA(
      isA<connect.ConnectException>().having(
        (e) => e.code,
        'code',
        connect.Code.deadlineExceeded,
      ),
    );

    testWidgets('a read that never answers fails after the read timeout', (
      tester,
    ) async {
      final send = const DeadlineInterceptor().call<String, String>(hang);
      final check = expectLater(
        send(_request(kind: connect.Idempotency.noSideEffects)),
        deadlineExceeded(),
      );
      await tester.pump(const Duration(seconds: 30));
      await check;
    });

    testWidgets('a write waits for the longer write timeout', (tester) async {
      final send = const DeadlineInterceptor().call<String, String>(hang);
      var done = false;
      final check = expectLater(
        send(_request()).whenComplete(() => done = true),
        deadlineExceeded(),
      );
      await tester.pump(const Duration(seconds: 30));
      expect(done, isFalse);
      await tester.pump(const Duration(seconds: 10));
      await check;
    });

    testWidgets('a call that answers leaves no timer behind', (tester) async {
      final send = const DeadlineInterceptor().call<String, String>(
        (request) async => _echoResponse(request),
      );
      await send(_request(kind: connect.Idempotency.noSideEffects));
      // testWidgets fails on a pending timer at the end of the test.
    });

    testWidgets('a caller\'s earlier deadline wins', (tester) async {
      final soon = DateTime.now().add(const Duration(seconds: 5));
      final parent = _Signal();
      when(() => parent.future)
          .thenAnswer((_) => Completer<connect.ConnectException>().future);
      when(() => parent.deadline).thenReturn(soon);
      DateTime? seen;
      final send = const DeadlineInterceptor().call<String, String>((
        request,
      ) async {
        seen = request.signal.deadline;
        return _echoResponse(request);
      });
      await send(
        _request(signal: parent, kind: connect.Idempotency.noSideEffects),
      );
      expect(seen, soon);
    });

    // Attestation or the auth SDK can hang; they never see the signal.
    testWidgets('a token that never comes ends with the deadline, and the '
        'call is not sent once it does', (tester) async {
      final auth = MockAuthTokenProvider();
      final appCheck = MockAppCheckTokenProvider();
      final token = Completer<String?>();
      when(auth.getIdToken).thenAnswer((_) => token.future);
      when(appCheck.getAppCheckToken).thenAnswer((_) async => null);
      var sent = 0;
      final send = const DeadlineInterceptor().call<String, String>(
        AuthHeadersInterceptor(auth, appCheck).call((request) async {
          sent++;
          return _echoResponse(request);
        }),
      );
      final check = expectLater(send(_request()), deadlineExceeded());
      await tester.pump(const Duration(seconds: 40));
      await check;
      token.complete('late');
      await tester.pump();
      expect(sent, 0);
    });

    testWidgets('App Check that hangs is sent without', (tester) async {
      final auth = MockAuthTokenProvider();
      final appCheck = MockAppCheckTokenProvider();
      when(auth.getIdToken).thenAnswer((_) async => 'id');
      when(appCheck.getAppCheckToken)
          .thenAnswer((_) => Completer<String?>().future);
      connect.Headers? headers;
      final send = const DeadlineInterceptor().call<String, String>(
        AuthHeadersInterceptor(auth, appCheck).call((request) async {
          headers = request.headers;
          return _echoResponse(request);
        }),
      );
      final done = send(_request());
      await tester.pump(kAppCheckTokenTimeout);
      await done;
      expect(headers!['x-firebase-appcheck'], isNull);
      expect(headers!['authorization'], 'Bearer id');
    });
  });

  for (final (reason, calls) in [
    (common.ErrorReason.ERROR_REASON_DEGRADED_MODE, 1),
    (common.ErrorReason.ERROR_REASON_UNSPECIFIED, 3),
  ]) {
    testWidgets('an UNAVAILABLE read with $reason is sent $calls times', (
      tester,
    ) async {
      var sent = 0;
      final send = const RetryInterceptor().call<String, String>((_) async {
        sent++;
        throw connect.ConnectException(
          connect.Code.unavailable,
          'x',
          details: [
            connect.ErrorDetail(
              'dzeroth.common.v1.ErrorDetail',
              common.ErrorDetail(reason: reason).writeToBuffer(),
            ),
          ],
        );
      });
      final check = expectLater(
        send(_request(kind: connect.Idempotency.noSideEffects)),
        throwsA(isA<connect.ConnectException>()),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await check;
      expect(sent, calls);
    });
  }

  // The client hands these on as they are, not as a ConnectException: a phone
  // changing networks, a kept-alive connection the server had closed.
  for (final (name, dropped, calls) in <(String, Object, int)>[
    ('a socket error', const SocketException('Connection reset by peer'), 3),
    (
      'a closed connection',
      const HttpException('Connection closed before full header was received'),
      3,
    ),
    ('a changed session', const RequestSessionChangedException(), 1),
    ('a fault of ours', StateError('bug'), 1),
  ]) {
    testWidgets('a read that ends in $name is sent $calls times', (
      tester,
    ) async {
      var sent = 0;
      final send = const RetryInterceptor().call<String, String>((_) async {
        sent++;
        throw dropped;
      });
      final check = expectLater(
        send(_request(kind: connect.Idempotency.noSideEffects)),
        throwsA(same(dropped)),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      await check;
      expect(sent, calls);
    });
  }

  testWidgets('a read that waited long for a connection is not sent again', (
    tester,
  ) async {
    // Wi-Fi with no internet behind it: every attempt ends at the connection
    // timeout, and "No connection" should not come after three of them.
    var now = DateTime.now();
    var sent = 0;
    final send = RetryInterceptor(now: () => now)
        .call<String, String>((_) async {
          sent++;
          now = now.add(kConnectTimeout);
          throw const SocketException('Connection timed out');
        });
    final check = expectLater(
      send(_request(kind: connect.Idempotency.noSideEffects)),
      throwsA(isA<SocketException>()),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await check;
    expect(sent, 1);
  });

  testWidgets('a write whose connection drops is sent once', (tester) async {
    var sent = 0;
    final send = const RetryInterceptor().call<String, String>((_) async {
      sent++;
      throw const SocketException('Connection reset by peer');
    });
    await expectLater(
      send(_request(kind: connect.Idempotency.idempotent)),
      throwsA(isA<SocketException>()),
    );
    expect(sent, 1);
  });

  testWidgets('elapsed deadline stops dispatch before the signal fires', (
    tester,
  ) async {
    final signal = _Signal();
    when(() => signal.future)
        .thenAnswer((_) => Completer<connect.ConnectException>().future);
    when(
      () => signal.deadline,
    ).thenReturn(DateTime.now().toUtc().subtract(const Duration(seconds: 1)));
    var calls = 0;
    final send = const RetryInterceptor().call<String, String>((_) async {
      calls++;
      throw connect.ConnectException(connect.Code.unavailable, 'offline');
    });
    final check = expectLater(
      send(_request(signal: signal, kind: connect.Idempotency.noSideEffects)),
      throwsA(
        isA<connect.ConnectException>().having(
          (e) => e.code,
          'code',
          connect.Code.deadlineExceeded,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await check;
    expect(calls, 1);
  });
  for (final read in [true, false]) {
    testWidgets(
      read ? 'cancel releases sleeping retry' : 'writes remain single attempt',
      (tester) async {
        final signal = connect.CancelableSignal();
        var calls = 0;
        final send = const RetryInterceptor(baseDelay: Duration(minutes: 1))
            .call<String, String>((_) async {
              calls++;
              throw connect.ConnectException(
                connect.Code.unavailable,
                'offline',
              );
            });
        final result = expectLater(
          send(
            _request(
              signal: signal,
              kind: read
                  ? connect.Idempotency.noSideEffects
                  : connect.Idempotency.idempotent,
            ),
          ),
          throwsA(
            isA<connect.ConnectException>().having(
              (e) => e.code,
              'code',
              read ? connect.Code.canceled : connect.Code.unavailable,
            ),
          ),
        );
        await tester.pump();
        signal.cancel();
        await tester.pump();
        await result;
        expect(calls, 1);
      },
    );
  }
  group('ServicePausedInterceptor', () {
    test('every front-end refusal invalidates an older health check', () async {
      final answer = Completer<bool>();
      final cubit = ServicePausedCubit(probe: () => answer.future);
      addTearDown(cubit.close);
      final interceptor = ServicePausedInterceptor(cubit.markPaused);
      final refusal = connect.ConnectException(
        connect.Code.permissionDenied,
        'HTTP 403',
      );
      final blocked = interceptor.call<String, String>(
        (_) async => throw refusal,
      );

      await expectLater(blocked(_request()), throwsA(same(refusal)));
      expect(cubit.state, ServicePauseStatus.paused);
      final check = cubit.recheck();
      await expectLater(blocked(_request()), throwsA(same(refusal)));
      answer.complete(false);
      await check;
      expect(cubit.state, ServicePauseStatus.paused);
    });

    test('ordinary authorization failures leave the pause unchanged', () async {
      final cubit = ServicePausedCubit(probe: () async => false);
      addTearDown(cubit.close);
      final interceptor = ServicePausedInterceptor(cubit.markPaused);
      final denied = connect.ConnectException(
        connect.Code.permissionDenied,
        'restricted',
      );
      final call = interceptor.call<String, String>((_) async => throw denied);
      await expectLater(call(_request()), throwsA(same(denied)));
      expect(cubit.state, ServicePauseStatus.running);
      cubit.markPaused();
      await expectLater(call(_request()), throwsA(same(denied)));
      expect(cubit.state, ServicePauseStatus.paused);
    });
  });

  group('RequestMetadataInterceptor capability header', () {
    Future<connect.Request<String, String>> send(
      RequestMetadataInterceptor interceptor,
    ) async {
      connect.Request<String, String>? captured;
      await interceptor.call<String, String>((request) async {
        captured = request;
        return _echoResponse(request);
      })(_request());
      return captured!;
    }

    // No session and no auth interceptor in this chain: the header does not
    // depend on sign-in.
    test(
      'every request carries x-dz-client with the platform and level',
      () async {
        final sent = await send(
          const RequestMetadataInterceptor(platform: _android),
        );
        expect(sent.headers['x-dz-client'], 'android/$kClientLevel');
      },
    );

    test('the platform word is web, android or ios with its level', () async {
      expect(
        (await send(const RequestMetadataInterceptor(platform: _web)))
            .headers['x-dz-client'],
        'web/$kClientLevel',
      );
      expect(
        (await send(const RequestMetadataInterceptor(platform: _ios)))
            .headers['x-dz-client'],
        'ios/0',
      );
    });

    test('adds only x-request-id, x-dz-client and x-dz-ticks', () async {
      final sent = await send(
        const RequestMetadataInterceptor(platform: _android),
      );
      final names = {for (final e in sent.headers.entries) e.name};
      expect(names, {'x-request-id', 'x-dz-client', 'x-dz-ticks'});
    });

    // The server fills the verified ticks only for a build that says it
    // draws them; an old build without the header gets none.
    test('every request carries x-dz-ticks: 2', () async {
      for (final platform in [_android, _web, _ios]) {
        final sent = await send(RequestMetadataInterceptor(platform: platform));
        expect(sent.headers['x-dz-ticks'], '2');
      }
    });

    test('a retried request still carries both on every attempt', () async {
      final seen = <(String?, String?)>[];
      var attempts = 0;
      final chain = const RequestMetadataInterceptor(platform: _android)
          .call<String, String>(
            const RetryInterceptor(baseDelay: Duration.zero)
                .call<String, String>((request) async {
                  seen.add((
                    request.headers['x-dz-client'],
                    request.headers['x-dz-ticks'],
                  ));
                  if (++attempts < 3) {
                    throw connect.ConnectException(
                      connect.Code.unavailable,
                      'unavailable',
                    );
                  }
                  return _echoResponse(request);
                }),
          );
      final request = connect.UnaryRequest<String, String>(
        connect.Spec<String, String>(
          '/test.Service/Method',
          connect.StreamType.unary,
          () => '',
          () => '',
          idempotency: connect.Idempotency.noSideEffects,
        ),
        'https://example.test/test.Service/Method',
        connect.Headers(),
        '',
        connect.CancelableSignal(),
      );

      await chain(request);

      expect(seen, List.filled(3, ('android/$kClientLevel', '2')));
    });
  });

  group('AuthHeadersInterceptor', () {
    late MockAuthTokenProvider authTokens;
    late MockAppCheckTokenProvider appCheckTokens;

    setUp(() {
      authTokens = MockAuthTokenProvider();
      appCheckTokens = MockAppCheckTokenProvider();
    });

    test(
      'attaches both the ID token and the App Check token when available',
      () async {
        when(() => authTokens.getIdToken()).thenAnswer((_) async => 'id-token');
        when(() => appCheckTokens.getAppCheckToken())
            .thenAnswer((_) async => 'app-check-token');

        final interceptor = AuthHeadersInterceptor(authTokens, appCheckTokens);
        connect.Request<String, String>? captured;
        final wrapped = interceptor.call<String, String>((request) async {
          captured = request;
          return _echoResponse(request);
        });

        await wrapped(_request());

        expect(captured!.headers['authorization'], 'Bearer id-token');
        expect(captured!.headers['x-firebase-appcheck'], 'app-check-token');
      },
    );

    test('still makes the call with no App Check header (rather than failing '
        'it) when the App Check token fetch throws', () async {
      when(() => authTokens.getIdToken()).thenAnswer((_) async => 'id-token');
      when(() => appCheckTokens.getAppCheckToken())
          .thenThrow(Exception('attestation failed'));

      final interceptor = AuthHeadersInterceptor(authTokens, appCheckTokens);
      connect.Request<String, String>? captured;
      var called = false;
      final wrapped = interceptor.call<String, String>((request) async {
        called = true;
        captured = request;
        return _echoResponse(request);
      });

      await wrapped(_request());

      expect(called, isTrue);
      expect(captured!.headers['authorization'], 'Bearer id-token');
      expect(captured!.headers.get('x-firebase-appcheck'), isNull);
    });

    test('a request sent again carries no header of its first try', () async {
      when(() => authTokens.getIdToken()).thenAnswer((_) async => null);
      when(() => appCheckTokens.getAppCheckToken())
          .thenAnswer((_) async => null);
      final again = _request()
        ..headers.set('authorization', ['Bearer old'])
        ..headers.set('x-firebase-appcheck', ['old']);
      await AuthHeadersInterceptor(
        authTokens,
        appCheckTokens,
      ).call<String, String>((r) async => _echoResponse(r))(again);
      expect(again.headers.get('authorization'), isNull);
      expect(again.headers.get('x-firebase-appcheck'), isNull);
    });

    test('does not set the Authorization header when signed out', () async {
      when(() => authTokens.getIdToken()).thenAnswer((_) async => null);
      when(() => appCheckTokens.getAppCheckToken())
          .thenAnswer((_) async => 'app-check-token');

      final interceptor = AuthHeadersInterceptor(authTokens, appCheckTokens);
      connect.Request<String, String>? captured;
      final wrapped = interceptor.call<String, String>((request) async {
        captured = request;
        return _echoResponse(request);
      });

      await wrapped(_request());

      expect(captured!.headers.get('authorization'), isNull);
    });

    test('a token of another account than the session refuses the call '
        'without calling next', () async {
      when(() => authTokens.getIdToken())
          .thenAnswer((_) async => idTokenFor('uid-b'));
      when(() => appCheckTokens.getAppCheckToken())
          .thenAnswer((_) async => 'app-check-token');

      final interceptor = AuthHeadersInterceptor(
        authTokens,
        appCheckTokens,
        sessionUid: () => 'uid-a',
      );
      var called = false;
      final wrapped = interceptor.call<String, String>((request) async {
        called = true;
        return _echoResponse(request);
      });

      await expectLater(
        wrapped(_request()),
        throwsA(isA<RequestSessionChangedException>()),
      );
      expect(called, isFalse);
    });

    test('a token of the session account is attached as before', () async {
      when(() => authTokens.getIdToken())
          .thenAnswer((_) async => idTokenFor('uid-a'));
      when(() => appCheckTokens.getAppCheckToken())
          .thenAnswer((_) async => 'app-check-token');

      final interceptor = AuthHeadersInterceptor(
        authTokens,
        appCheckTokens,
        sessionUid: () => 'uid-a',
      );
      connect.Request<String, String>? captured;
      final wrapped = interceptor.call<String, String>((request) async {
        captured = request;
        return _echoResponse(request);
      });

      await wrapped(_request());

      expect(
        captured!.headers['authorization'],
        'Bearer ${idTokenFor('uid-a')}',
      );
      expect(captured!.headers['x-firebase-appcheck'], 'app-check-token');
    });
  });

  group('RequestSessionGuard', () {
    connect.AnyFn<String, String> sink(void Function() onSend) =>
        (request) async {
          onSend();
          return _echoResponse(request);
        };

    test('asserts when a session exists but the request carries no binding '
        '(it skipped AuthHeadersInterceptor)', () async {
      var sent = 0;
      final guarded = RequestSessionGuard(() => 'uid-a')
          .call<String, String>(sink(() => sent++));

      await expectLater(guarded(_request()), throwsA(isA<AssertionError>()));
      expect(sent, 0);
    });

    test('passes a request bound to the current session, and one that '
        'entered with no session even after a sign-in', () async {
      final authTokens = MockAuthTokenProvider();
      final appCheckTokens = MockAppCheckTokenProvider();
      when(() => appCheckTokens.getAppCheckToken())
          .thenAnswer((_) async => null);
      var sent = 0;
      // The session the guard sees: uid-a throughout.
      final guarded = RequestSessionGuard(() => 'uid-a')
          .call<String, String>(sink(() => sent++));

      when(() => authTokens.getIdToken())
          .thenAnswer((_) async => idTokenFor('uid-a'));
      await AuthHeadersInterceptor(
        authTokens,
        appCheckTokens,
        sessionUid: () => 'uid-a',
      ).call<String, String>(guarded)(_request());
      expect(sent, 1);

      // Entered with no session (signed out at entry): unbound, never
      // refused and never asserted, whoever signs in afterwards.
      when(() => authTokens.getIdToken()).thenAnswer((_) async => null);
      await AuthHeadersInterceptor(
        authTokens,
        appCheckTokens,
        sessionUid: () => null,
      ).call<String, String>(guarded)(_request());
      expect(sent, 2);
    });
  });
}
