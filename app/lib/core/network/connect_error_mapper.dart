import 'package:connectrpc/connect.dart' as connect;

import '../../gen/dzeroth/common/v1/common.pb.dart' as common;
import '../crypto/mls_pair.dart';
import 'app_exception.dart';
import 'request_session.dart';

/// Converts a [connect.ConnectException] (or any other error thrown while
/// making a call) into a typed [AppException] the UI can branch on.
///
/// Branches on `dzeroth.common.v1.ErrorDetail.reason`, never on the message
/// text (see `common.proto`).
AppException mapConnectError(Object error) {
  // Refused client-side, never sent: the account changed while the call
  // waited for its tokens. The session-ended type, with its existing copy;
  // never the retryable NetworkException below.
  if (error is RequestSessionChangedException) {
    return const UnauthenticatedException(
      'Your session expired. Please sign in again.',
    );
  }
  // Any other error (a web fetch failure, a socket error, a bug) is treated as
  // a failed connection, and never shows its own text (audit P2-2): the
  // message is shown as-is by some screens.
  if (error is! connect.ConnectException) {
    return const NetworkException(kNetworkFailureMessage);
  }

  final detail = _findErrorDetail(error);
  if (detail != null) {
    final message = detail.hasMessage() ? detail.message : error.message;
    final retryAfter = detail.hasRetryAfter()
        ? Duration(
            seconds: detail.retryAfter.seconds.toInt(),
            microseconds: detail.retryAfter.nanos ~/ 1000,
          )
        : null;
    // UNAVAILABLE with no reason but a retry_after: FinalizeUpload's "image
    // checks are temporarily unavailable" or "the subscription could not be
    // checked" when the metadata says so, else a
    // write that lost a race in the database, worth sending again. A plain
    // UNAVAILABLE (cold start, network blip) carries no ErrorDetail and is a
    // NetworkException below.
    if (error.code == connect.Code.unavailable &&
        detail.reason == common.ErrorReason.ERROR_REASON_UNSPECIFIED &&
        retryAfter != null) {
      return switch (detail.metadata['unavailable']) {
        'image_checks' => ScreeningUnavailableException(
          message,
          retryAfter: retryAfter,
        ),
        'subscription' => SubscriptionCheckUnavailableException(
          message,
          retryAfter: retryAfter,
        ),
        _ => NetworkException(kServerBusyMessage, retryAfter: retryAfter),
      };
    }
    switch (detail.reason) {
      case common.ErrorReason.ERROR_REASON_VALIDATION:
        return ValidationException(message, field: detail.metadata['field']);
      case common.ErrorReason.ERROR_REASON_RATE_LIMITED:
        return RateLimitedException(
          message,
          retryAfter: retryAfter,
          limitName: detail.metadata['limit'] ?? detail.metadata['limit_name'],
        );
      case common.ErrorReason.ERROR_REASON_QUOTA_EXCEEDED:
        return QuotaExceededException(
          message,
          quota: detail.metadata['quota'],
          retryAfter: retryAfter,
        );
      case common.ErrorReason.ERROR_REASON_DEGRADED_MODE:
        return DegradedModeException(message, retryAfter: retryAfter);
      case common.ErrorReason.ERROR_REASON_APP_CHECK_REQUIRED:
        return AppCheckRequiredException(message);
      case common.ErrorReason.ERROR_REASON_PROFILE_REQUIRED:
        return ProfileRequiredException(message, fromServerReason: true);
      case common.ErrorReason.ERROR_REASON_EMAIL_NOT_VERIFIED:
        return EmailNotVerifiedException(message);
      case common.ErrorReason.ERROR_REASON_HANDLE_TAKEN:
        return HandleTakenException(message);
      case common.ErrorReason.ERROR_REASON_LIMIT_REACHED:
        // The handle cooldown names the limit under `quota`; the graph cap and the scheduling limits
        // (`scheduled_pending`, `scheduled_window`) use `limit`.
        return LimitReachedException(
          message,
          quota: detail.metadata['quota'] ?? detail.metadata['limit'],
          retryAfter: retryAfter,
          choiceIndex: int.tryParse(detail.metadata['choice'] ?? ''),
          max: int.tryParse(detail.metadata['max'] ?? ''),
        );
      case common.ErrorReason.ERROR_REASON_MEDIA_NOT_READY:
        return MediaNotReadyException(
          message,
          mediaId: detail.metadata['media_id'],
        );
      case common.ErrorReason.ERROR_REASON_IDEMPOTENCY_KEY_REUSED:
        return IdempotencyKeyReusedException(message);
      case common.ErrorReason.ERROR_REASON_ACCOUNT_RESTRICTED:
        final restriction = AccountRestriction.fromWire(
          detail.metadata['restriction'],
        );
        return AccountRestrictedException(
          message,
          restriction: restriction,
          until: restriction == null
              ? null
              : DateTime.tryParse(detail.metadata['until'] ?? '')?.toUtc(),
        );
      case common.ErrorReason.ERROR_REASON_MODERATION_CONFLICT:
        return ModerationConflictException(
          message,
          ModerationConflict.fromWire(detail.metadata['conflict']),
        );
      // Added in the graph slice: the caller blocks the
      // target (e.g. Follow) — unblock first, never auto-unblocked.
      case common.ErrorReason.ERROR_REASON_TARGET_BLOCKED:
        return TargetBlockedException(message);
      // The server feature flag is off for this caller (or the
      // RPC isn't built yet, e.g. follow requests). Clients hide the feature
      // and refresh GetMe.enabled_features; never retry.
      case common.ErrorReason.ERROR_REASON_FEATURE_DISABLED:
        final feature = detail.metadata['feature'];
        return FeatureDisabledException(
          message,
          feature: (feature == null || feature.isEmpty) ? null : feature,
          updateRequired: detail.metadata['update_required'] == 'true',
        );
      // The action needs Plus. The caller decides between the upsell and a
      // neutral message (from its own subscription status); never retry.
      case common.ErrorReason.ERROR_REASON_SUBSCRIPTION_REQUIRED:
        final feature = detail.metadata['feature'];
        return SubscriptionRequiredException(
          message,
          feature: (feature == null || feature.isEmpty) ? null : feature,
        );
      // Account-deletion plan Q5: the sign-in is too old for a sensitive
      // call. The caller re-authenticates once and retries with the same key.
      case common.ErrorReason.ERROR_REASON_REAUTH_REQUIRED:
        return ReauthRequiredException(message);
      // The reply audience policy forbids this caller. The message
      // is fixed and generic (never the server text) so it cannot reveal why.
      case common.ErrorReason.ERROR_REASON_REPLY_NOT_ALLOWED:
        final policy = detail.metadata['policy'];
        return ReplyNotAllowedException(
          policy: (policy == null || policy.isEmpty) ? null : policy,
        );
      // A Repost or Quote of a protected account's post; the follower lists use the same
      // reason.
      case common.ErrorReason.ERROR_REASON_PROTECTED_ACCOUNT:
        return const ProtectedAccountException();
      // One refusal for blocked either way, a recipient who is not ACTIVE or outside the messaging
      // rollout, and a conversation with an erased participant. Fixed text, so it never reveals which.
      case common.ErrorReason.ERROR_REASON_CANNOT_MESSAGE:
        return const CannotMessageException();
      // VotePoll refusals. Fixed text, never the server's.
      case common.ErrorReason.ERROR_REASON_POLL_CLOSED:
        return const PollClosedException();
      case common.ErrorReason.ERROR_REASON_ALREADY_VOTED:
        return AlreadyVotedException(
          choiceIndex: int.tryParse(detail.metadata['choice'] ?? ''),
        );
      // Keyed by `metadata["reason"]`, one fixed message per reason. An unknown reason maps to
      // the `unknown` value of the enum (generic text), never to AccountRestricted / ProfileRequired.
      case common.ErrorReason.ERROR_REASON_FORBIDDEN:
        return CommunityForbiddenException(
          CommunityForbiddenReason.fromWire(detail.metadata['reason']),
          eligibleAt: DateTime.tryParse(detail.metadata['eligible_at'] ?? ''),
        );
      case common.ErrorReason.ERROR_REASON_COMMUNITY_STATE:
        return CommunityStateException(
          CommunityStateReason.fromWire(detail.metadata['reason']),
        );
      // End-to-end encrypted conversations (messaging.v1): typed, never the FAILED_PRECONDITION code
      // fallback (ProfileRequired). `generation` and `epoch` come from the metadata and count only when
      // both are base-10 integers in 1..kMaxPairComponent (else both are 0).
      case common.ErrorReason.ERROR_REASON_STALE_EPOCH:
        final generation = _pairComponent(detail.metadata['generation']);
        final epoch = _pairComponent(detail.metadata['epoch']);
        final usable = generation != null && epoch != null;
        return StaleEpochException(
          message,
          generation: usable ? generation : 0,
          epoch: usable ? epoch : 0,
          conversationId: _conversationId(detail.metadata['conversation_id']),
        );
      case common.ErrorReason.ERROR_REASON_ENCRYPTION_REQUIRED:
        return EncryptionRequiredException(
          message,
          conversationId: _conversationId(detail.metadata['conversation_id']),
        );
      // KeyService: this device id was removed from another device (RemoveKeyDevice REMOTE). Typed with fixed
      // text, never the FAILED_PRECONDITION fallback (ProfileRequired). Never retry with the same id; Task 12
      // wires the behaviour.
      case common.ErrorReason.ERROR_REASON_DEVICE_REMOVED:
        return const DeviceRemovedException();
      // Every RPC: this session signed in before the account's session cut (a REMOTE device removal). Typed with
      // fixed text, never the generic UNAUTHENTICATED mapping; SessionEndedInterceptor retries once, then the auth
      // bloc signs out (vault kept).
      case common.ErrorReason.ERROR_REASON_SESSION_ENDED:
        return const SessionEndedException();
      // Sign-in method is not confirmed after a session cut: typed with fixed
      // text, never the FAILED_PRECONDITION fallback (ProfileRequired), and
      // never auto-signed-out in a loop.
      case common.ErrorReason.ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED:
        return const SignInMethodUnconfirmedException();
      case common.ErrorReason.ERROR_REASON_UNSPECIFIED:
        // A state conflict keyed by `metadata["reason"]` (the beacons backend): typed, never
        // "profile required"; or a role the caller does not hold (`not_group_admin`): never
        // "account restricted". Without a reason the code mapping below still applies.
        final reason = detail.metadata['reason'];
        if ((error.code == connect.Code.failedPrecondition ||
                reason == kNotGroupAdminReason) &&
            reason != null &&
            reason.isNotEmpty) {
          return StateConflictException(reason);
        }
        break;
    }
  }

  return _mapByCode(error);
}

final RegExp _digits = RegExp(r'^[0-9]+$');
final RegExp _conversationIdPattern = RegExp(r'^[0-9a-f]{32}$');

/// A base-10 integer in 1..kMaxPairComponent, else null.
int? _pairComponent(String? raw) {
  if (raw == null || !_digits.hasMatch(raw) || raw.length > 16) return null;
  final v = int.tryParse(raw);
  if (v == null || v < 1 || v > kMaxPairComponent) return null;
  return v;
}

String? _conversationId(String? raw) =>
    raw != null && _conversationIdPattern.hasMatch(raw) ? raw : null;

/// Finds and decodes the `dzeroth.common.v1.ErrorDetail` attached to a
/// Connect error, if any. Also used by the transport retry interceptor.
common.ErrorDetail? findErrorDetail(connect.ConnectException error) =>
    _findErrorDetail(error);

common.ErrorDetail? _findErrorDetail(connect.ConnectException error) {
  for (final raw in error.details) {
    if (!raw.type.endsWith('ErrorDetail')) continue;
    try {
      return common.ErrorDetail.fromBuffer(raw.value);
    } catch (_) {
      // Malformed detail payload; fall through to code-based mapping.
    }
  }
  return null;
}

/// True when [error] is connect-dart's own fallback for an HTTP 403 whose body
/// was not a Connect error (Google's front end answers an HTML page or an
/// empty body when the public invoker is removed while the service is paused).
///
/// connect-dart 2.0.0 builds `ConnectException(permissionDenied, 'HTTP 403')`
/// (no details, no cause) for that case (`ResponseValidation.validate`). A real
/// server PERMISSION_DENIED carries the server's own message and, for this
/// API, an `ErrorDetail`, so it never matches.
bool isServicePausedFailure(connect.ConnectException error) =>
    error.code == connect.Code.permissionDenied &&
    error.message == 'HTTP 403' &&
    error.details.isEmpty &&
    error.cause == null;

AppException _mapByCode(connect.ConnectException error) {
  switch (error.code) {
    case connect.Code.unauthenticated:
      return UnauthenticatedException(error.message);
    case connect.Code.permissionDenied:
      if (isServicePausedFailure(error)) return const ServicePausedException();
      return AccountRestrictedException(error.message);
    case connect.Code.notFound:
      return NotFoundException(error.message);
    case connect.Code.invalidArgument:
      return ValidationException(error.message);
    case connect.Code.resourceExhausted:
      return QuotaExceededException(error.message);
    case connect.Code.unavailable:
      // `UNAVAILABLE` without an `ErrorDetail` (checked above) is an ordinary
      // transient failure (Cloud Run cold start, network blip, LB hiccup) —
      // not necessarily the platform's degraded mode. Reserve
      // [DegradedModeException] for the case the server tells us explicitly
      // (`ERROR_REASON_DEGRADED_MODE`, handled above) so the UI doesn't show
      // a "we've disabled features" banner for a plain retryable error.
      return NetworkException(error.message);
    case connect.Code.alreadyExists:
      return HandleTakenException(error.message);
    case connect.Code.failedPrecondition:
      return ProfileRequiredException(error.message);
    case connect.Code.deadlineExceeded:
    case connect.Code.canceled:
      return NetworkException(error.message);
    case connect.Code.unknown:
    case connect.Code.aborted:
    case connect.Code.outOfRange:
    case connect.Code.unimplemented:
    case connect.Code.internal:
    case connect.Code.dataLoss:
      return UnknownApiException(error.message);
  }
}
