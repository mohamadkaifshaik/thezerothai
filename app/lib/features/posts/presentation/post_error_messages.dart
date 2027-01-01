import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/posts/v1/posts.pbenum.dart'
    show ScheduledPostFailure;
import '../../../shared/format/error_message_mapper.dart';
import '../../beacons/domain/beacons_feature_flag.dart'
    show kFeaturePostBeaconEmbed;
import '../../premium/presentation/plus_upsell.dart'
    show kPlusUnavailableScheduleMessage;
import '../../stories/domain/stories_feature_flag.dart' show kFeatureFullStory;
import '../domain/composer_attachment_rules.dart' show kFeaturePolls;
import '../domain/composer_attachment_rules.dart' show kFeatureGif;
import '../domain/posts_feature_flag.dart';
import '../domain/reply_audience.dart';
import '../domain/schedule_rules.dart';

/// VALIDATION `media_ids`: a GIF came with other media, or with a schedule
///The composer never builds either; this is the answer if a
/// stale screen does.
const kMediaCombinationMessage =
    "A GIF can't go with photos or a schedule. Remove one and try again.";

/// FEATURE_DISABLED `reply_audience`: the flag went off after the audience
/// was chosen. The caller drops the audience, so the post is open to everyone.
const kReplyAudienceUnavailableMessage =
    "Choosing who can reply isn't available right now. Your post will be "
    'open to everyone.';

/// The server could not check the subscription a post needs, and did nothing.
const kSubscriptionCheckFailedMessage =
    "Couldn't check your subscription. Please try again.";

/// Friendly, typed messages for a failed CreatePost (shown in a snackbar;
/// never the raw server text). [EmailNotVerifiedException] is normally
/// handled by showing `VerifyEmailView` instead; the text is the fallback.
/// Callers must never auto-retry after [DegradedModeException]. [video]
/// names the attachment for a post with a video instead of photos.
String createPostErrorMessage(AppException error, {bool video = false}) {
  return switch (error) {
    SubscriptionCheckUnavailableException() => kSubscriptionCheckFailedMessage,
    QuotaExceededException() =>
      "You've reached today's limit for posting. It resets tomorrow.",
    // A post or reply into a community the caller may not
    // write to. Fixed text per reason; never "restricted" or the profile flow.
    final CommunityForbiddenException e => e.reason.userMessage,
    final CommunityStateException e => e.reason.userMessage,
    ProtectedAccountException() =>
      "Protected accounts can't post in communities.",
    FeatureDisabledException(feature: 'media') when video =>
      "Videos can't be added to posts right now. Remove the video and post "
          'again, or try later.',
    FeatureDisabledException(feature: 'media') =>
      "Photos can't be added to posts right now. Remove them and post "
          'again, or try later.',
    FeatureDisabledException(feature: kFeaturePolls) =>
      "Polls aren't available right now. Your poll was removed; post the "
          'text alone or try later.',
    FeatureDisabledException(feature: kFeatureGif) =>
      "GIFs can't be added to posts right now. Remove the GIF and post "
          'again, or try later.',
    FeatureDisabledException(feature: kFeaturePostBeaconEmbed) =>
      "Plans can't be shared in posts right now. The plan was removed; post "
          'the text alone or try later.',
    FeatureDisabledException() => "Posting isn't available right now.",
    ValidationException(field: 'poll') =>
      "This poll can't be sent. Check the choices and the length, then try "
          'again.',
    ValidationException(field: 'media_ids') => kMediaCombinationMessage,
    ValidationException(field: 'beacon_id') =>
      "This plan can't be shared in this post. Remove the plan or start a "
          'new post.',
    ValidationException() =>
      "This post can't be sent. Check the text and try again.",
    MediaNotReadyException() when video =>
      'Your video is no longer available. Remove it and try again.',
    MediaNotReadyException() =>
      'One of your photos is no longer available. Remove it and try again.',
    // A draft send shows the dialog instead (SendConflict.earlierVersionSent);
    // this is the fallback for any other caller.
    IdempotencyKeyReusedException() =>
      'An earlier version of this post was sent. Check your profile first.',
    _ => commonActionErrorMessage(
      error,
      emailNotVerifiedMessage: 'Please verify your email address to post.',
      degradedMessage:
          'DZEROTH is in a limited mode right now, so posting is paused. '
          'Please try again shortly.',
      networkMessage:
          'No connection. Your post was not sent; check your network and try '
          'again.',
      fallback: "Couldn't send your post. Please try again.",
    ),
  };
}

/// Friendly messages for a failed reply (CreatePost with `reply_to_post_id`),
/// where "reply" wording matters: the parent vanished (NOT_FOUND, one answer
/// for missing/deleted/hidden) or FEATURE_REPLIES is off. Everything else is
/// the shared [createPostErrorMessage].
///
/// [communityName] is the community of the post being replied to, when it
/// carries a label: a refusal for not being allowed to reply then reads "Only
/// members of `<name>` can reply".
String replyErrorMessage(AppException error, {String communityName = ''}) {
  if (communityName.isNotEmpty &&
      (error is ReplyNotAllowedException ||
          error is CommunityForbiddenException &&
              error.reason == CommunityForbiddenReason.notMember)) {
    return '${communityRepliesHint(communityName)}.';
  }
  return switch (error) {
    NotFoundException() =>
      "The post you're replying to isn't available any more.",
    ReplyNotAllowedException() => ReplyNotAllowedException.userMessage,
    CommunityForbiddenException(reason: CommunityForbiddenReason.notMember) =>
      'Only members of this community can reply.',
    FeatureDisabledException() => "Replies aren't available right now.",
    NetworkException() =>
      'No connection. Your reply was not sent; check your network and try '
          'again.',
    DegradedModeException() =>
      'DZEROTH is in a limited mode right now, so replying is paused. '
          'Please try again shortly.',
    ValidationException() =>
      "This reply can't be sent. Check the text and try again.",
    UnknownApiException() => "Couldn't send your reply. Please try again.",
    _ => createPostErrorMessage(error),
  };
}

/// Friendly messages for a failed post that shares a plan (CreatePost with
/// `beacon_id`): the plan is gone, hidden or not the caller's (one NOT_FOUND
/// for every cause), or it has ended or been cancelled. Everything else is the
/// shared [createPostErrorMessage].
String planPostErrorMessage(AppException error) {
  return switch (error) {
    NotFoundException() => "This plan isn't available any more.",
    StateConflictException(reason: 'ended') =>
      'This plan has already ended, so it cannot be shared.',
    StateConflictException(reason: 'cancelled') =>
      'This plan was cancelled, so it cannot be shared.',
    _ => createPostErrorMessage(error),
  };
}

/// Friendly messages for a failed quote (CreatePost with `quote_of_post_id`): the quoted post vanished or is not viewable (one NOT_FOUND for
/// every cause), or the quotes sub-feature is off. Everything else is the
/// shared [createPostErrorMessage].
String quoteErrorMessage(AppException error) {
  return switch (error) {
    NotFoundException() => "The post you're quoting isn't available any more.",
    ProtectedAccountException() => ProtectedAccountException.userMessage,
    FeatureDisabledException(feature: kFeatureFullStory) =>
      "Full Story isn't available right now. You can still post this as a "
          'quote.',
    FeatureDisabledException() => "Quotes aren't available right now.",
    NetworkException() =>
      'No connection. Your quote was not sent; check your network and try '
          'again.',
    DegradedModeException() =>
      'DZEROTH is in a limited mode right now, so quoting is paused. '
          'Please try again shortly.',
    ValidationException() =>
      "This quote can't be sent. Check the text and try again.",
    UnknownApiException() => "Couldn't send your quote. Please try again.",
    _ => createPostErrorMessage(error),
  };
}

/// Snackbar text for a failed pull-to-refresh of a thread that stays on
/// screen.
String threadRefreshErrorMessage(AppException error) {
  return commonActionErrorMessage(
    error,
    networkMessage: 'No connection. Showing the conversation as it was.',
    fallback: "Couldn't refresh this conversation. Pull down to try again.",
  );
}

/// Friendly messages for a failed SchedulePost, shown in a
/// snackbar. The `publish_at` VALIDATION is normally handled by reopening the
/// Schedule dialog; its text is the fallback. Everything not scheduling
/// specific is the shared [createPostErrorMessage]. Callers must keep the SAME
/// idempotency key when the user tries again after a cap error (a near
/// simultaneous duplicate can look like one, review m1).
String scheduleErrorMessage(AppException error) {
  return switch (error) {
    LimitReachedException(quota: 'scheduled_pending', :final max) =>
      _scheduledPendingMessage(max),
    LimitReachedException(quota: 'scheduled_window', :final max) =>
      _scheduledWindowMessage(max),
    LimitReachedException() =>
      "You can't schedule more posts right now. Try again later.",
    ValidationException(field: 'publish_at') => kScheduleRejectedMessage,
    FeatureDisabledException(feature: kPostsSubFeatureMedia) =>
      createPostErrorMessage(error),
    FeatureDisabledException(feature: kFeatureGif) => createPostErrorMessage(
      error,
    ),
    ValidationException(field: 'media_ids') => kMediaCombinationMessage,
    // The audience is dropped by the composer ("Everyone"), so say so.
    FeatureDisabledException(feature: kFeatureReplyAudience) =>
      kReplyAudienceUnavailableMessage,
    FeatureDisabledException() => "Scheduling isn't available right now.",
    // The composer offers Plus instead where it can be bought.
    SubscriptionRequiredException() => kPlusUnavailableScheduleMessage,
    SubscriptionCheckUnavailableException() => kSubscriptionCheckFailedMessage,
    // A lost response may still have scheduled the post: never say it was not.
    NetworkException() =>
      "Couldn't confirm your post was scheduled. Tap Schedule to try again, "
          'or check Scheduled posts.',
    DegradedModeException() =>
      'DZEROTH is in a limited mode right now, so scheduling is paused. '
          'Please try again shortly.',
    ValidationException() =>
      "This post can't be scheduled. Check the text and try again.",
    UnknownApiException() => "Couldn't schedule your post. Please try again.",
    _ => createPostErrorMessage(error),
  };
}

/// Why a scheduled post failed to publish, for a FAILED row of the Scheduled
/// list. Always a full sentence; never server text.
String scheduledFailureMessage(ScheduledPostFailure failure) {
  return switch (failure) {
    ScheduledPostFailure.SCHEDULED_POST_FAILURE_MEDIA_UNAVAILABLE =>
      'An image is no longer available.',
    ScheduledPostFailure.SCHEDULED_POST_FAILURE_QUOTA_EXCEEDED =>
      'You reached the daily post limit.',
    ScheduledPostFailure.SCHEDULED_POST_FAILURE_ACCOUNT_RESTRICTED =>
      'Your account could not post.',
    ScheduledPostFailure.SCHEDULED_POST_FAILURE_INVALID_CONTENT =>
      'The post no longer meets the rules.',
    ScheduledPostFailure.SCHEDULED_POST_FAILURE_EXPIRED =>
      'It could not be sent in time.',
    ScheduledPostFailure.SCHEDULED_POST_FAILURE_NEEDS_PLUS =>
      'This post is too long for Free, and your Plus has ended.',
    // INTERNAL, UNSUPPORTED, UNSPECIFIED and anything newer.
    _ => 'Something went wrong.',
  };
}

/// Snackbar text for a failed Cancel (or Dismiss, with [dismiss]) of a
/// scheduled post; the row has been put back.
String cancelScheduledErrorMessage(AppException error, {bool dismiss = false}) {
  final verb = dismiss ? 'dismiss' : 'cancel';
  return switch (error) {
    FeatureDisabledException() => '$kScheduledUnavailableTitle.',
    _ => commonActionErrorMessage(
      error,
      fallback: "Couldn't $verb that post. Please try again.",
    ),
  };
}

/// Snackbar text for a failed Post now of a scheduled post; the row has been
/// put back. A lost response may still have posted it: never say it was not.
String postNowScheduledErrorMessage(AppException error) {
  return switch (error) {
    FeatureDisabledException() => '$kScheduledUnavailableTitle.',
    LimitReachedException() || QuotaExceededException() =>
      "You can't post more right now. It stays scheduled.",
    _ => commonActionErrorMessage(
      error,
      networkMessage:
          "Couldn't confirm your post went out. Pull down to check.",
      fallback: "Couldn't post that now. It stays scheduled.",
    ),
  };
}

/// The scheduled-posts caps. [max] is the server's `metadata["max"]`; without
/// it (an older server) the copy names no number.
String _scheduledPendingMessage(int? max) => max == null || max <= 0
    ? 'You have too many scheduled posts. Cancel one first.'
    : 'You can have up to $max scheduled posts. Cancel one first.';

String _scheduledWindowMessage(int? max) => max == null || max <= 0
    ? 'Too many posts are scheduled around that time. Pick another time.'
    : 'You can schedule up to $max posts around the same time. Pick another '
          'time.';

/// Text for a failed Edit of a scheduled post, shown in the edit sheet
/// (nothing changed). The time and text refusals reuse the composer's words.
String editScheduledErrorMessage(AppException error) {
  return switch (error) {
    ValidationException(field: 'publish_at') => kScheduleRejectedMessage,
    ValidationException(field: 'text') => createPostErrorMessage(error),
    LimitReachedException(quota: 'scheduled_window', :final max) =>
      _scheduledWindowMessage(max),
    FeatureDisabledException() => '$kScheduledUnavailableTitle.',
    SubscriptionRequiredException() =>
      'Changing a scheduled post needs Plus. You can still post it now or '
          'cancel it.',
    SubscriptionCheckUnavailableException() => kSubscriptionCheckFailedMessage,
    StateConflictException(reason: 'locked') =>
      'This post goes out in under a minute and can no longer be edited.',
    ValidationException() =>
      "This post can't be saved. Check the text and try again.",
    _ => commonActionErrorMessage(
      error,
      networkMessage:
          "Couldn't confirm your change. Check Scheduled posts and try again.",
      fallback: "Couldn't save your changes. Please try again.",
    ),
  };
}

/// "Scheduled posts aren't available right now": the Scheduled list (or a
/// Cancel) was refused with FEATURE_DISABLED, i.e. scheduling is switched off
/// for everyone. A state of its own, not an error with Retry.
const kScheduledUnavailableTitle = "Scheduled posts aren't available right now";

/// The banner over the Scheduled list when a refresh or page failed and the
/// rows already loaded stay.
String scheduledListNoticeMessage(AppException error) {
  return commonActionErrorMessage(
    error,
    networkMessage:
        "You're offline. Showing the scheduled posts already loaded.",
    fallback: "Couldn't refresh your scheduled posts.",
  );
}

/// Said when a poll was sent but the post the server echoed has none
/// (an older server revision drops the field and posts the question alone).
/// The snackbar offers Delete and Keep.
const kPollNotAddedMessage = 'Your poll was not added';

/// The server posted without the community (an older revision dropped the
/// field), so the post is open to everyone.
const kCommunityNotAddedText =
    'Your post was sent without its community, so everyone can see it.';
