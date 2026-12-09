import '../../../../core/network/app_exception.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../domain/e2ee/pipeline/encrypted_messaging.dart';
import '../messaging_error_messages.dart';
import '../messaging_update_copy.dart';
import '../widgets/outgoing_bubble.dart';
import 'encryption_copy.dart';

const _featureDisabledText = "Encrypted messages aren't available right now.";
const _degradedText =
    'The app is in a limited mode right now, so this is paused. Please try '
    'again shortly.';
const _networkText = 'No connection. Check your network and try again.';
const _genericText = "Couldn't complete that. Please try again.";

/// Friendly, typed text for a failed encryption action (device list, removal, set up again, conversation reset,
/// security code). Branches on the exception type only; never shows or logs the server text.
String encryptionErrorMessage(AppException error) {
  return switch (error) {
    LimitReachedException(quota: 'key_devices') => kStatusDeviceLimitBody,
    final RateLimitedException e => rateLimitedMessage(e),
    // Below the server's version floor (Plan 6 PR 6-4): say to update, not
    // "not available". The text is the messaging update prompt's.
    FeatureDisabledException(updateRequired: true) => messagingUpdateMessage(
      messagingUpdateKindFor(),
    ),
    FeatureDisabledException() => _featureDisabledText,
    DegradedModeException() => _degradedText,
    NetworkException() => _networkText,
    CannotMessageException() => CannotMessageException.userMessage,
    _ => _genericText,
  };
}

/// The text of a failed conversation reset (Task 5): `ResetRefusedException` by its reason, an AppException through
/// encryptionErrorMessage, anything else kConversationResetFailed.
String conversationResetErrorMessage(Object error) {
  return switch (error) {
    final ResetRefusedException e => switch (e.reason) {
      ResetRefusal.notAccepted => kConversationResetNotAcceptedText,
      ResetRefusal.peerHasNoDevice => kStatePeerNoDeviceText,
    },
    final AppException e => encryptionErrorMessage(e),
    _ => kConversationResetFailed,
  };
}

/// The text of a refused send shown above the field (Task 6). [vaultBlocked] is true ONLY when, at the time of the
/// refusal, the status says the vault on this device is not open (`EncryptionStatus.vaultNotOpen`); every other
/// `blocked` refusal says [kStateBlockedTitle]. `retryable` reuses the existing stale-epoch text (no new string).
/// A refusal with a second line ([composerRefusalDetail]) shows it under this one.
String composerRefusalText(
  SendProblem problem,
  AppException? error, {
  bool vaultBlocked = false,
}) {
  return switch (problem) {
    SendProblem.peerHasNoDevice => kPeerCannotReceiveYetTitle,
    SendProblem.requiredUnavailable => kRequiredUnavailableTitle,
    SendProblem.requiredNotOnThisDevice => kNotOnThisDeviceText,
    SendProblem.tryTomorrow => kOutgoingTryTomorrowText,
    SendProblem.blocked =>
      vaultBlocked ? kSendWaitsForVaultText : kStateBlockedTitle,
    SendProblem.retryable => messagingErrorMessage(
      const StaleEpochException('', generation: 0, epoch: 0),
    ),
    // A refusal is definitive: with no typed reason the line says "Not sent" and promises no retry.
    SendProblem.refused =>
      error == null
          ? kOutgoingNotSentBlockedText
          : messagingErrorMessage(error),
    SendProblem.none => '',
  };
}

/// Plan 6 Task 1.B: the second line of a refused send, under
/// [composerRefusalText]; null when the refusal has one line only. Nothing was
/// sent in either case, and the body says so.
String? composerRefusalDetail(SendProblem problem) => switch (problem) {
  SendProblem.peerHasNoDevice => kPeerCannotReceiveYetBody,
  SendProblem.requiredUnavailable => kRequiredUnavailableBody,
  SendProblem.requiredNotOnThisDevice => kRequiredNotOnThisDeviceBody,
  SendProblem.none ||
  SendProblem.retryable ||
  SendProblem.blocked ||
  SendProblem.tryTomorrow ||
  SendProblem.refused => null,
};

/// [composerRefusalText] and [composerRefusalDetail] as one paragraph, for a
/// place with room for one line of text only (a share's error line). A title
/// that ends its own sentence gets no second full stop.
String composerRefusalParagraph(SendProblem problem, AppException? error) {
  final title = composerRefusalText(problem, error);
  final detail = composerRefusalDetail(problem);
  if (detail == null) return title;
  return title.endsWith('.') ? '$title $detail' : '$title. $detail';
}

/// The status line of an own row that is not delivered (Task 4). A delivered row has no status line (empty).
/// Exhaustive over both enums: a new value is a compile error here, never a silent "Tap to retry".
String sendStatusText(
  SendProgress progress,
  SendProblem problem,
  AppException? error,
) {
  return switch (progress) {
    SendProgress.delivered => '',
    SendProgress.sending => kOutgoingSendingText,
    SendProgress.waiting => kOutgoingWaitingText,
    SendProgress.notSent => switch (problem) {
      // Only a retryable row can be retried, so only it says so.
      SendProblem.retryable => kOutgoingNotSentText,
      SendProblem.none => kOutgoingNotSentBlockedText,
      SendProblem.blocked => kOutgoingNotSentBlockedText,
      SendProblem.peerHasNoDevice => kStatePeerNoDeviceText,
      SendProblem.tryTomorrow => kOutgoingTryTomorrowText,
      // Never on a stored row (only a `send` refusal); named for exhaustiveness.
      SendProblem.requiredUnavailable => kRequiredUnavailableTitle,
      SendProblem.requiredNotOnThisDevice => kNotOnThisDeviceText,
      // A refusal is definitive: with no typed reason the row says "Not sent" and promises no retry.
      SendProblem.refused =>
        error == null
            ? kOutgoingNotSentBlockedText
            : messagingErrorMessage(error),
    },
  };
}
