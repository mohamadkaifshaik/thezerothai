import 'dart:async';

import 'package:connectrpc/connect.dart' as connect;

import '../../gen/dzeroth/common/v1/common.pb.dart' as common;
import 'auth_token_provider.dart';
import 'connect_error_mapper.dart' show findErrorDetail;
import 'request_session.dart';

/// How long the one forced refresh of a SESSION_ENDED burst may take (fix
/// round ruling 5, N3), so a hung token call never holds every refused call.
/// Past it the refresh counts as failed (security N-L6): the call is still
/// retried once with the SDK's current token, and only a refused retry
/// reports the end.
const kSessionEndedRefreshTimeout = Duration(seconds: 15);

/// True when [error] is the server's session-cut refusal: UNAUTHENTICATED
/// with `ErrorDetail.reason` SESSION_ENDED (any RPC, removal design §3.3).
bool isSessionEndedFailure(connect.ConnectException error) =>
    error.code == connect.Code.unauthenticated &&
    findErrorDetail(error)?.reason ==
        common.ErrorReason.ERROR_REASON_SESSION_ENDED;

/// True when [error] refuses the ID token itself: UNAUTHENTICATED with no
/// reason (an expired or invalid token, for example after the device clock
/// drifted; audit P2-3). App Check's refusal names APP_CHECK_REQUIRED and is
/// not one: a new ID token cannot fix it.
bool isSignInRefusedFailure(connect.ConnectException error) {
  if (error.code != connect.Code.unauthenticated) return false;
  final reason = findErrorDetail(error)?.reason;
  return reason == null ||
      reason == common.ErrorReason.ERROR_REASON_UNSPECIFIED;
}

/// The refusals [SessionEndedInterceptor] answers with one forced refresh and
/// one retry.
bool _isRefreshable(connect.ConnectException error) =>
    isSessionEndedFailure(error) || isSignInRefusedFailure(error);

/// Handles SESSION_ENDED in the one place every call passes (ruling 1 of
/// lane D PR 4; PR 3 security audit L1).
///
/// A REMOTE device removal cuts every session signed in before the
/// remover's re-sign-in. The remover's own stale copies of the old token
/// (calls in flight across the re-sign-in, a background isolate, another
/// tab) are refused too, so the first refusal proves nothing:
///
/// - the ID token is force-refreshed ONCE per burst
///   ([AuthTokenProvider.refreshIdToken]; calls refused while it runs join
///   it, and a call sent before it finished retries without another);
/// - the refused call is retried ONCE, through [AuthHeadersInterceptor]
///   again (it sits inside this one), so it carries the new token. Mutations
///   too: the server refuses before the rate limiter and every handler, so
///   nothing of the call ran;
/// - only a second SESSION_ENDED reports the end
///   ([AuthTokenProvider.reportSessionEnded]). Later calls refused for the
///   same account are not refreshed or retried, but report again, so a
///   sign-out that failed gets another try (the auth bloc drops duplicates
///   while one runs). A successful call, or a call bound to another account,
///   ends the burst;
/// - a forced refresh that fails with [DeadSignInException] (the cut revoked
///   this sign-in's refresh token, H1) is the end too: reported at once, the
///   refusal rethrown, no retry (remover copy fix round 1, R1). The refresh
///   itself never signs out.
///
/// The retry keeps the request-session binding: the call is bound to the
/// account signed in when it entered (read synchronously); if the session
/// moved on during the refresh, the retry is refused locally with
/// [RequestSessionChangedException] and never sent. A call that entered
/// with no session is not retried and reports nothing (nothing to sign out).
///
/// Always on, whatever the flags (brief ruling 5): a SESSION_ENDED answer
/// comes only when the server enforces a cut.
///
/// A plain refusal of the ID token ([isSignInRefusedFailure], audit P2-3)
/// goes the same way: one forced refresh per burst, one retry, and a second
/// refusal signs the account out. It is reported with
/// [AuthTokenProvider.reportSignInRefused], so the sign-in screens say the
/// session ended without naming a device removal. Before this, such a call
/// failed again and again (a drifted clock kept an expired token "fresh")
/// with nothing to recover it.
final class SessionEndedInterceptor {
  SessionEndedInterceptor(this._tokens, this._sessionUid);

  final AuthTokenProvider _tokens;
  final SessionUidReader _sessionUid;

  /// How many forced refreshes finished per account uid.
  final Map<String, int> _refreshesByUid = {};
  final Map<String, Future<bool>> _refreshingByUid = {};

  /// The account whose end this burst already reported.
  String? _endedUid;

  connect.AnyFn<I, O> call<I extends Object, O extends Object>(
    connect.AnyFn<I, O> next,
  ) {
    return (request) async {
      // Synchronous, before the first await: the account of this call.
      final uid = _sessionUid();
      if (_endedUid != null && uid != _endedUid) _endedUid = null;
      final seen = uid == null ? 0 : (_refreshesByUid[uid] ?? 0);
      final connect.Response<I, O> response;
      try {
        response = await next(request);
      } on connect.ConnectException catch (e) {
        if (uid == null || !_isRefreshable(e)) rethrow;
        // If another account signed in while this request was in flight, never
        // refresh or report on the new user's session.
        if (_sessionUid() != uid) throw const RequestSessionChangedException();
        // Already reported for this account: no refresh, no retry, but report
        // again (fix round ruling 3): if that sign-out failed, the user is
        // still signed in and this is its next try; the bloc drops the
        // duplicates while one runs.
        if (_endedUid == uid) {
          _send(uid, e);
          rethrow;
        }
        // Fix round 1, R1 (code M1): a refresh the SDK refused because the
        // sign-in is dead (H1 revoked its refresh token with the cut) is the
        // cut itself: it is reported (the bloc signs out with the removed
        // device's notice) and the refusal is rethrown, with no retry.
        // Stale-token race (n1): a call sent before a dead refresh finished
        // (seen != _refreshesByUid[uid]) skips this and retries once with the
        // SDK's token; that retry is refused again and reports, so it costs one
        // extra request, never a missed end.
        if (seen == (_refreshesByUid[uid] ?? 0) && await _refresh(uid)) {
          final current = _sessionUid();
          if (current == uid || current == null) _report(uid, e);
          rethrow;
        }
        if (_sessionUid() != uid) throw const RequestSessionChangedException();
        return _retry(next, request, uid);
      }
      if (_endedUid == uid) _endedUid = null;
      return response;
    };
  }

  Future<connect.Response<I, O>> _retry<I extends Object, O extends Object>(
    connect.AnyFn<I, O> next,
    connect.Request<I, O> request,
    String uid,
  ) async {
    final connect.Response<I, O> response;
    try {
      response = await next(request);
    } on connect.ConnectException catch (e) {
      if (_isRefreshable(e)) {
        final current = _sessionUid();
        if (current == uid || current == null) _report(uid, e);
      }
      rethrow;
    }
    if (_endedUid == uid) _endedUid = null;
    return response;
  }

  /// Reports [uid]'s end once for this burst.
  void _report(String uid, connect.ConnectException refusal) {
    if (_endedUid == uid) return;
    _endedUid = uid;
    _send(uid, refusal);
  }

  /// A device removal's cut, or a plain refusal of the sign-in: each has its
  /// own report, so the sign-in screens give the right reason.
  void _send(String uid, connect.ConnectException refusal) {
    if (isSessionEndedFailure(refusal)) {
      _tokens.reportSessionEnded(uid);
    } else {
      _tokens.reportSignInRefused(uid);
    }
  }

  /// One forced refresh per [uid] shared by every call of that account refused
  /// while it runs. A failed refresh, or one that takes longer than
  /// [kSessionEndedRefreshTimeout] (security N-L6), is not an answer: the retry
  /// still goes (with whatever token the SDK has) and decides.
  Future<bool> _refresh(String uid) =>
      _refreshingByUid[uid] ??= _runRefresh(uid);

  Future<bool> _runRefresh(String uid) async {
    try {
      await Future.sync(_tokens.refreshIdToken)
          .timeout(kSessionEndedRefreshTimeout);
      return false;
    } on DeadSignInException {
      return true;
    } catch (_) {
      // A failure or the timeout (TimeoutException): the retry decides.
      return false;
    } finally {
      _refreshesByUid[uid] = (_refreshesByUid[uid] ?? 0) + 1;
      _refreshingByUid.remove(uid);
    }
  }
}
