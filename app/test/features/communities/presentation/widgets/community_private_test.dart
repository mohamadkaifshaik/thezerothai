import 'package:dzeroth/features/communities/domain/community_role.dart';
import 'package:dzeroth/features/communities/presentation/bloc/community_detail_state.dart';
import 'package:dzeroth/features/communities/presentation/widgets/community_header.dart';
import 'package:dzeroth/features/communities/presentation/widgets/community_join_control.dart';
import 'package:dzeroth/features/communities/presentation/widgets/community_private_view.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/theme_harness.dart';

pb.Community _community({
  bool private = true,
  pb.CommunityRole role = pb.CommunityRole.COMMUNITY_ROLE_NONE,
}) => pb.Community(
  communityId: '1987654321098765432',
  name: 'Chess club',
  visibility: private
      ? pb.CommunityVisibility.COMMUNITY_VISIBILITY_PRIVATE
      : pb.CommunityVisibility.COMMUNITY_VISIBILITY_PUBLIC,
  viewerRole: role,
);

CommunityJoinState _join(pb.Community c, {bool joining = false}) =>
    CommunityHeader.joinStateOf(
      CommunityDetailState(community: c, joinedOptimistically: joining),
    );

void main() {
  test('a private community is asked to join, and shows Requested while '
      'the request waits', () {
    expect(_community().isPrivate, isTrue);
    expect(_join(_community()), CommunityJoinState.request);
    expect(_join(_community(), joining: true), CommunityJoinState.requested);
    expect(
      _join(_community(role: pb.CommunityRole.COMMUNITY_ROLE_REQUESTED)),
      CommunityJoinState.requested,
    );
    expect(
      _join(_community(role: pb.CommunityRole.COMMUNITY_ROLE_MEMBER)),
      CommunityJoinState.joined,
    );
    expect(
      _join(_community(role: pb.CommunityRole.COMMUNITY_ROLE_BANNED)),
      CommunityJoinState.banned,
    );
    // A public community is joined at once, as before.
    expect(_join(_community(private: false)), CommunityJoinState.join);
    expect(
      _join(_community(private: false), joining: true),
      CommunityJoinState.joined,
    );
  });

  testWidgets('the row control says Request and Requested, each 48 dp', (
    tester,
  ) async {
    var asked = 0;
    var withdrew = 0;
    await pumpThemed(
      tester,
      Column(
        children: [
          CommunityJoinControl(
            state: CommunityJoinState.request,
            name: 'Chess club',
            onJoin: () => asked++,
          ),
          CommunityJoinControl(
            state: CommunityJoinState.requested,
            name: 'Go club',
            onLeave: () => withdrew++,
          ),
        ],
      ),
    );
    expect(find.bySemanticsLabel('Request to join Chess club'), findsOneWidget);
    expect(
      find.bySemanticsLabel('Requested to join Go club, withdraw'),
      findsOneWidget,
    );
    await tester.tap(find.text('Request'));
    await tester.tap(find.text('Requested'));
    expect((asked, withdrew), (1, 1));
    expect(
      tester.getSize(find.byType(CommunityJoinControl).first).height,
      greaterThanOrEqualTo(48),
    );
  });

  testWidgets('the locked Posts tab offers Request to join, then says the '
      'request waits', (tester) async {
    var asked = 0;
    await pumpThemed(
      tester,
      CommunityPrivateView(
        join: CommunityJoinState.request,
        onRequest: () => asked++,
      ),
      size: const Size(320, 600),
    );
    expect(find.text('This community is private'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('community-private-request')));
    expect(asked, 1);
    expectNoOverflow(tester);

    await pumpThemed(
      tester,
      const CommunityPrivateView(join: CommunityJoinState.requested),
      size: const Size(320, 600),
    );
    expect(find.textContaining('waiting for a moderator'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('community-private-request')),
      findsNothing,
    );
  });

  testWidgets('the requests banner counts and opens the requests', (
    tester,
  ) async {
    var opened = 0;
    await pumpThemed(
      tester,
      CommunityRequestsBanner(count: 3, onReview: () => opened++),
      size: const Size(320, 200),
    );
    expect(find.text('Requests to join'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(
      find.bySemanticsLabel('3 people asked to join, review requests'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('community-requests-banner')));
    expect(opened, 1);
    expect(
      tester
          .getSize(find.byKey(const ValueKey('community-requests-banner')))
          .height,
      greaterThanOrEqualTo(48),
    );
  });
}
