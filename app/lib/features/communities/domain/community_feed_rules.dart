import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import 'community_role.dart';

/// The reply permission the server stamps on every post of a community feed
/// for [community]'s viewer (`applyCommunityReplyHint`): ALLOWED for an
/// owner, moderator or member of an ACTIVE community, NOT_ALLOWED otherwise.
posts.ReplyPermission communityReplyPermissionFor(pb.Community community) {
  final active =
      community.status == pb.CommunityStatus.COMMUNITY_STATUS_ACTIVE ||
      community.status == pb.CommunityStatus.COMMUNITY_STATUS_UNSPECIFIED;
  return active && community.role.isMember
      ? posts.ReplyPermission.REPLY_PERMISSION_ALLOWED
      : posts.ReplyPermission.REPLY_PERMISSION_NOT_ALLOWED;
}

/// Whether a loaded community feed was stamped for another standing than the
/// viewer has now (joined or left since, on this screen or elsewhere): some
/// row says ALLOWED or NOT_ALLOWED and it is not what [community] gives. A
/// since-refresh never re-sends saved rows, so such a feed has to be read
/// again from page one. Rows without a stamp (an older server) never count.
bool communityFeedRepliesStale(
  Iterable<posts.PostView> views,
  pb.Community community,
) {
  final want = communityReplyPermissionFor(community);
  for (final view in views) {
    final got = view.viewerReplyPermission;
    if (got == posts.ReplyPermission.REPLY_PERMISSION_UNSPECIFIED) continue;
    if (got != want) return true;
  }
  return false;
}

/// What the empty Posts tab invites the viewer to do.
enum CommunityEmptyAction {
  /// A non-member of an ACTIVE community: Join.
  join,

  /// A member who may post here: write the first post.
  post,

  /// Nothing to offer (banned, archived, or a member who may not post).
  none,
}

/// The empty Posts tab's copy and call to action.
class CommunityEmptyFeed {
  const CommunityEmptyFeed({
    required this.title,
    required this.subtitle,
    required this.action,
  });

  /// The empty feed for [community] (null while it loads). [banned] is the
  /// join control's banned state; [canCompose] is the screen's "Post" rule
  /// (joined, not archived, `posts` on, not protected).
  factory CommunityEmptyFeed.of(
    pb.Community? community, {
    required bool banned,
    required bool canCompose,
  }) {
    const title = 'No posts yet';
    if (community == null) {
      return const CommunityEmptyFeed(
        title: title,
        subtitle: 'Posts in this Community will show up here.',
        action: CommunityEmptyAction.none,
      );
    }
    if (community.status == pb.CommunityStatus.COMMUNITY_STATUS_ARCHIVED) {
      return const CommunityEmptyFeed(
        title: title,
        subtitle: 'This Community is archived, so no one can post here.',
        action: CommunityEmptyAction.none,
      );
    }
    if (banned) {
      return const CommunityEmptyFeed(
        title: title,
        subtitle: 'Posts in this Community will show up here.',
        action: CommunityEmptyAction.none,
      );
    }
    if (!community.role.isMember) {
      return const CommunityEmptyFeed(
        title: title,
        subtitle: 'Join this Community to start the conversation.',
        action: CommunityEmptyAction.join,
      );
    }
    if (canCompose) {
      return const CommunityEmptyFeed(
        title: title,
        subtitle: 'Be the first to post in this Community.',
        action: CommunityEmptyAction.post,
      );
    }
    return const CommunityEmptyFeed(
      title: title,
      subtitle: 'Posts in this Community will show up here.',
      action: CommunityEmptyAction.none,
    );
  }

  final String title;
  final String subtitle;
  final CommunityEmptyAction action;
}
