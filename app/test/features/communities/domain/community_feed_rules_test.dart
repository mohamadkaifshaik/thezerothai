import 'package:dzeroth/features/communities/domain/community_feed_rules.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import 'package:flutter_test/flutter_test.dart';

pb.Community _community(
  pb.CommunityRole role, {
  pb.CommunityStatus status = pb.CommunityStatus.COMMUNITY_STATUS_ACTIVE,
}) => pb.Community(communityId: '1', viewerRole: role, status: status);

posts.PostView _view(posts.ReplyPermission p) =>
    posts.PostView(viewerReplyPermission: p);

void main() {
  const allowed = posts.ReplyPermission.REPLY_PERMISSION_ALLOWED;
  const notAllowed = posts.ReplyPermission.REPLY_PERMISSION_NOT_ALLOWED;
  const unset = posts.ReplyPermission.REPLY_PERMISSION_UNSPECIFIED;

  group('communityReplyPermissionFor (the server rule)', () {
    for (final (role, want) in [
      (pb.CommunityRole.COMMUNITY_ROLE_OWNER, allowed),
      (pb.CommunityRole.COMMUNITY_ROLE_MODERATOR, allowed),
      (pb.CommunityRole.COMMUNITY_ROLE_MEMBER, allowed),
      (pb.CommunityRole.COMMUNITY_ROLE_BANNED, notAllowed),
      (pb.CommunityRole.COMMUNITY_ROLE_NONE, notAllowed),
      (pb.CommunityRole.COMMUNITY_ROLE_UNSPECIFIED, notAllowed),
    ]) {
      test('${role.name} in an active community: ${want.name}', () {
        expect(communityReplyPermissionFor(_community(role)), want);
      });
    }
    test('a member of an archived community may not reply', () {
      expect(
        communityReplyPermissionFor(
          _community(
            pb.CommunityRole.COMMUNITY_ROLE_MEMBER,
            status: pb.CommunityStatus.COMMUNITY_STATUS_ARCHIVED,
          ),
        ),
        notAllowed,
      );
    });
  });

  group('communityFeedRepliesStale', () {
    final member = _community(pb.CommunityRole.COMMUNITY_ROLE_MEMBER);
    final outsider = _community(pb.CommunityRole.COMMUNITY_ROLE_NONE);

    test('rows stamped for an outsider are stale once the viewer joined', () {
      expect(communityFeedRepliesStale([_view(notAllowed)], member), isTrue);
    });
    test('rows stamped for a member are stale once the viewer left', () {
      expect(communityFeedRepliesStale([_view(allowed)], outsider), isTrue);
    });
    test('rows that match the standing are current', () {
      expect(communityFeedRepliesStale([_view(allowed)], member), isFalse);
      expect(communityFeedRepliesStale([_view(notAllowed)], outsider), isFalse);
    });
    test('unstamped rows (an older server) and no rows never count', () {
      expect(communityFeedRepliesStale([_view(unset)], member), isFalse);
      expect(communityFeedRepliesStale(const [], member), isFalse);
    });
  });

  group('CommunityEmptyFeed', () {
    final member = _community(pb.CommunityRole.COMMUNITY_ROLE_MEMBER);
    test('loading: no action', () {
      final e = CommunityEmptyFeed.of(null, banned: false, canCompose: false);
      expect(e.action, CommunityEmptyAction.none);
      expect(e.title, 'No posts yet');
    });
    test('an outsider is invited to join', () {
      final e = CommunityEmptyFeed.of(
        _community(pb.CommunityRole.COMMUNITY_ROLE_NONE),
        banned: false,
        canCompose: false,
      );
      expect(e.action, CommunityEmptyAction.join);
    });
    test('a member who may post is invited to post', () {
      final e = CommunityEmptyFeed.of(member, banned: false, canCompose: true);
      expect(e.action, CommunityEmptyAction.post);
    });
    test('a member who may not post (protected, posts off) gets no action', () {
      final e = CommunityEmptyFeed.of(member, banned: false, canCompose: false);
      expect(e.action, CommunityEmptyAction.none);
    });
    test('banned: no action, never Join', () {
      final e = CommunityEmptyFeed.of(
        _community(pb.CommunityRole.COMMUNITY_ROLE_BANNED),
        banned: true,
        canCompose: false,
      );
      expect(e.action, CommunityEmptyAction.none);
    });
    test('archived: no action, and it says why', () {
      final e = CommunityEmptyFeed.of(
        _community(
          pb.CommunityRole.COMMUNITY_ROLE_NONE,
          status: pb.CommunityStatus.COMMUNITY_STATUS_ARCHIVED,
        ),
        banned: false,
        canCompose: false,
      );
      expect(e.action, CommunityEmptyAction.none);
      expect(e.subtitle, contains('archived'));
    });
  });
}
