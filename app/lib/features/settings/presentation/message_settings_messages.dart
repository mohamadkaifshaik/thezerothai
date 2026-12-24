import '../../../core/network/app_exception.dart';
import '../../../shared/format/error_message_mapper.dart';
import '../domain/message_privacy.dart';

/// The page (`/settings/messages`), its Settings row and the Messages gear.
const kMessageSettingsTitle = 'Message settings';

/// The choice's heading and spoken group label.
const kWhoCanMessageTitle = 'Who can message you';

/// The "Read receipts" switch (F3; the owner's third-round ruling: it is
/// reciprocal).
const kReadReceiptsTitle = 'Read receipts';
const kReadReceiptsSubtitle = 'You see theirs only if they see yours';

/// The two switches about chats, and the title above them.
const kInYourChatsTitle = 'In your chats';
const kGroupAddsTitle = 'Let people add you to groups';

/// Who the switch lets in: the people who can message the caller.
String groupAddsSubtitle(WhoCanMessage? who) => switch (who) {
  WhoCanMessage.following => 'Only people you follow',
  _ => 'Anyone who can message you',
};

/// "Show message text" in notifications (Android).
const kLockScreenTitle = 'On your lock screen';
const kMessagePreviewsTitle = 'Show message preview';

/// Off: the words a notification has then (backend, notifications/fcm.go).
String messagePreviewsSubtitle({required bool on}) => on
    ? 'Never for groups or disappearing messages'
    : 'Off: \u201cYou have a new message\u201d';
const kMessagePreviewsFailed =
    "Couldn't change this setting. Please try again.";

/// The Message settings page while its values load.
const kMessageSettingsLoading = 'Loading message settings';

/// The page with none of its controls available to the caller.
const kMessageSettingsUnavailableTitle = "Message settings aren't available";
const kMessageSettingsUnavailableBody =
    'There is nothing to change here right now. Please check back later.';

/// Friendly, typed message for a failed message-privacy change (a snackbar;
/// never the server text). The control keeps showing the server's value.
String messagePrivacyErrorMessage(AppException error) {
  return switch (error) {
    FeatureDisabledException() => "This setting isn't available right now.",
    _ => commonActionErrorMessage(
      error,
      degradedMessage:
          'Dzeroth is in a limited mode right now, so this is paused. '
          'Please try again shortly.',
      fallback: "Couldn't change this setting. Please try again.",
    ),
  };
}
