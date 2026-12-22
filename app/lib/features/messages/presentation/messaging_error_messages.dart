import '../../../core/network/app_exception.dart';
import '../../../core/widgets/states/app_error_view.dart';
import '../domain/chat_settings.dart' show kMaxPinnedChats;
import '../domain/messaging_feature_gate.dart';
import 'messaging_update_copy.dart';
import '../../../shared/format/restriction_message.dart';

/// Friendly, typed text for a failed messaging call, for a
/// snackbar or an inline notice. Branches on the exception type and the
/// limit name, never on the server text, so it never shows (or logs) message
/// content. Never auto-retried by the UI.
/// The `field` of a [ValidationException] the composer raises itself: its
/// message is shown as it is.
const kComposerOwnRefusal = 'composer';

String messagingErrorMessage(AppException error) {
  return switch (error) {
    // Fixed text, identical for every cause (D4).
    CannotMessageException() => CannotMessageException.userMessage,
    LimitReachedException(quota: kMessagingLimitRequestUnanswered) =>
      'You can send more once they accept your request',
    LimitReachedException(quota: kMessagingLimitDmNewDaily) =>
      "You've started as many new conversations as allowed today. It resets "
          'tomorrow.',
    LimitReachedException(quota: kMessagingLimitPinnedChats) =>
      'You can pin up to $kMaxPinnedChats chats.',
    LimitReachedException(quota: kMessagingLimitEditWindow) =>
      "This message can't be edited anymore.",
    LimitReachedException() => "You've reached the limit for messaging.",
    final RateLimitedException e => rateLimitedMessage(e),
    QuotaExceededException() =>
      "You've hit today's limit for messaging. It resets tomorrow.",
    // A floor raised while the app is open: say what to do, not "not
    // available". Text per platform (update, reload, or not on iPhone yet).
    FeatureDisabledException(updateRequired: true) => messagingUpdateMessage(
      messagingUpdateKindFor(),
    ),
    FeatureDisabledException() => "Messages aren't available right now.",
    DegradedModeException() =>
      'dZeroth is in a limited mode right now. You can read your messages, '
          "but sending and changes are paused. Try again shortly.",
    NetworkException() => 'No connection. Check your network and try again.',
    NotFoundException() => "This conversation isn't available anymore.",
    // The composer's own refusals carry their sentence (never the server's).
    ValidationException(field: kComposerOwnRefusal) => error.message,
    ValidationException() => "That message can't be sent. Check it and retry.",
    // Fixed text from common.proto; never the server's.
    EncryptionRequiredException() => 'Update the app to keep messaging',
    StaleEpochException() => "Couldn't send that. Please try again.",
    // Plan 5a Task 13b (13b-i review M2): an account check is a lasting
    // answer, so a failed row says why instead of "Tap to retry".
    AccountRestrictedException(:final restriction?, :final until) =>
      restrictionMessage(restriction, until),
    AccountRestrictedException() =>
      "Your account can't send messages right now.",
    EmailNotVerifiedException() =>
      'Verify your email address to send messages.',
    _ => "Couldn't complete that. Please try again.",
  };
}

/// Text of the non-blocking banner the inbox shows over cached conversations
/// when a refresh or page failed. Branches on the exception type,
/// never on its text; never auto-retried by the UI.
String conversationsNoticeMessage(AppException error) {
  return switch (error) {
    final RateLimitedException e when e.isDaily =>
      "You've reached today's refresh limit. Showing saved messages; it "
          'resets later today.',
    RateLimitedException() =>
      "You're refreshing too fast. Showing saved messages for a moment.",
    DegradedModeException() =>
      'dZeroth is in a limited mode right now. Showing saved messages.',
    NetworkException() => "You're offline. Showing saved messages.",
    FeatureDisabledException(updateRequired: true) => messagingUpdateMessage(
      messagingUpdateKindFor(),
    ),
    FeatureDisabledException() => "Messages aren't available right now.",
    _ => "Couldn't refresh. Showing saved messages.",
  };
}
