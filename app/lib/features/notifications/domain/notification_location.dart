import '../../../core/router/app_router.dart';
import '../../../core/session/user_ids.dart';
import '../../beacons/domain/beacon_text_rules.dart' show isBeaconId;
import '../../messages/domain/conversation_id.dart';

/// Wire value of a follow notification's `type` (FCM data and the enum
/// `NOTIFICATION_TYPE_FOLLOW` both mean it).
const kNotificationTypeFollow = 'follow';

/// Wire values of the two protected-account types (the enums `NOTIFICATION_TYPE_FOLLOW_REQUEST` and `..._FOLLOW_ACCEPTED`).
/// Neither names
/// a post.
const kNotificationTypeFollowRequest = 'follow_request';
const kNotificationTypeFollowAccepted = 'follow_accepted';

/// Wire value of a direct-message push. It is push-only: there is
/// no notification row, and its FCM data carries `conversationId` only.
const kNotificationTypeMessage = 'message';

/// Wire values of silent data-only messaging nudges (`CommitConversation` /
/// Welcome creation and `MarkConversationRead`). They never show a banner or
/// bump the unread badge; they wake the open thread / MLS sync pipeline.
const kNotificationTypeMessageSync = 'message_sync';
const kNotificationTypeMessageRead = 'message_read';

/// Wire values of a group chat push (`group_message`, shown with generic
/// text) and its silent sync nudge (`group_sync`: a commit or a welcome). Both
/// carry the group id in `conversationId`; neither has a notification row.
const kNotificationTypeGroupMessage = 'group_message';
const kNotificationTypeGroupSync = 'group_sync';

/// Wire value of the silent nudge the server sends to a user's own devices
/// after they mark their notifications seen on one of them (backend
/// `TypeBadgeSync`). It names nothing and opens nothing: the device clears its
/// posted activity notifications and its badge.
const kNotificationTypeBadgeSync = 'badge_sync';

bool isGroupNotificationType(String type) =>
    type == kNotificationTypeGroupMessage || type == kNotificationTypeGroupSync;

/// Wire values of the four plan types (`NOTIFICATION_TYPE_BEACON_REQUEST`,
/// `..._BEACON_ACCEPTED`, `..._BEACON_CANCELLED`, `..._BEACON_UPDATED`). Each
/// names a beacon (`beaconId` in the row and in the push data), never a post.
const kNotificationTypeBeaconRequest = 'beacon_request';
const kNotificationTypeBeaconAccepted = 'beacon_accepted';
const kNotificationTypeBeaconCancelled = 'beacon_cancelled';
const kNotificationTypeBeaconUpdated = 'beacon_updated';

bool isBeaconNotificationType(String type) =>
    type == kNotificationTypeBeaconRequest ||
    type == kNotificationTypeBeaconAccepted ||
    type == kNotificationTypeBeaconCancelled ||
    type == kNotificationTypeBeaconUpdated;

/// Wire values of the community types (`NOTIFICATION_TYPE_COMMUNITY_*`): a
/// moderator banned, unbanned or removed you, or the owner made you a
/// moderator, removed you as one or made you the owner. Each names a community (`communityId` in the row and in
/// the push data), never a post.
const kNotificationTypeCommunityBanned = 'community_banned';
const kNotificationTypeCommunityUnbanned = 'community_unbanned';
const kNotificationTypeCommunityModeratorAdded = 'community_moderator_added';
const kNotificationTypeCommunityModeratorRemoved =
    'community_moderator_removed';
const kNotificationTypeCommunityRemoved = 'community_removed';
const kNotificationTypeCommunityOwner = 'community_owner';

/// Someone asked to join a private community you own or moderate (opens its
/// Join requests); your request to join one was approved (opens it).
const kNotificationTypeCommunityJoinRequest = 'community_join_request';
const kNotificationTypeCommunityJoinApproved = 'community_join_approved';

/// A moderator approved or declined your post waiting in a community (opens
/// the community).
const kNotificationTypeCommunityPostApproved = 'community_post_approved';
const kNotificationTypeCommunityPostDeclined = 'community_post_declined';

/// Wire value of a Full Story milestone (`..._STORY_IMPACT_MILESTONE`): your
/// notes reached a number of people. Nobody did it and it names nothing; the
/// row opens your own profile, a push the notifications.
const kNotificationTypeStoryImpact = 'story_impact';

/// Wire values of the three types about a Full Story note: readers' context
/// stands under your post, your note is shown under a post, or it is not
/// (`..._STORY_CONTEXT_ON_POST`, `..._STORY_NOTE_PUBLISHED`,
/// `..._STORY_NOTE_DECLINED`). Nobody did it alone; each opens the post.
const kNotificationTypeStoryContext = 'story_context';
const kNotificationTypeStoryNotePublished = 'story_note_published';
const kNotificationTypeStoryNoteDeclined = 'story_note_declined';

bool isCommunityNotificationType(String type) =>
    type == kNotificationTypeCommunityBanned ||
    type == kNotificationTypeCommunityUnbanned ||
    type == kNotificationTypeCommunityModeratorAdded ||
    type == kNotificationTypeCommunityModeratorRemoved ||
    type == kNotificationTypeCommunityRemoved ||
    type == kNotificationTypeCommunityOwner ||
    type == kNotificationTypeCommunityJoinRequest ||
    type == kNotificationTypeCommunityJoinApproved ||
    type == kNotificationTypeCommunityPostApproved ||
    type == kNotificationTypeCommunityPostDeclined;

/// A community id: the 19-digit Snowflake decimal.
final RegExp _communityId = RegExp(r'^[0-9]{19}$');

/// The app location a notification (in-app row or tapped push) opens: the
/// actor's profile for a follow or an accepted request, the Follow requests
/// screen for a request, the conversation for a direct message, the
/// post for everything else (a deleted post shows "this post isn't
/// available"). Null when it names neither. Ids are percent-encoded; the one
/// place both the list and the push tap use.
///
/// A message push opens `/messages/<conversationId>` only when that path is on
/// the deep-link allowlist (32 lower-case hex); any other id, or none, opens
/// nothing, and never falls through to the post or profile cases.
String? notificationLocation({
  required String type,
  required String postId,
  required String actorId,
  String conversationId = '',
  String beaconId = '',
  String communityId = '',
}) {
  if (isCommunityNotificationType(type)) {
    // A community row or push opens the community; a malformed id opens
    // nothing and never falls through to the post or profile cases.
    if (!_communityId.hasMatch(communityId)) return null;
    return type == kNotificationTypeCommunityJoinRequest
        ? AppRouter.communityRequestsPath(communityId)
        : AppRouter.communityPath(communityId);
  }
  if (isBeaconNotificationType(type)) {
    // A plan row or push opens the plan; a malformed id opens nothing and
    // never falls through to the post or profile cases.
    return isBeaconId(beaconId) ? AppRouter.planPath(beaconId) : null;
  }
  if (isGroupNotificationType(type)) {
    // A group id has the conversation id shape (32 lower-case hex); anything
    // else opens nothing.
    return isConversationId(conversationId)
        ? AppRouter.groupPath(conversationId)
        : null;
  }
  if (type == kNotificationTypeMessage ||
      type == kNotificationTypeMessageSync ||
      type == kNotificationTypeMessageRead) {
    // The raw id is checked before any path is built, so an encoded id
    // (`%61...`) is dropped, not decoded into something that matches.
    return isConversationId(conversationId)
        ? AppRouter.messagePath(conversationId)
        : null;
  }
  if (type == kNotificationTypeStoryImpact) {
    // [actorId] is the reader's own id when the caller knows it.
    return actorId.isEmpty
        ? AppRouter.notificationsPath
        : AppRouter.profileByIdPath(actorId);
  }
  if (type == kNotificationTypeFollowRequest) {
    return AppRouter.followRequestsPath;
  }
  if (type != kNotificationTypeFollow &&
      type != kNotificationTypeFollowAccepted &&
      postId.isNotEmpty) {
    return AppRouter.postPath(postId);
  }
  // An actor that is gone arrives as the tombstone id (or as nothing): there
  // is no profile to open.
  if (actorId.isNotEmpty && !isUnavailableUserId(actorId)) {
    return AppRouter.profileByIdPath(actorId);
  }
  return null;
}
