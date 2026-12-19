import 'dart:async';
import 'dart:math';

import 'package:connectrpc/connect.dart' as connect;
import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../app_build.dart';
import 'auth_token_provider.dart';
import 'connect_error_mapper.dart';
import 'request_session.dart';

final _log = Logger('network.interceptors');

/// Adds a fresh `X-Request-Id` to every call, so backend logs and client
/// error reports can be correlated (the health and logging rule), and the
/// `x-dz-client` capability header (`<platform>/<level>`, see
/// `core/app_build.dart`) so a server floor can tell old builds from new ones,
/// and `x-dz-ticks: 1` so the server fills the verified ticks this build
/// draws. All are set here, outermost and before any auth work, so they are on
/// every call, signed in or not, and on every retry attempt.
final class RequestMetadataInterceptor {
  const RequestMetadataInterceptor({this.platform = clientPlatformName});

  /// The platform word source; tests inject one.
  final String Function() platform;

  static const _uuid = Uuid();

  connect.AnyFn<I, O> call<I extends Object, O extends Object>(
    connect.AnyFn<I, O> next,
  ) {
    return (request) {
      request.headers.set('x-request-id', [_uuid.v4()]);
      request.headers.set(kClientHeader, [clientHeaderValue(platform())]);
      request.headers.set(kTicksHeader, [kTicksValue]);
      return next(request);
    };
  }
}

/// Tells [onServicePaused] when a call fails with connect-dart's HTTP 403
/// fallback (`isServicePausedFailure`), then rethrows unchanged. This is the
/// one place every API call passes, so the root can show the "service paused"
/// screen without any feature screen knowing about it.
final class ServicePausedInterceptor {
  const ServicePausedInterceptor(this._onServicePaused);

  final void Function() _onServicePaused;

  connect.AnyFn<I, O> call<I extends Object, O extends Object>(
    connect.AnyFn<I, O> next,
  ) {
    return (request) async {
      try {
        return await next(request);
      } on connect.ConnectException catch (e) {
        // Report every front-end refusal, including repeats during a
        // health check. Ordinary Connect permission errors stay local.
        if (isServicePausedFailure(e)) _onServicePaused();
        rethrow;
      }
    };
  }
}

/// What [AuthHeadersInterceptor] bound each in-flight request to: the account
/// uid when the request entered the transport, or [_unbound] when no session
/// existed then. Read again by [RequestSessionGuard] before every attempt (a
/// retry re-sends the same request object).
final Expando<Object> _binding = Expando('request session');

/// The [_binding] of a request that entered the transport with no session.
const Object _unbound = _Unbound();

final class _Unbound {
  const _Unbound();
}

/// Attaches the Firebase ID token and the Firebase App Check token to every
/// outgoing call. Both are refreshed lazily by the providers,
/// which cache the underlying platform tokens for their own TTL.
///
/// With [sessionUid] wired, a call is bound at transport entry: to the
/// account signed in when the request enters the interceptor chain (read
/// synchronously, before any await), not when the user acted. After both
/// token fetches the call is refused with [RequestSessionChangedException],
/// and never sent, when the session moved to another account or signed out,
/// or when the ID token is not that account's (the auth SDK answers with
/// whoever is signed in by then). A call that enters with no session is not
/// bound and goes as before.
///
/// Awaits a screen makes before it issues the RPC (e.g. an upload, then
/// CreatePost) are outside this window: the screen-level session binding of
/// the composer, replies and uploads (#788) covers them, and the server
/// already refuses media ids that are not the caller's.
final class AuthHeadersInterceptor {
  const AuthHeadersInterceptor(
    this._authTokens,
    this._appCheckTokens, {
    SessionUidReader? sessionUid,
  }) : _sessionUid = sessionUid;

  final AuthTokenProvider _authTokens;
  final AppCheckTokenProvider _appCheckTokens;
  final SessionUidReader? _sessionUid;

  connect.AnyFn<I, O> call<I extends Object, O extends Object>(
    connect.AnyFn<I, O> next,
  ) {
    return (request) async {
      // Synchronous, before the first await: the account this call is for.
      final reader = _sessionUid;
      final bound = reader?.call();
      if (reader != null) _binding[request] = bound ?? _unbound;
      final idToken = await _authTokens.getIdToken();
      if (idToken != null) {
        request.headers.set('authorization', ['Bearer $idToken']);
      }
      // App Check is enforced server-side in monitor mode at Stage 0:
      // a token fetch failure (e.g. attestation hiccup, App Check not
      // yet warmed up) must not take down every API call. Send the request
      // without the header and let the server decide (accept in monitor
      // mode, reject with APP_CHECK_REQUIRED once enforced) rather than
      // failing it client-side.
      String? appCheckToken;
      try {
        appCheckToken = await _appCheckTokens.getAppCheckToken();
      } catch (e) {
        _log.warning('App Check token fetch failed, sending no header: $e');
      }
      if (appCheckToken != null) {
        request.headers.set('x-firebase-appcheck', [appCheckToken]);
      }
      if (bound != null &&
          (reader?.call() != bound ||
              idToken == null ||
              idTokenUid(idToken) != bound)) {
        throw const RequestSessionChangedException();
      }
      return next(request);
    };
  }
}

/// Re-checks, right before every send (the first attempt and each
/// [RetryInterceptor] retry), that the session is still the account
/// [AuthHeadersInterceptor] bound the call to. Sits innermost, after
/// [RetryInterceptor]: a retry after a switch is refused with
/// [RequestSessionChangedException] and never sent. Unbound calls pass.
///
/// It finds the binding by request object identity: any interceptor placed
/// between [AuthHeadersInterceptor] and this guard must pass the same request
/// object on (never a copy), or the binding is lost (asserted in debug).
final class RequestSessionGuard {
  const RequestSessionGuard(this._sessionUid);

  final SessionUidReader _sessionUid;

  connect.AnyFn<I, O> call<I extends Object, O extends Object>(
    connect.AnyFn<I, O> next,
  ) {
    return (request) async {
      final binding = _binding[request];
      final current = _sessionUid();
      assert(
        binding != null || current == null,
        'A request reached RequestSessionGuard with a session but no binding: '
        'it did not pass AuthHeadersInterceptor as the same object.',
      );
      if (binding is String && current != binding) {
        throw const RequestSessionChangedException();
      }
      return next(request);
    };
  }
}

/// Retries transient failures with jittered exponential backoff, but only for
/// calls the server marked side-effect-free (`Idempotency.noSideEffects` —
/// e.g. GetMe, GetProfile, CheckHandleAvailability). Mutations are never
/// retried automatically: a client-side retry of a write could double it
/// unless it flows through the `idempotency_key` mechanism, which is a
/// deliberate per-call decision, not a transport default (the idempotency rule).
final class RetryInterceptor {
  const RetryInterceptor({
    this.maxAttempts = 3,
    this.baseDelay = const Duration(milliseconds: 200),
  });

  final int maxAttempts;
  final Duration baseDelay;

  static const _retryableCodes = {
    connect.Code.unavailable,
    connect.Code.deadlineExceeded,
    connect.Code.unknown,
  };

  connect.AnyFn<I, O> call<I extends Object, O extends Object>(
    connect.AnyFn<I, O> next,
  ) {
    return (request) async {
      final canRetry =
          request.spec.idempotency == connect.Idempotency.noSideEffects;
      if (!canRetry) {
        return next(request);
      }

      var attempt = 0;
      while (true) {
        attempt++;
        try {
          return await next(request);
        } on connect.ConnectException catch (e) {
          final isLastAttempt = attempt >= maxAttempts;
          if (isLastAttempt || !_retryableCodes.contains(e.code)) {
            rethrow;
          }
          final backoff = baseDelay * pow(2, attempt - 1).toInt();
          final jitter = Duration(milliseconds: Random().nextInt(100));
          // Future.timeout cancels its timer when the signal wins.
          final Future<connect.ConnectException?> aborted = request
              .signal
              .future
              .then<connect.ConnectException?>((e) => e);
          final reason = await aborted.timeout(
            backoff + jitter,
            onTimeout: () => null,
          );
          if (reason != null) throw reason;
          final deadline = request.signal.deadline;
          if (deadline != null && !DateTime.now().isBefore(deadline)) {
            throw connect.ConnectException(
              connect.Code.deadlineExceeded,
              'Retry deadline exceeded',
            );
          }
        }
      }
    };
  }
}
