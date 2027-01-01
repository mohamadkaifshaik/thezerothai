import '../../../core/icons/dz_icon_data.dart';
import '../../../core/icons/dz_icons.dart';
import 'notification_location.dart';

/// What the banner of a push of [type] says while the app is open: [title]
/// stands where the person's name is not known (or not the point), [action] is
/// what happened.
({String title, String action, DzIconData icon}) socialPushCopy(
  String type,
) => switch (type) {
  'reply' => (
    title: 'New reply',
    action: 'Replied to your post',
    icon: DzIcons.reply,
  ),
  'mention' => (
    title: 'New mention',
    action: 'Mentioned you in a post',
    icon: DzIcons.at,
  ),
  'quote' => (
    title: 'New quote',
    action: 'Quoted your post',
    icon: DzIcons.quote,
  ),
  'like' => (title: 'New like', action: 'Liked your post', icon: DzIcons.like),
  'repost' => (
    title: 'New repost',
    action: 'Reposted your post',
    icon: DzIcons.repost,
  ),
  'follow' => (
    title: 'New follower',
    action: 'Started following you',
    icon: DzIcons.personAdd,
  ),
  'follow_request' => (
    title: 'New follow request',
    action: 'Requested to follow you',
    icon: DzIcons.personAdd,
  ),
  'follow_accepted' => (
    title: 'Follow request accepted',
    action: 'Accepted your follow request',
    icon: DzIcons.check,
  ),
  'beacon_request' => (
    title: 'New join request',
    action: 'Asked to join your plan',
    icon: DzIcons.plans,
  ),
  'beacon_accepted' => (
    title: 'Request accepted',
    action: 'Accepted your plan request',
    icon: DzIcons.calendarCheck,
  ),
  'beacon_cancelled' => (
    title: 'Plan cancelled',
    action: 'A plan you joined was cancelled',
    icon: DzIcons.plans,
  ),
  'beacon_updated' => (
    title: 'Plan updated',
    action: 'A plan you joined was updated',
    icon: DzIcons.plans,
  ),
  kNotificationTypeCommunityBanned => (
    title: 'Banned from a community',
    action: 'Banned you from a community',
    icon: DzIcons.people,
  ),
  kNotificationTypeCommunityUnbanned => (
    title: 'Ban lifted',
    action: 'Lifted your ban from a community',
    icon: DzIcons.people,
  ),
  kNotificationTypeCommunityModeratorAdded => (
    title: 'You are a moderator now',
    action: 'Made you a moderator of a community',
    icon: DzIcons.people,
  ),
  kNotificationTypeCommunityModeratorRemoved => (
    title: 'No longer a moderator',
    action: 'Removed you as a moderator of a community',
    icon: DzIcons.people,
  ),
  kNotificationTypeCommunityRemoved => (
    title: 'Removed from a community',
    action: 'Removed you from a community',
    icon: DzIcons.people,
  ),
  kNotificationTypeCommunityOwner => (
    title: 'You own a community now',
    action: 'Made you the owner of a community',
    icon: DzIcons.people,
  ),
  kNotificationTypeCommunityJoinRequest => (
    title: 'New request to join',
    action: 'Asked to join a private community you moderate',
    icon: DzIcons.people,
  ),
  kNotificationTypeCommunityJoinApproved => (
    title: 'You are in',
    action: 'Approved your request to join a community',
    icon: DzIcons.people,
  ),
  kNotificationTypeCommunityPostApproved => (
    title: 'Post approved',
    action: 'Approved your post in a community',
    icon: DzIcons.people,
  ),
  kNotificationTypeCommunityPostDeclined => (
    title: 'Post not approved',
    action: "Didn't approve your post in a community",
    icon: DzIcons.people,
  ),
  kNotificationTypeStoryImpact => (
    title: 'Your context is helping people',
    action: 'Your Full Story notes reached a new milestone',
    icon: DzIcons.book,
  ),
  kNotificationTypeStoryContext => (
    title: 'Readers added context to your post',
    action: 'People found it helpful',
    icon: DzIcons.book,
  ),
  kNotificationTypeStoryNotePublished => (
    title: 'Your note is live',
    action: 'People found your context helpful',
    icon: DzIcons.book,
  ),
  kNotificationTypeStoryNoteDeclined => (
    title: "Your note isn't shown",
    action: "People didn't find it helpful enough this time",
    icon: DzIcons.book,
  ),
  _ => (title: 'New notification', action: 'Tap to view', icon: DzIcons.bell),
};
