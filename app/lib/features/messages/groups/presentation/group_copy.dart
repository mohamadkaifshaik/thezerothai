import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../domain/message_controls.dart'
    show kMessageEditLimitText, kMessageUnsentPeerText;
import '../../presentation/messaging_error_messages.dart';
import '../../domain/message_controls.dart' show messageTimerLabel;
import '../domain/group_chats.dart' show GroupLocalPreview, GroupThreadItem;
import '../domain/group_crypto.dart';
import '../domain/groups_feature_flag.dart';
import '../domain/group_crypto_ports.dart'
    show GroupMessageLocalState, GroupRepair;

// The words of group chats, in one place.

const kNewGroupTitle = 'New group';
const kGroupNameLabel = 'Group name';
const kGroupChoosePlan = 'Add the plan it is for';
const kGroupChangePlan = 'Choose another plan';
const kGroupPlanOff = 'Take the plan off';
const kGroupAddPhoto = 'Add a group photo';
const kGroupChangePhoto = 'Change the photo';
const kGroupRemovePhoto = 'Remove the photo';
const kGroupPhotoUnusable =
    "That file can't be used as a photo. Choose a different image.";
const kGroupPhotoNotAdded =
    "The group is ready, but its photo couldn't be added. Try again in "
    'Group info.';

/// A plan of the group this member does not get to see, or that is gone.
const kGroupPlanUnseen = "This group's plan isn't available";
const kGroupInfoTitle = 'Group info';
const kGroupSearchTooltip = 'Search this group';
const kGroupEncryptedNote =
    'Messages in this group are end-to-end encrypted. Only its members can read them.';
const kGroupPlainNote = 'Messages in this group are not end-to-end encrypted.';
const kGroupWaitingForWelcome =
    'This device is waiting to be added to the group\'s encryption. Messages appear once a member\'s app adds it.';
const kGroupNoRoomForDevice =
    'This group is full, so this device can\'t join it yet. A group can have up to $kMaxGroupDevices devices in total. It joins once there is room.';

/// Why this device is not in [group]'s encryption: a member's app adds it, or
/// the group has no room for it.
String groupNotJoinedText(pb.Group group) {
  final devices = {
    for (final m in group.members) ...m.deviceIds,
    ...group.pendingRemovalDeviceIds,
  };
  return devices.length < kMaxGroupDevices
      ? kGroupWaitingForWelcome
      : kGroupNoRoomForDevice;
}

const kGroupFullOfDevices =
    'This group is full. A group can have up to $kMaxGroupDevices devices in total.';
const kGroupFullOfPeople =
    'This group is full. A group can have up to $kMaxGroupMembers people.';
const kGroupUntrusted =
    'This group\'s encryption includes a device that belongs to no member. Sending is paused until it is removed.';
const kGroupMessageUnsent = kMessageUnsentPeerText;

/// A group stopped at an update this device can't apply ([GroupRepair]).
const kGroupRepairReset = 'Reset encryption';
const kGroupRepairAdmin = 'Reset encryption to continue.';
const kGroupRepairWaiting =
    'You can still read earlier messages. New ones appear once a member\'s app adds this device again.';
const kGroupRepairHint = 'Sending is paused';
const kGroupResetTitle = 'Reset encryption?';
const kGroupResetBody =
    'The group gets new keys, and everyone sees that you reset them. Messages already on each device stay. Ones that couldn\'t be read stay unreadable.';

/// What stopped the group, naming the device that sent it: "An update from
/// one of Sam's devices couldn't be applied." It says what happened and
/// blames no one: a fault can cause it too. Devices have no names, so a person
/// with several is told apart by [groupRepairCode].
String groupRepairCause(
  pb.Group group,
  GroupRepair repair, {
  required String ownUserId,
}) {
  String from(String who) => 'An update from $who couldn\'t be applied.';
  final sender = repair.senderId;
  if (sender.isEmpty) return 'An update to this group couldn\'t be applied.';
  final mine = sender == ownUserId;
  final name = groupNameOf(group, sender);
  if (repair.senderDeviceId.isEmpty) return from(mine ? 'you' : name);
  final devices = <String>{
    for (final m in group.members)
      if (m.user.userId == sender) ...{...m.deviceIds, ...m.rejoinDeviceIds},
    repair.senderDeviceId,
  };
  if (devices.length > 1) {
    return from(mine ? 'one of your devices' : 'one of $name\'s devices');
  }
  return from(mine ? 'your device' : '$name\'s device');
}

/// The line that tells the sending device apart from its owner's others.
String? groupRepairCode(GroupRepair repair) => repair.senderDeviceCode == null
    ? null
    : 'The update came from the device with code ${repair.senderDeviceCode}.';

/// A message moderators took down after a report (the server also marks it
/// unsent, so an older app shows [kGroupMessageUnsent]).
const kGroupMessageRemoved = 'Removed by moderators';
const kGroupMessageUnreadable = 'This message can\'t be read on this device';
const kGroupMessageWaiting = 'Decrypting…';
const kGroupMessageUnverified = 'Couldn\'t verify who sent this message';
const kGroupDeletedMember = 'Deleted account';

/// A reply quote whose original is not in the loaded pages.
const kGroupReplyEarlier = 'Earlier message';
const kGroupReplyNotLoaded = 'Tap to find it';

/// A reply quote whose original is gone (older than the history kept).
const kGroupReplyOriginalGone = 'That message is no longer in this chat.';

/// Group info v2 (Phase 3.3).
const kGroupDescriptionLabel = 'Description';
const kGroupAddDescription = 'Add a group description';
const kGroupEditDescription = 'Edit the description';
const kGroupMaxDescriptionLength = 512;
const kGroupMuteTitle = 'Mute';
const kGroupMuteSubtitle =
    'New messages arrive without a notification. The unread count still shows.';
const kGroupInfoAdminsOnlyTitle = 'Only admins can edit group info';
const kGroupInfoAdminsOnlySubtitle =
    'Members can\'t change the name or the description.';
const kGroupSecurityTitle = 'Encryption';
const kGroupSearchMembers = 'Search members';
const kGroupNoMemberMatch = 'No members match.';
const kGroupDescriptionServerNote =
    'The name, photo and description are visible to DZEROTH\'s servers, like the member list. Messages are not.';

/// "4 people".
String groupPeople(int count) => '$count ${count == 1 ? 'person' : 'people'}';

/// A plaintext group action refused because messages must be end-to-end
/// encrypted (`e2ee_required`).
const kGroupPlainRefused =
    'Messages must be end-to-end encrypted, and this group isn\'t. Start a new group to keep chatting.';

/// The new-group note while `e2ee_required` applies and this device can't
/// encrypt yet.
const kGroupCreateNeedsEncryption =
    'Encryption isn\'t ready on this device yet, so new groups can\'t be created. Try again in a moment.';

/// The text of an error from a group action.
String groupErrorMessage(Object error) {
  if (error is GroupCryptoException) {
    return switch (error.failure) {
      GroupCryptoFailure.unavailable =>
        'Encryption isn\'t ready on this device yet. Try again in a moment.',
      GroupCryptoFailure.notJoined => kGroupWaitingForWelcome,
      GroupCryptoFailure.memberHasNoDevice => 'Someone you picked can\'t receive encrypted messages yet. Remove them and try again.',
      GroupCryptoFailure.encryptionRequired => kGroupPlainRefused,
      GroupCryptoFailure.untrusted => kGroupUntrusted,
      GroupCryptoFailure.busy => 'The group changed while sending. Try again.',
      GroupCryptoFailure.editLimit => kMessageEditLimitText,
      GroupCryptoFailure.nobodyToAdd => 'No one else here can receive encrypted messages yet. Try again when another member has the app open.',
      GroupCryptoFailure.groupFull => kGroupFullOfDevices,
    };
  }
  switch (error) {
    case LimitReachedException(quota: kLimitGroupDevices):
      return kGroupFullOfDevices;
    case LimitReachedException(quota: kLimitGroupMembers):
      return kGroupFullOfPeople;
  }
  if (error case StateConflictException(reason: kNotGroupAdminReason)) {
    return 'Only group admins can do this.';
  }
  if (error is AppException) return messagingErrorMessage(error);
  return 'Something went wrong. Try again.';
}

/// A member's display name ("Deleted account" for an erased one).
String groupMemberName(pb.GroupMember m) {
  final u = m.user;
  if (u.userId.isEmpty) return kGroupDeletedMember;
  if (u.displayName.isNotEmpty) return u.displayName;
  return u.handle.isNotEmpty ? '@${u.handle}' : kGroupDeletedMember;
}

/// The name of [userId] in [group] ("Someone" when not a member any more).
String groupNameOf(pb.Group group, String userId, {String ownUserId = ''}) {
  if (userId.isNotEmpty && userId == ownUserId) return 'You';
  for (final m in group.members) {
    if (m.user.userId == userId && userId.isNotEmpty) return groupMemberName(m);
  }
  return userId.isEmpty ? kGroupDeletedMember : 'Someone';
}

/// The line a feed row shows: a server system line, or a timer change.
String groupItemLine(
  pb.Group group,
  GroupThreadItem item, {
  required String ownUserId,
}) {
  final timer = item.timerSeconds;
  if (timer == null) {
    return groupSystemLine(group, item.message, ownUserId: ownUserId);
  }
  final actor = groupNameOf(group, item.message.senderId, ownUserId: ownUserId);
  return timer <= 0
      ? '$actor turned off disappearing messages'
      : '$actor set disappearing messages to ${messageTimerLabel(timer)}';
}

const kGroupTimerNote =
    'New messages in this group disappear for everyone after the time you '
    'choose. The timer travels inside the encryption.';

/// A system line's sentence.
String groupSystemLine(
  pb.Group group,
  pb.GroupMessage m, {
  required String ownUserId,
}) {
  final actor = groupNameOf(group, m.senderId, ownUserId: ownUserId);
  final targets = [
    for (final t in m.targetUserIds)
      groupNameOf(group, t, ownUserId: ownUserId),
  ].join(', ');
  return switch (m.event) {
    GroupEventKind.GROUP_EVENT_KIND_CREATED => '$actor created the group',
    GroupEventKind.GROUP_EVENT_KIND_RENAMED =>
      '$actor renamed the group to "${m.eventText}"',
    GroupEventKind.GROUP_EVENT_KIND_MEMBERS_ADDED => '$actor added $targets',
    GroupEventKind.GROUP_EVENT_KIND_MEMBER_REMOVED => '$actor removed $targets',
    GroupEventKind.GROUP_EVENT_KIND_MEMBER_LEFT => '$actor left',
    GroupEventKind.GROUP_EVENT_KIND_ADMIN_GRANTED => '$targets is now an admin',
    GroupEventKind.GROUP_EVENT_KIND_ADMIN_REVOKED =>
      '$targets is no longer an admin',
    GroupEventKind.GROUP_EVENT_KIND_DESCRIPTION_CHANGED =>
      '$actor changed the group description',
    GroupEventKind.GROUP_EVENT_KIND_INFO_LOCKED =>
      '$actor allowed only admins to edit group info',
    GroupEventKind.GROUP_EVENT_KIND_INFO_UNLOCKED =>
      '$actor allowed all members to edit group info',
    GroupEventKind.GROUP_EVENT_KIND_ENCRYPTION_RESET =>
      '$actor reset this group\'s encryption. New messages use new keys.',
    GroupEventKind.GROUP_EVENT_KIND_PLAN_CHANGED =>
      '$actor changed the group\'s plan',
    GroupEventKind.GROUP_EVENT_KIND_PHOTO_CHANGED =>
      '$actor changed the group photo',
    _ => '',
  };
}

/// The inbox row's last-message line of [group], as a one-to-one row reads:
///
/// - A text message: "You: ..." for the caller's own, "Alex: ..." when the
///   sender's name is known ([senderName]), else the text alone. In an
///   encrypted group the text is this device's decrypted copy ([local]) when
///   it holds the newest message; otherwise "Encrypted message" (or why it
///   can't be read, or "This message was unsent").
/// - A system event: "You created this group", "Alex added people", ...
///   ("Group created" when the actor is unknown).
/// - Nothing yet: empty.
///
/// Built only from the `ListGroups` row and the local store: 0 extra reads.
String groupInboxSnippet(
  pb.Group group, {
  required String ownUserId,
  String? senderName,
  GroupLocalPreview? local,
}) {
  final sender = group.lastSenderId;
  final mine = sender.isNotEmpty && sender == ownUserId;
  final actor = mine
      ? 'You'
      : (senderName != null && senderName.isNotEmpty ? senderName : null);
  switch (group.lastEvent) {
    case GroupEventKind.GROUP_EVENT_KIND_CREATED:
      return actor == null ? 'Group created' : '$actor created this group';
    case GroupEventKind.GROUP_EVENT_KIND_RENAMED:
      return actor == null ? 'Group renamed' : '$actor renamed the group';
    case GroupEventKind.GROUP_EVENT_KIND_MEMBERS_ADDED:
      return actor == null ? 'New members added' : '$actor added people';
    case GroupEventKind.GROUP_EVENT_KIND_MEMBER_REMOVED:
      return actor == null ? 'A member was removed' : '$actor removed a member';
    case GroupEventKind.GROUP_EVENT_KIND_MEMBER_LEFT:
      return actor == null ? 'A member left' : '$actor left';
    case GroupEventKind.GROUP_EVENT_KIND_ADMIN_GRANTED:
    case GroupEventKind.GROUP_EVENT_KIND_ADMIN_REVOKED:
      return actor == null ? 'Admins changed' : '$actor changed the admins';
    case GroupEventKind.GROUP_EVENT_KIND_DESCRIPTION_CHANGED:
      return actor == null
          ? 'Description changed'
          : '$actor changed the description';
    case GroupEventKind.GROUP_EVENT_KIND_INFO_LOCKED:
    case GroupEventKind.GROUP_EVENT_KIND_INFO_UNLOCKED:
      return actor == null
          ? 'Group settings changed'
          : '$actor changed the group settings';
    case GroupEventKind.GROUP_EVENT_KIND_ENCRYPTION_RESET:
      return actor == null
          ? 'Encryption reset'
          : '$actor reset the group\'s encryption';
    case GroupEventKind.GROUP_EVENT_KIND_PLAN_CHANGED:
      return actor == null ? 'Plan changed' : '$actor changed the plan';
    case GroupEventKind.GROUP_EVENT_KIND_PHOTO_CHANGED:
      return actor == null
          ? 'Group photo changed'
          : '$actor changed the group photo';
    case GroupEventKind.GROUP_EVENT_KIND_TEXT:
      break;
    default:
      return '';
  }
  String prefixed(String text) => actor == null ? text : '$actor: $text';
  if (group.encryption != GroupEncryption.GROUP_ENCRYPTION_MLS) {
    return group.lastSnippet.isEmpty
        ? kGroupMessageUnsent
        : prefixed(group.lastSnippet);
  }
  // Encrypted: the device's copy, when it is the row's newest message (the
  // server stamps both from the same createdAt).
  final last = group.hasLastMessageAt()
      ? group.lastMessageAt.toDateTime()
      : null;
  final current =
      local != null && (last == null || !local.createdAt.isBefore(last));
  if (!current) return prefixed(kGroupEncryptedPlaceholder);
  return switch (local.state) {
    GroupMessageLocalState.visible =>
      local.text.isEmpty
          ? prefixed(kGroupEncryptedPlaceholder)
          : prefixed(local.text),
    GroupMessageLocalState.removed => kGroupMessageUnsent,
    GroupMessageLocalState.undecryptable => kGroupMessageUnreadable,
  };
}

/// An encrypted group's message this device has not opened yet.
const kGroupEncryptedPlaceholder = 'Encrypted message';

/// The time a group row shows and sorts by: its last message's, else the
/// group's last change.
DateTime? groupActivityTime(pb.Group group) {
  if (group.hasLastMessageAt()) return group.lastMessageAt.toDateTime();
  if (group.hasUpdatedAt()) return group.updatedAt.toDateTime();
  return group.hasCreatedAt() ? group.createdAt.toDateTime() : null;
}

/// A message that a search found and the thread could not page back to.
const kGroupFoundTooFarBack =
    'That message is too far back to open here. Scroll up to find it.';
