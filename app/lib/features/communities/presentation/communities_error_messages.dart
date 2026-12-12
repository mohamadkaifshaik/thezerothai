import 'package:intl/intl.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../domain/communities_feature_flag.dart';

/// Friendly, typed text for a failed Communities action (to
/// reuse it). Never the raw server message, and one fixed text for
/// [NotFoundException] whatever the cause (missing, suspended, hidden). An
/// error this build does not know reads as the generic last line, never as
/// "restricted" or as a missing profile.
///
/// [CommunityForbiddenException] `notMember` is "Only members of this
/// community can do that."; a reply surface that knows the community's name
/// shows its own "Only members of the community can reply" (with its name) instead.
String communitiesErrorMessage(AppException error) {
  return switch (error) {
    CommunityForbiddenException(
      reason: CommunityForbiddenReason.accountTooNew,
      eligibleAt: final DateTime at,
    ) =>
      'New accounts can create a community after 7 days. You can create one '
          'from ${DateFormat.MMMd().format(at.toLocal())}.',
    final CommunityForbiddenException e => e.reason.userMessage,
    final CommunityStateException e => e.reason.userMessage,
    LimitReachedException(quota: kCommunitiesOwnedLimit) =>
      'You can own up to $kMaxCommunitiesOwned communities.',
    LimitReachedException(quota: kCommunitiesCreatedDailyLimit) =>
      'You can create one community a day. Try again tomorrow.',
    LimitReachedException(quota: kCommunitiesJoinedLimit) =>
      'You can join up to $kMaxCommunitiesJoined communities. Leave one '
          'to join another.',
    LimitReachedException(quota: kCommunityModeratorsLimit) =>
      'This community has the most moderators it can have '
          '($kMaxCommunityModerators). Remove one first.',
    LimitReachedException(quota: kCommunityPinsLimit) =>
      'A Community can pin up to $kMaxCommunityPins posts. Unpin one first.',
    LimitReachedException(quota: kCommunityPendingRequestsLimit) =>
      'This community has too many requests waiting. Try again later.',
    LimitReachedException(quota: kCommunityJoinRequestsLimit) =>
      'You can have up to $kMaxCommunityJoinRequests requests waiting. '
          'Withdraw one to ask again.',
    LimitReachedException(quota: kCommunityJoinDeclinedLimit) =>
      "Your last request wasn't approved. You can ask again a week after it "
          'was declined.',
    LimitReachedException() => "You've reached the limit for this action.",
    QuotaExceededException() =>
      "You've hit today's limit for this action. It resets tomorrow.",
    final RateLimitedException e => rateLimitedMessage(e),
    ProtectedAccountException() =>
      "Protected accounts can't post in or create communities.",
    FeatureDisabledException() => "Communities aren't available yet.",
    DegradedModeException() =>
      'Dzeroth is in a limited mode right now. Please try again shortly.',
    NetworkException() => 'No connection. Check your network and try again.',
    NotFoundException() => 'This community is unavailable.',
    MediaNotReadyException() =>
      "That photo can't be used any more. Choose it again.",
    ValidationException() =>
      'Check the name, description and rules, then try again.',
    EmailNotVerifiedException() =>
      'Please verify your email address to continue.',
    _ => 'Something went wrong. Please try again.',
  };
}

/// The NOT_FOUND text of the Community report sheet: one wording for
/// a missing or suspended Community, as everywhere else.
const kReportCommunityNotFound =
    "This community isn't available to report any more.";
