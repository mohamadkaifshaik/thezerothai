import '../../../core/network/app_exception.dart';
import '../../../shared/format/error_message_mapper.dart';

/// Text of the non-blocking banner the notifications list shows over cached
/// rows when a refresh or page failed. Branches on the exception type, never
/// on its text; never auto-retried by the UI.
String notificationsNoticeMessage(AppException error) =>
    cachedFeedNoticeMessage(
      error,
      noun: 'notifications',
      featureDisabledMessage: "Notifications aren't available right now.",
      brandName: 'dZeroth',
    );
