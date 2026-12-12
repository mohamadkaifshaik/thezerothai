import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/messaging/v1/messaging.pb.dart' as pb;
import '../../../../gen/dzeroth/messaging/v1/messaging.pbenum.dart';
import '../../presentation/messaging_error_messages.dart';
import '../domain/group_crypto.dart';

// The words of group chats, in one place.

const kGroupsTitle = 'Groups';
const kNewGroupTitle = 'New group';
const kGroupNameLabel = 'Group name';
const kGroupInfoTitle = 'Group info';
const kGroupEncryptedNote =
    'Messages in this group are end-to-end encrypted. Only its members can read them.';
const kGroupPlainNote = 'Messages in this group are not end-to-end encrypted.';
const kGroupWaitingForWelcome =
    'This device is waiting to be added to the group\'s encryption. Messages appear once a member\'s app adds it.';
const kGroupUntrusted =
    'This group\'s encryption includes a device that belongs to no member. Sending is paused until it is removed.';
const kGroupMessageUnsent = 'This message was unsent';
const kGroupMessageUnreadable = 'This message can\'t be read on this device';
const kGroupMessageWaiting = 'Decrypting…';
const kGroupMessageUnverified = 'Couldn\'t verify who sent this message';
const kGroupDeletedMember = 'Deleted account';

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
    };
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
    _ => '',
  };
}

/// The inbox row's preview of [group].
String groupPreview(pb.Group group, {required String ownUserId}) {
  if (group.lastSnippet.isNotEmpty) {
    final who = group.lastSenderId == ownUserId ? 'You' : null;
    return who == null ? group.lastSnippet : '$who: ${group.lastSnippet}';
  }
  if (group.encryption == GroupEncryption.GROUP_ENCRYPTION_MLS &&
      group.lastEvent == GroupEventKind.GROUP_EVENT_KIND_TEXT) {
    return 'Encrypted message';
  }
  return '${group.memberCount} members';
}
