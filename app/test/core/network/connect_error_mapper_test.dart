import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/crypto/mls_pair.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/network/connect_error_mapper.dart';
import 'package:dzeroth/shared/format/error_message_mapper.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:fixnum/fixnum.dart';
import 'package:protobuf/well_known_types/google/protobuf/duration.pb.dart'
    as pb_duration;
import 'package:flutter_test/flutter_test.dart';

connect.ConnectException _withDetail(
  connect.Code code,
  String message,
  common.ErrorDetail detail,
) {
  return connect.ConnectException(
    code,
    message,
    details: [
      connect.ErrorDetail(
        'type.googleapis.com/dzeroth.common.v1.ErrorDetail',
        detail.writeToBuffer(),
      ),
    ],
  );
}

void main() {
  test('maps MODERATION_CONFLICT with its kind', () {
    for (final (wire, want) in [
      ('changed', ModerationConflict.changed),
      ('claimed', ModerationConflict.claimed),
      ('state', ModerationConflict.state),
      ('later', ModerationConflict.unknown),
    ]) {
      final mapped = mapConnectError(
        _withDetail(
          connect.Code.failedPrecondition,
          'conflict',
          common.ErrorDetail(
            reason: common.ErrorReason.ERROR_REASON_MODERATION_CONFLICT,
            message: 'conflict',
            metadata: {'conflict': wire}.entries,
          ),
        ),
      );
      expect(
        mapped,
        isA<ModerationConflictException>().having(
          (e) => e.conflict,
          'conflict',
          want,
        ),
      );
    }
  });

  test('maps an ACCOUNT_RESTRICTED restriction and its end', () {
    final mapped = mapConnectError(
      _withDetail(
        connect.Code.permissionDenied,
        'posting is restricted',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_ACCOUNT_RESTRICTED,
          message: 'posting is restricted',
          metadata: {
            'restriction': 'posting',
            'until': '2026-12-20T10:00:00Z',
          }.entries,
        ),
      ),
    );
    expect(
      mapped,
      isA<AccountRestrictedException>()
          .having(
            (e) => e.restriction,
            'restriction',
            AccountRestriction.posting,
          )
          .having((e) => e.until, 'until', DateTime.utc(2026, 12, 20, 10)),
    );
  });

  test('an ACCOUNT_RESTRICTED without a known restriction has neither', () {
    final mapped = mapConnectError(
      _withDetail(
        connect.Code.permissionDenied,
        'restricted',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_ACCOUNT_RESTRICTED,
          message: 'restricted',
          metadata: {
            'restriction': 'later',
            'until': '2026-12-20T10:00:00Z',
          }.entries,
        ),
      ),
    );
    expect(
      mapped,
      isA<AccountRestrictedException>()
          .having((e) => e.restriction, 'restriction', isNull)
          .having((e) => e.until, 'until', isNull),
    );
  });

  test('maps SUBSCRIPTION_REQUIRED with its feature', () {
    final mapped = mapConnectError(
      _withDetail(
        connect.Code.permissionDenied,
        'this needs a Plus subscription',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_SUBSCRIPTION_REQUIRED,
          message: 'this needs a Plus subscription',
          metadata: {'feature': 'articles'}.entries,
        ),
      ),
    );
    expect(
      mapped,
      isA<SubscriptionRequiredException>().having(
        (e) => e.feature,
        'feature',
        'articles',
      ),
    );
  });

  group('HTTP 403 from the front end (ADR-0022 pause)', () {
    test('connect-dart HTTP 403 fallback maps to ServicePausedException', () {
      final mapped = mapConnectError(
        connect.ConnectException(connect.Code.permissionDenied, 'HTTP 403'),
      );
      expect(mapped, isA<ServicePausedException>());
      expect(mapped.message, ServicePausedException.userMessage);
    });

    test('a Connect PERMISSION_DENIED with a reason is unchanged', () {
      final mapped = mapConnectError(
        _withDetail(
          connect.Code.permissionDenied,
          'HTTP 403',
          common.ErrorDetail(
            reason: common.ErrorReason.ERROR_REASON_ACCOUNT_RESTRICTED,
            message: 'restricted',
          ),
        ),
      );
      expect(mapped, isA<AccountRestrictedException>());
    });

    test('a server PERMISSION_DENIED with its own message is unchanged', () {
      final mapped = mapConnectError(
        connect.ConnectException(connect.Code.permissionDenied, 'no access'),
      );
      expect(mapped, isA<AccountRestrictedException>());
    });

    test(
      'offline (a non-Connect error, e.g. a web fetch failure) is unchanged',
      () {
        expect(
          mapConnectError(Exception('XMLHttpRequest error.')),
          isA<NetworkException>(),
        );
      },
    );

    test('a non-Connect error never shows its own text (audit P2-2)', () {
      final mapped = mapConnectError(
        StateError('Bad state: secret internal detail'),
      );
      expect(mapped, isA<NetworkException>());
      expect(mapped.message, kNetworkFailureMessage);
      expect(mapped.message, isNot(contains('secret')));
    });

    test('HTTP 503 (unavailable) is not "paused"', () {
      expect(
        mapConnectError(
          connect.ConnectException(connect.Code.unavailable, 'HTTP 503'),
        ),
        isA<NetworkException>(),
      );
    });
  });

  group('mapConnectError', () {
    const conv = '0123456789abcdef0123456789abcdef';

    AppException stale(Map<String, String> metadata) => mapConnectError(
      _withDetail(
        connect.Code.failedPrecondition,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_STALE_EPOCH,
          message: 'Try again',
          metadata: metadata.entries,
        ),
      ),
    );

    test('STALE_EPOCH keeps generation, epoch and conversation_id', () {
      final result = stale({
        'generation': '3',
        'epoch': '17',
        'conversation_id': conv,
      });
      expect(result, isA<StaleEpochException>());
      final e = result as StaleEpochException;
      expect(e.generation, 3);
      expect(e.epoch, 17);
      expect(e.conversationId, conv);
      expect(e.pair, const MlsPair(3, 17));
    });

    test('STALE_EPOCH with a missing or non-numeric epoch has pair == null '
        'and is still StaleEpochException', () {
      for (final metadata in [
        <String, String>{},
        {'generation': '3'},
        {'generation': '3', 'epoch': 'x'},
        {'generation': '3', 'epoch': '0'},
        {'generation': '0', 'epoch': '4'},
        {'generation': '3', 'epoch': '-1'},
        {'generation': '3', 'epoch': '9007199254740992'},
      ]) {
        final result = stale(metadata);
        expect(result, isA<StaleEpochException>(), reason: '$metadata');
        final e = result as StaleEpochException;
        expect(e.pair, isNull, reason: '$metadata');
        expect(e.generation, 0);
        expect(e.epoch, 0);
      }
    });

    test('ENCRYPTION_REQUIRED is typed and keeps conversation_id', () {
      final result = mapConnectError(
        _withDetail(
          connect.Code.failedPrecondition,
          'fallback',
          common.ErrorDetail(
            reason: common.ErrorReason.ERROR_REASON_ENCRYPTION_REQUIRED,
            message: 'Try again',
            metadata: {'conversation_id': conv}.entries,
          ),
        ),
      );
      expect(result, isA<EncryptionRequiredException>());
      expect((result as EncryptionRequiredException).conversationId, conv);
    });

    test('a malformed conversation_id is dropped', () {
      for (final bad in ['ABCDEF0123456789abcdef0123456789', 'abc', '$conv ']) {
        expect(
          (stale({
            'generation': '1',
            'epoch': '1',
            'conversation_id': bad,
          }) as StaleEpochException).conversationId,
          isNull,
          reason: bad,
        );
      }
    });

    test('maps a non-Connect error to NetworkException', () {
      final result = mapConnectError(Exception('socket closed'));
      expect(result, isA<NetworkException>());
    });

    test('maps ERROR_REASON_VALIDATION using the detail message and field', () {
      final error = _withDetail(
        connect.Code.invalidArgument,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_VALIDATION,
          message: 'Handle is required',
          metadata: {'field': 'handle'}.entries,
        ),
      );

      final result = mapConnectError(error);

      expect(result, isA<ValidationException>());
      expect(result.message, 'Handle is required');
      expect((result as ValidationException).field, 'handle');
    });

    test('maps ERROR_REASON_QUOTA_EXCEEDED with retryAfter', () {
      final error = _withDetail(
        connect.Code.resourceExhausted,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_QUOTA_EXCEEDED,
          message: "You've hit today's limit",
          metadata: {'quota': 'reports'}.entries,
          retryAfter: pb_duration.Duration(seconds: Int64(3600)),
        ),
      );

      final result = mapConnectError(error);

      expect(result, isA<QuotaExceededException>());
      final quota = result as QuotaExceededException;
      expect(quota.quota, 'reports');
      expect(quota.retryAfter, const Duration(hours: 1));
    });

    test('maps LIMIT_REACHED with the quota name and the cooldown left', () {
      final error = _withDetail(
        connect.Code.failedPrecondition,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_LIMIT_REACHED,
          message: 'you can only change your handle once every 7 days',
          metadata: {'quota': 'handle_change'}.entries,
          retryAfter: pb_duration.Duration(seconds: Int64(3 * 86400)),
        ),
      );

      final result = mapConnectError(error) as LimitReachedException;

      expect(result.quota, 'handle_change');
      expect(result.retryAfter, const Duration(days: 3));
    });

    test('maps LIMIT_REACHED naming the limit under metadata limit', () {
      final error = _withDetail(
        connect.Code.failedPrecondition,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_LIMIT_REACHED,
          message: 'too many scheduled posts',
          metadata: {'limit': 'scheduled_window'}.entries,
        ),
      );

      final result = mapConnectError(error) as LimitReachedException;

      expect(result.quota, 'scheduled_window');
    });

    test('LIMIT_REACHED poll_vote_changes carries the stored choice', () {
      final error = _withDetail(
        connect.Code.resourceExhausted,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_LIMIT_REACHED,
          message: 'x',
          metadata: {'limit': 'poll_vote_changes', 'choice': '2'}.entries,
        ),
      );

      final result = mapConnectError(error) as LimitReachedException;

      expect(result.quota, 'poll_vote_changes');
      expect(result.choiceIndex, 2);
    });

    test('LIMIT_REACHED reads the cap from metadata max', () {
      LimitReachedException map(Map<String, String> metadata) =>
          mapConnectError(
            _withDetail(
              connect.Code.failedPrecondition,
              'fallback',
              common.ErrorDetail(
                reason: common.ErrorReason.ERROR_REASON_LIMIT_REACHED,
                message: 'x',
                metadata: metadata.entries,
              ),
            ),
          ) as LimitReachedException;

      final withMax = map({'limit': 'article_drafts', 'max': '75'});
      expect(withMax.quota, 'article_drafts');
      expect(withMax.max, 75);
      // An older server sends none; a malformed value is none too.
      expect(map({'limit': 'article_drafts'}).max, isNull);
      expect(map({'limit': 'x', 'max': 'lots'}).max, isNull);
    });

    test('LIMIT_REACHED prefers quota over limit when both are present', () {
      final error = _withDetail(
        connect.Code.failedPrecondition,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_LIMIT_REACHED,
          message: 'x',
          metadata: {'quota': 'handle_change', 'limit': 'other'}.entries,
        ),
      );

      expect(
        (mapConnectError(error) as LimitReachedException).quota,
        'handle_change',
      );
    });

    test('maps RATE_LIMITED carrying limit and retryAfter', () {
      final error = _withDetail(
        connect.Code.resourceExhausted,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_RATE_LIMITED,
          metadata: {'limit': 'search_minute'}.entries,
          retryAfter: pb_duration.Duration(seconds: Int64(1)),
        ),
      );

      final result = mapConnectError(error) as RateLimitedException;

      expect(result.limitName, 'search_minute');
      expect(result.isDaily, isFalse);
      expect(result.retryAfter, const Duration(seconds: 1));
    });

    test('maps RATE_LIMITED limit_name and treats *_daily as daily', () {
      final error = _withDetail(
        connect.Code.resourceExhausted,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_RATE_LIMITED,
          metadata: {'limit_name': 'check_handle_daily'}.entries,
        ),
      );

      final result = mapConnectError(error) as RateLimitedException;

      expect(result.isDaily, isTrue);
    });

    test('maps ERROR_REASON_EMAIL_NOT_VERIFIED', () {
      final error = _withDetail(
        connect.Code.failedPrecondition,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_EMAIL_NOT_VERIFIED,
          message: 'Verify your email',
        ),
      );

      expect(mapConnectError(error), isA<EmailNotVerifiedException>());
    });

    test('maps ERROR_REASON_PROFILE_REQUIRED', () {
      final error = _withDetail(
        connect.Code.failedPrecondition,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_PROFILE_REQUIRED,
          message: 'Create a profile first',
        ),
      );

      expect(mapConnectError(error), isA<ProfileRequiredException>());
    });

    test('falls back to Code-based mapping when there is no detail', () {
      final error = connect.ConnectException(connect.Code.notFound, 'gone');
      expect(mapConnectError(error), isA<NotFoundException>());
    });

    test('maps unauthenticated code without a detail', () {
      final error = connect.ConnectException(
        connect.Code.unauthenticated,
        'no token',
      );
      expect(mapConnectError(error), isA<UnauthenticatedException>());
    });

    test('maps a bare UNAVAILABLE (no ErrorDetail) to a generic retryable '
        'NetworkException, not DegradedModeException', () {
      final error = connect.ConnectException(
        connect.Code.unavailable,
        'connection reset',
      );

      expect(mapConnectError(error), isA<NetworkException>());
    });

    test('maps UNAVAILABLE with ERROR_REASON_DEGRADED_MODE to '
        'DegradedModeException', () {
      final error = _withDetail(
        connect.Code.unavailable,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_DEGRADED_MODE,
          message: 'Read-only mode right now',
        ),
      );

      expect(mapConnectError(error), isA<DegradedModeException>());
    });

    test(
      'maps ERROR_REASON_TARGET_BLOCKED (ADR-0008) to TargetBlockedException',
      () {
        final error = _withDetail(
          connect.Code.failedPrecondition,
          'fallback',
          common.ErrorDetail(
            reason: common.ErrorReason.ERROR_REASON_TARGET_BLOCKED,
            message: 'Unblock this account first',
          ),
        );

        final result = mapConnectError(error);

        expect(result, isA<TargetBlockedException>());
        expect(result.message, 'Unblock this account first');
      },
    );

    test('maps ERROR_REASON_FEATURE_DISABLED (ADR-0008) to '
        'FeatureDisabledException', () {
      final error = _withDetail(
        connect.Code.failedPrecondition,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
          message: 'Not enabled for this caller',
        ),
      );

      final mapped = mapConnectError(error) as FeatureDisabledException;
      expect(mapped.feature, isNull);
    });

    test('FEATURE_DISABLED carries metadata["feature"] (ADR-0010 D2)', () {
      final error = _withDetail(
        connect.Code.failedPrecondition,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
          message: 'Media is not enabled',
          metadata: {'feature': 'media'}.entries,
        ),
      );

      final mapped = mapConnectError(error) as FeatureDisabledException;
      expect(mapped.feature, 'media');
    });
    test('MEDIA_NOT_READY carries metadata["media_id"]', () {
      final error = _withDetail(
        connect.Code.failedPrecondition,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_MEDIA_NOT_READY,
          message: 'not ready',
          metadata: {'media_id': 'm7'}.entries,
        ),
      );

      final mapped = mapConnectError(error) as MediaNotReadyException;
      expect(mapped.mediaId, 'm7');
    });

    test('maps ERROR_REASON_REAUTH_REQUIRED to ReauthRequiredException', () {
      final error = _withDetail(
        connect.Code.failedPrecondition,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_REAUTH_REQUIRED,
          message: 'Please sign in again',
        ),
      );

      final mapped = mapConnectError(error);
      expect(mapped, isA<ReauthRequiredException>());
      expect(mapped.message, 'Please sign in again');
    });

    test(
      'ERROR_REASON_PROTECTED_ACCOUNT maps to ProtectedAccountException',
      () {
        final mapped = mapConnectError(
          _withDetail(
            connect.Code.failedPrecondition,
            'server text',
            common.ErrorDetail(
              reason: common.ErrorReason.ERROR_REASON_PROTECTED_ACCOUNT,
              message: 'protected',
            ),
          ),
        );
        expect(mapped, isA<ProtectedAccountException>());
        expect(
          mapped.message,
          "You can't repost or quote posts from a protected account.",
        );
      },
    );

    group('ERROR_REASON_REPLY_NOT_ALLOWED (ADR-0021)', () {
      connect.ConnectException replyNotAllowed([
        Map<String, String> metadata = const {},
      ]) => _withDetail(
        connect.Code.permissionDenied,
        'fallback',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_REPLY_NOT_ALLOWED,
          message: 'blocked by author',
          metadata: metadata.entries,
        ),
      );

      test('maps to ReplyNotAllowedException', () {
        expect(
          mapConnectError(replyNotAllowed()),
          isA<ReplyNotAllowedException>(),
        );
      });

      test('reads metadata["policy"] when present', () {
        final mapped = mapConnectError(
          replyNotAllowed({'policy': 'followed'}),
        ) as ReplyNotAllowedException;
        expect(mapped.policy, 'followed');
      });

      test('policy is null when the metadata is absent or empty', () {
        expect(
          (mapConnectError(
            replyNotAllowed(),
          ) as ReplyNotAllowedException).policy,
          isNull,
        );
        expect(
          (mapConnectError(
            replyNotAllowed({'policy': ''}),
          ) as ReplyNotAllowedException).policy,
          isNull,
        );
      });

      test('uses the generic text, never the server message or policy', () {
        final mapped = mapConnectError(replyNotAllowed({'policy': 'followed'}));
        expect(mapped.message, "You can't reply to this conversation.");
      });
    });

    test('account-lifecycle reasons keep their typed mapping', () {
      AppException map(
        connect.Code code,
        common.ErrorReason reason, [
        Map<String, String> metadata = const {},
      ]) {
        return mapConnectError(
          _withDetail(
            code,
            'x',
            common.ErrorDetail(
              reason: reason,
              message: 'm',
              metadata: metadata.entries,
            ),
          ),
        );
      }

      final quota = map(
        connect.Code.resourceExhausted,
        common.ErrorReason.ERROR_REASON_QUOTA_EXCEEDED,
        {'quota': 'reports'},
      );
      expect((quota as QuotaExceededException).quota, 'reports');

      final limited = map(
        connect.Code.resourceExhausted,
        common.ErrorReason.ERROR_REASON_RATE_LIMITED,
        {'limit': 'account_ops_daily'},
      );
      expect((limited as RateLimitedException).isDaily, isTrue);

      expect(
        map(
          connect.Code.failedPrecondition,
          common.ErrorReason.ERROR_REASON_FEATURE_DISABLED,
          {'feature': 'account_lifecycle'},
        ),
        isA<FeatureDisabledException>().having(
          (e) => e.feature,
          'feature',
          'account_lifecycle',
        ),
      );
      expect(
        map(
          connect.Code.unavailable,
          common.ErrorReason.ERROR_REASON_DEGRADED_MODE,
        ),
        isA<DegradedModeException>(),
      );
    });
  });

  test('ERROR_REASON_CANNOT_MESSAGE maps to CannotMessageException with fixed text (ADR-0027 D4)', () {
    final mapped = mapConnectError(
      _withDetail(
        connect.Code.failedPrecondition,
        'server text',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_CANNOT_MESSAGE,
          message: 'blocked',
        ),
      ),
    );
    expect(mapped, isA<CannotMessageException>());
    expect(mapped.message, "You can't message this account.");
  });

  test('ERROR_REASON_DEVICE_REMOVED maps to DeviceRemovedException with fixed text, never ProfileRequired', () {
    final mapped = mapConnectError(
      _withDetail(
        connect.Code.failedPrecondition,
        'server text',
        common.ErrorDetail(
          reason: common.ErrorReason.ERROR_REASON_DEVICE_REMOVED,
          message: 'this device was removed from your account',
        ),
      ),
    );
    expect(mapped, isA<DeviceRemovedException>());
    expect(mapped, isNot(isA<ProfileRequiredException>()));
    expect(mapped.message, DeviceRemovedException.userMessage);
    expect(mapped.message, 'This device was removed from your account.');
  });

  test(
    'ERROR_REASON_SESSION_ENDED maps to SessionEndedException with fixed text',
    () {
      final mapped = mapConnectError(
        _withDetail(
          connect.Code.unauthenticated,
          'server text',
          common.ErrorDetail(
            reason: common.ErrorReason.ERROR_REASON_SESSION_ENDED,
            message: 'this session has ended',
          ),
        ),
      );
      expect(mapped, isA<SessionEndedException>());
      expect(mapped.message, SessionEndedException.userMessage);
      expect(mapped.message, isNot(contains('server text')));
    },
  );

  group('VotePoll refusals (ADR-0029 D6, W6-13)', () {
    test('POLL_CLOSED maps to PollClosedException with fixed text', () {
      final mapped = mapConnectError(
        _withDetail(
          connect.Code.failedPrecondition,
          'server text',
          common.ErrorDetail(
            reason: common.ErrorReason.ERROR_REASON_POLL_CLOSED,
            message: 'closed',
          ),
        ),
      );
      expect(mapped, isA<PollClosedException>());
      expect(mapped.message, 'This poll has ended.');
    });

    test('ALREADY_VOTED carries the stored 0-based choice', () {
      final mapped = mapConnectError(
        _withDetail(
          connect.Code.failedPrecondition,
          'server text',
          common.ErrorDetail(
            reason: common.ErrorReason.ERROR_REASON_ALREADY_VOTED,
            message: 'voted',
            metadata: {'choice': '3'}.entries,
          ),
        ),
      );
      expect(mapped, isA<AlreadyVotedException>());
      expect((mapped as AlreadyVotedException).choiceIndex, 3);
    });

    test('ALREADY_VOTED with a missing or odd choice keeps it null', () {
      for (final metadata in [
        <String, String>{},
        {'choice': 'two'},
      ]) {
        final mapped = mapConnectError(
          _withDetail(
            connect.Code.failedPrecondition,
            'server text',
            common.ErrorDetail(
              reason: common.ErrorReason.ERROR_REASON_ALREADY_VOTED,
              metadata: metadata.entries,
            ),
          ),
        );
        expect((mapped as AlreadyVotedException).choiceIndex, isNull);
      }
    });
  });

  group('ERROR_REASON_PROTECTED_ACCOUNT (ADR-0025 D14)', () {
    test('maps to ProtectedAccountException, whatever the code', () {
      for (final code in [
        connect.Code.failedPrecondition,
        connect.Code.permissionDenied,
      ]) {
        expect(
          mapConnectError(
            _withDetail(
              code,
              'fallback',
              common.ErrorDetail(
                reason: common.ErrorReason.ERROR_REASON_PROTECTED_ACCOUNT,
                message: 'server text',
              ),
            ),
          ),
          isA<ProtectedAccountException>(),
          reason: '$code',
        );
      }
    });

    test('LIMIT_REACHED follow_requests keeps the limit name', () {
      final mapped = mapConnectError(
        _withDetail(
          connect.Code.failedPrecondition,
          'fallback',
          common.ErrorDetail(
            reason: common.ErrorReason.ERROR_REASON_LIMIT_REACHED,
            message: 'x',
            metadata: {'limit': 'follow_requests'}.entries,
          ),
        ),
      );
      expect(mapped, isA<LimitReachedException>());
      expect((mapped as LimitReachedException).quota, 'follow_requests');
    });
  });

  group('image checks unavailable (W6-40, ADR-0029 Amendment 1 A5.6)', () {
    test('UNAVAILABLE that names the image checks keeps the retry_after', () {
      final mapped = mapConnectError(
        _withDetail(
          connect.Code.unavailable,
          'image checks are temporarily unavailable, please try again',
          common.ErrorDetail(
            message: 'image checks are temporarily unavailable',
            metadata: {'unavailable': 'image_checks'}.entries,
            retryAfter: pb_duration.Duration(seconds: Int64(5)),
          ),
        ),
      );
      expect(mapped, isA<ScreeningUnavailableException>());
      expect(
        (mapped as ScreeningUnavailableException).retryAfter,
        const Duration(seconds: 5),
      );
    });

    test('UNAVAILABLE that names the subscription is its own outage, and '
        'still a NetworkException', () {
      final mapped = mapConnectError(
        _withDetail(
          connect.Code.unavailable,
          'subscription verification unavailable',
          common.ErrorDetail(
            message: 'subscription verification unavailable',
            metadata: {'unavailable': 'subscription'}.entries,
            retryAfter: pb_duration.Duration(seconds: Int64(5)),
          ),
        ),
      );
      expect(mapped, isA<SubscriptionCheckUnavailableException>());
      expect(mapped, isA<NetworkException>());
      expect(
        (mapped as SubscriptionCheckUnavailableException).retryAfter,
        const Duration(seconds: 5),
      );
    });

    test('a busy server is a NetworkException that says when to retry', () {
      final mapped = mapConnectError(
        _withDetail(
          connect.Code.unavailable,
          'temporarily busy, please retry',
          common.ErrorDetail(
            message: 'temporarily busy, please retry',
            retryAfter: pb_duration.Duration(seconds: Int64(1)),
          ),
        ),
      );
      expect(mapped, isA<NetworkException>());
      expect(
        (mapped as NetworkException).retryAfter,
        const Duration(seconds: 1),
      );
      expect(mapped.message, kServerBusyMessage);
      expect(
        commonActionErrorMessage(mapped, fallback: 'x', networkMessage: 'off'),
        kServerBusyMessage,
      );
    });

    test('a plain UNAVAILABLE stays a NetworkException', () {
      expect(
        mapConnectError(
          connect.ConnectException(connect.Code.unavailable, 'upstream'),
        ),
        isA<NetworkException>(),
      );
    });
  });

  group('ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED', () {
    test('maps FAILED_PRECONDITION + SIGN_IN_METHOD_UNCONFIRMED to '
        'SignInMethodUnconfirmedException with fixed copy', () {
      final mapped = mapConnectError(
        _withDetail(
          connect.Code.failedPrecondition,
          'raw server text',
          common.ErrorDetail(
            reason: common.ErrorReason.ERROR_REASON_SIGN_IN_METHOD_UNCONFIRMED,
            message: 'server detail text',
          ),
        ),
      );
      expect(mapped, isA<SignInMethodUnconfirmedException>());
      expect(mapped.message, SignInMethodUnconfirmedException.userMessage);
    });
  });
}
