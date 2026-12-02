import '../../../core/network/app_exception.dart';
import '../../../shared/format/error_message_mapper.dart';

/// Text of the non-blocking banner a feed shows over its cached posts when a
/// refresh or page load failed. Branches on the exception type, never
/// on its text; never auto-retried by the UI.
String timelineNoticeMessage(AppException error) => cachedFeedNoticeMessage(
  error,
  noun: 'posts',
  featureDisabledMessage: "Posts aren't available right now.",
);
