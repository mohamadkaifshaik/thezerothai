import '../../core/network/app_exception.dart';
import 'rate_limited_message.dart';
import 'restriction_message.dart';

/// Shared non-blocking banner copy for a cached list (timeline, notifications)
/// when a refresh or page fetch failed while cached rows remain on screen.
String cachedFeedNoticeMessage(
  AppException error, {
  required String noun,
  required String featureDisabledMessage,
  String brandName = 'DZEROTH',
}) {
  return switch (error) {
    final RateLimitedException e when e.isDaily =>
      "You've reached today's refresh limit. Showing saved $noun; "
          'it resets later today.',
    RateLimitedException() =>
      "You're refreshing too fast. Showing saved $noun for a moment.",
    DegradedModeException() =>
      '$brandName is in a limited mode right now. Showing saved $noun.',
    NetworkException() => "You're offline. Showing saved $noun.",
    FeatureDisabledException() => featureDisabledMessage,
    _ => "Couldn't refresh. Showing saved $noun.",
  };
}

/// Shared fallback mapper for common transport, rate-limit, quota, auth, and
/// degraded-mode exceptions across feature error mappers.
///
/// Feature mappers should handle feature-specific exceptions first and delegate
/// common cases and the default fallback here.
String commonActionErrorMessage(
  AppException error, {
  required String fallback,
  String? quotaNoun,
  String networkMessage = kNetworkFailureMessage,
  String degradedMessage =
      'DZEROTH is in a limited mode right now. Please try again shortly.',
  String? emailNotVerifiedMessage,
  String? accountRestrictedMessage,
  String? unauthenticatedMessage,
}) {
  return switch (error) {
    final RateLimitedException e => rateLimitedMessage(e),
    QuotaExceededException() when quotaNoun != null =>
      "You've reached today's limit for $quotaNoun. It resets tomorrow.",
    DegradedModeException() => degradedMessage,
    NetworkException(retryAfter: _?) => kServerBusyMessage,
    NetworkException() => networkMessage,
    EmailNotVerifiedException() when emailNotVerifiedMessage != null =>
      emailNotVerifiedMessage,
    // A moderation restriction says what is blocked and until when, whatever
    // the screen's own wording for a suspended or deleting account.
    AccountRestrictedException(:final restriction?, :final until) =>
      restrictionMessage(restriction, until),
    AccountRestrictedException() when accountRestrictedMessage != null =>
      accountRestrictedMessage,
    UnauthenticatedException() when unauthenticatedMessage != null =>
      unauthenticatedMessage,
    _ => fallback,
  };
}
