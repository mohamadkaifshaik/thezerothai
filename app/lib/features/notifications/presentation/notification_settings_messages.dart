import '../../../core/network/app_exception.dart';
import '../../../shared/format/error_message_mapper.dart';

/// The page title (`/settings/notifications`) and the Notifications gear.
const kNotificationSettingsTitle = 'Notification settings';

/// The three groups.
const kScheduleHeader = 'Quiet time';
const kPushNotificationsHeader = 'Tell me about';
const kInAppAlertsHeader = 'While the app is open';

/// The device blocks notifications.
const kPushBlocked = 'Notifications are off in your device settings.';
const kPushBlockedAction = 'Turn on';

/// Pause and quiet hours.
const kPauseNotificationsTitle = 'Pause all';
const kResumeNotifications = 'Resume now';
const kNotificationsOff = 'Off';
const kQuietHoursTitle = 'Quiet hours';
const kQuietHoursSubtitle = 'Alerts still collect in the app';

/// Names on banners.
const kActivityPreviewsTitle = 'Show activity previews';
const kActivityPreviewsSubtitle =
    'Names and actions in the banner at the top. Encrypted messages always '
    'stay private.';

const kQuietHoursStarts = 'Starts';
const kQuietHoursEnds = 'Ends';
const kQuietHoursStartsPicker = 'Quiet hours start';
const kQuietHoursEndsPicker = 'Quiet hours end';

/// The page while the preferences are off for the caller.
const kNotificationSettingsUnavailableTitle =
    "Notification settings aren't available";
const kNotificationSettingsUnavailableBody =
    'You can choose which notifications send a push here later. Please '
    'check back soon.';

/// Friendly, typed message for a failed save (a snackbar; never the server
/// text). The switch keeps showing the server's value.
String notificationPrefsErrorMessage(AppException error) {
  return switch (error) {
    FeatureDisabledException() =>
      "Notification settings aren't available right now.",
    _ => commonActionErrorMessage(
      error,
      degradedMessage:
          'DZEROTH is in a limited mode right now, so this is paused. '
          'Please try again shortly.',
      fallback: "Couldn't change this setting. Please try again.",
    ),
  };
}
