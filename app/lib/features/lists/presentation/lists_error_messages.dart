import '../../../core/network/app_exception.dart';
import '../../../shared/format/error_message_mapper.dart';
import '../domain/lists_feature_flag.dart';

/// Friendly, typed text for a failed Lists action
/// (reuse it). Never the raw server message, and one fixed text for
/// [NotFoundException] whatever the cause (private, hidden, blocked, gone).
String listsErrorMessage(AppException error) {
  return switch (error) {
    LimitReachedException(quota: kListsPerUserLimit) =>
      'You can have up to $kMaxListsPerUser Lists. Delete one to make room '
          'for a new one.',
    LimitReachedException(quota: kListMembersLimit) =>
      'This List is full. Remove someone to add another person.',
    LimitReachedException(quota: kHomeTabsLimit) =>
      'You can pin up to $kMaxPinnedHomeTabs timelines to Home. Unpin one '
          'first.',
    LimitReachedException(quota: kListFollowsLimit) =>
      'You can follow up to $kMaxListFollows Lists. Unfollow one to follow '
          'another.',
    LimitReachedException() => "You've reached the limit for this action.",
    QuotaExceededException(quota: kListFollowsDailyQuota) =>
      'You can follow up to $kMaxListFollowsPerDay new Lists a day. '
          'Try again tomorrow.',
    QuotaExceededException() =>
      "You've hit today's limit for this action. It resets tomorrow.",
    ProtectedAccountException() =>
      "This account is protected, so it can't be added to a List.",
    FeatureDisabledException() => "Lists aren't available yet.",
    NotFoundException() => 'This List is unavailable.',
    ValidationException() =>
      'Check the name and description (one line, with a visible character), '
          'then try again.',
    _ => commonActionErrorMessage(
      error,
      emailNotVerifiedMessage: 'Please verify your email address to continue.',
      fallback: 'Something went wrong. Please try again.',
    ),
  };
}
