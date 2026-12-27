import '../../../core/network/app_exception.dart';
import '../../../shared/format/error_message_mapper.dart';

/// Friendly, typed messages for graph actions (Follow/Unfollow/Block/
/// Unblock/Mute/Unmute) shown in a snackbar — never the raw server message
/// (project rule: "Handle RESOURCE_EXHAUSTED and degraded mode with clear,
/// friendly UI"). Callers must never auto-retry after
/// [DegradedModeException].
String relationshipErrorMessage(AppException error) {
  return switch (error) {
    QuotaExceededException() =>
      "You've hit today's limit for this action. It resets tomorrow.",
    // 500 pending outgoing requests (metadata["limit"]).
    LimitReachedException(quota: 'follow_requests') =>
      "You've sent too many follow requests that are still pending. Cancel "
          'some, or wait for them to be answered.',
    // One account followed and unfollowed the same account too many times today (metadata["limit"]).
    LimitReachedException(quota: 'follow_churn') =>
      "You've followed and unfollowed this account too many times today. "
          'Try again tomorrow.',
    LimitReachedException() => "You've reached the limit for this action.",
    ProtectedAccountException() =>
      'Only approved followers can see this account.',
    TargetBlockedException() => 'Unblock this account first.',
    FeatureDisabledException() => "This feature isn't available yet.",
    NotFoundException() => "This account doesn't exist anymore.",
    _ => commonActionErrorMessage(
      error,
      emailNotVerifiedMessage: 'Please verify your email address to continue.',
      fallback: 'Something went wrong. Please try again.',
    ),
  };
}

/// The snackbar text of a failed Accept or Decline, in the order the
/// failures can be told apart; everything else is the generic graph message.
String followRequestErrorMessage(AppException error, {required String handle}) {
  return switch (error) {
    // The requester already follows 5,000 accounts: Accept is refused, a
    // Decline still works.
    LimitReachedException(quota: 'requester_following') =>
      '@$handle follows as many accounts as is allowed, so you cannot accept '
          'right now. You can still decline.',
    FeatureDisabledException() =>
      "Follow requests aren't available right now. Please try again shortly.",
    _ => relationshipErrorMessage(error),
  };
}
