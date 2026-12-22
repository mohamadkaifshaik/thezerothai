import '../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';

/// How long after sending a plaintext message its sender may edit it (the
/// server's MESSAGES_EDIT_WINDOW, `EditMessage`). An encrypted edit has the
/// same window on this device.
const kMessageEditWindow = Duration(minutes: 15);

/// The disappearing-messages timers a conversation can have, in seconds:
/// off, 24 hours, 7 days, 90 days (`SetMessageTimer`).
const kMessageTimerChoices = <int>[0, 86400, 604800, 7776000];

const kMessageEditLabel = 'Edit';
const kMessageCopyLabel = 'Copy text';
const kMessageDeleteForEveryoneLabel = 'Delete for everyone';
const kMessageDeleteForMeLabel = 'Delete for me';
const kMessageOptionsLabel = 'Message options';
const kMessageEditedLabel = 'Edited';

/// Shown for content of a type this version of the app does not know.
const kMessageNeedsUpdateText = 'Update the app to see this message';

/// Said when a message already has every edit it can have.
const kMessageEditLimitText = 'You can edit a message up to 5 times.';

const kMessageUnsentOwnText = 'You deleted this message';
const kMessageUnsentPeerText = 'This message was deleted';
const kMessageTimerTitle = 'Disappearing messages';
const kMessageTimerCopied = 'Copied';

/// The short name of a timer: "Off", "24 hours", "7 days", "90 days".
String messageTimerLabel(int ttlSeconds) => switch (ttlSeconds) {
  <= 0 => 'Off',
  86400 => '24 hours',
  604800 => '7 days',
  7776000 => '90 days',
  _ when ttlSeconds % 86400 == 0 => '${ttlSeconds ~/ 86400} days',
  _ when ttlSeconds % 3600 == 0 => '${ttlSeconds ~/ 3600} hours',
  _ => '${(ttlSeconds / 60).ceil()} minutes',
};

/// The line a timer change leaves in the thread header area.
String messageTimerSummary(int ttlSeconds) => ttlSeconds <= 0
    ? 'Disappearing messages are off'
    : 'New messages disappear after ${messageTimerLabel(ttlSeconds)}';

/// Whether the caller may still edit [message] at [now]: their own visible
/// plaintext message with its text on the server, within [kMessageEditWindow].
bool canEditPlainMessage(pb.Message message, DateTime now) =>
    message.fromSelf &&
    message.state == MessageState.MESSAGE_STATE_VISIBLE &&
    !message.textRemoved &&
    message.ciphertext.isEmpty &&
    message.hasCreatedAt() &&
    now.difference(message.createdAt.toDateTime()) < kMessageEditWindow;

/// Whether the caller may delete [message] for everyone: their own visible
/// message (no time limit, as the server).
bool canUnsendPlainMessage(pb.Message message) =>
    message.fromSelf && message.state == MessageState.MESSAGE_STATE_VISIBLE;
