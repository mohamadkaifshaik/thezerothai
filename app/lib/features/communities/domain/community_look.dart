import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../shared/format/view_count.dart';
import '../../../shared/widgets/primitives/display/app_scene.dart';
import 'community_role.dart';

/// The drawing of [community]: one of its category's, else the one its id
/// gives it.
AppSceneKind communityScene(pb.Community community) {
  final own = sceneOf(community.communityId);
  final fitting = switch (community.category) {
    pb.CommunityCategory.COMMUNITY_CATEGORY_SPORTS => const [
      AppSceneKind.court,
      AppSceneKind.bike,
    ],
    pb.CommunityCategory.COMMUNITY_CATEGORY_FOOD => const [AppSceneKind.food],
    pb.CommunityCategory.COMMUNITY_CATEGORY_ART => const [AppSceneKind.coffee],
    pb.CommunityCategory.COMMUNITY_CATEGORY_LEARNING => const [
      AppSceneKind.books,
    ],
    _ => [own],
  };
  return fitting[own.index % fitting.length];
}

/// "1 member", "3.1K members".
String communityMembersText(pb.Community community) {
  final count = community.memberCount.toInt();
  return count == 1 ? '1 member' : '${formatCompactCount(count)} members';
}

/// "4 plans this week"; null when there is none to tell of.
String? communityPlansText(pb.Community community) =>
    switch (community.plansThisWeek) {
      0 => null,
      1 => '1 plan this week',
      >= 20 => '20+ plans this week', // the server counts no further
      final n => '$n plans this week',
    };

/// The line under a community's name: "3.1K members, 4 plans this week".
String communityFacts(pb.Community community) => [
  communityMembersText(community),
  ?communityPlansText(community),
  if (community.isPrivate) 'private',
].join(', ');

/// What is new in one of the viewer's own: new posts, else the plans of the
/// week; null when nothing is.
String? communityNews(pb.Community community) =>
    switch (community.newPostCount) {
      0 => communityPlansText(community),
      1 => '1 new post',
      >= 100 => '99+ new posts',
      final n => '$n new posts',
    };
