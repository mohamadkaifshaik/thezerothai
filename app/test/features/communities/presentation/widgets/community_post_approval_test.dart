import 'package:dzeroth/features/communities/domain/community_role.dart';
import 'package:dzeroth/features/communities/presentation/bloc/create_community_cubit.dart';
import 'package:dzeroth/features/communities/presentation/create_community_screen.dart';
import 'package:dzeroth/features/posts/domain/reply_audience.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts;
import 'package:dzeroth/shared/widgets/post/card/post_context_label.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';

void main() {
  test('post approval reads OFF when never set, and is on for NEW_MEMBERS '
      'and ALL', () {
    final never = pb.Community();
    expect(
      effectivePostApproval(never),
      pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_OFF,
    );
    expect(never.postApprovalOn, isFalse);
    for (final on in [
      pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_NEW_MEMBERS,
      pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_ALL,
    ]) {
      expect(pb.Community(postApproval: on).postApprovalOn, isTrue);
    }
  });

  test('a held post takes no reply and says why', () {
    for (final state in [
      posts.CommunityPostState.COMMUNITY_POST_STATE_PENDING,
      posts.CommunityPostState.COMMUNITY_POST_STATE_DECLINED,
    ]) {
      final view = posts.PostView(post: posts.Post(communityPostState: state));
      expect(heldByCommunity(view.post), isTrue);
      expect(replyKnownNotAllowed(view), isTrue);
      expect(replyNotAllowedHint(view), kHeldReplyHint);
    }
    expect(heldByCommunity(posts.Post()), isFalse);
  });

  testWidgets('the picker marks the choice, explains it and reports taps', (
    tester,
  ) async {
    pb.CommunityPostApproval? picked;
    await pumpThemed(
      tester,
      CommunityPostApprovalPicker(
        selected: pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_NEW_MEMBERS,
        onChanged: (v) => picked = v,
      ),
      size: const Size(320, 640),
    );
    expect(find.text('Post approval'), findsOneWidget);
    expect(find.textContaining('joined in the last 7 days'), findsOneWidget);
    await tester.tap(find.text('Everyone'));
    expect(picked, pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_ALL);
    expectNoOverflow(tester);
  });

  testWidgets('a held post is labelled waiting or not approved', (
    tester,
  ) async {
    await pumpThemed(
      tester,
      Column(
        children: [
          PostContextLabel.communityHeld(name: 'Chess', declined: false),
          PostContextLabel.communityHeld(name: 'Chess', declined: true),
        ],
      ),
    );
    expect(find.text('Waiting for approval in Chess'), findsOneWidget);
    expect(find.text('Not approved in Chess'), findsOneWidget);
  });
}
