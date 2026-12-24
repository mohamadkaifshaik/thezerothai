import 'package:dzeroth/features/communities/domain/community_look.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/display/app_scene.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';

pb.Community _community({
  int members = 3100,
  int plans = 0,
  int posts = 0,
  pb.CommunityCategory? category,
}) => pb.Community(
  communityId: 'c1',
  name: 'Chess club',
  memberCount: Int64(members),
  plansThisWeek: plans,
  newPostCount: posts,
  category: category,
);

void main() {
  test('the facts name the members, then the plans of the week', () {
    expect(communityFacts(_community()), '3.1K members');
    expect(communityFacts(_community(members: 1)), '1 member');
    expect(
      communityFacts(_community(plans: 1)),
      '3.1K members, 1 plan this week',
    );
    // The server counts to 20 and no further.
    expect(communityPlansText(_community(plans: 20)), '20+ plans this week');
  });

  test('the news are the new posts, else the plans, else none', () {
    expect(communityNews(_community(posts: 1, plans: 2)), '1 new post');
    expect(communityNews(_community(posts: 6)), '6 new posts');
    expect(communityNews(_community(posts: 100)), '99+ new posts');
    expect(communityNews(_community(plans: 2)), '2 plans this week');
    expect(communityNews(_community()), isNull);
  });

  test('the drawing fits the category', () {
    expect(
      communityScene(
        _community(category: pb.CommunityCategory.COMMUNITY_CATEGORY_FOOD),
      ),
      AppSceneKind.food,
    );
    expect(communityScene(_community()), sceneOf('c1'));
  });
}
