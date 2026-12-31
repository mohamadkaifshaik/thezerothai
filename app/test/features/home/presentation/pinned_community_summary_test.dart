import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/home/presentation/widgets/pinned_community_summary.dart';
import 'package:dzeroth/features/lists/data/home_tabs_repository.dart';
import 'package:dzeroth/features/lists/domain/home_tab_entry.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/rigs/theme_harness.dart';

class _MockCommunities extends Mock implements CommunitiesRepository {}

class _MockTabs extends Mock implements HomeTabsRepository {}

/// The box over the feed of a community pinned to Home.
void main() {
  late _MockCommunities communities;
  late _MockTabs tabs;

  setUpAll(() => registerFallbackValue(HomeTabKind.community));

  setUp(() {
    communities = _MockCommunities();
    when(() => communities.enabled).thenReturn(true);
    tabs = _MockTabs();
    when(() => tabs.changes).thenAnswer((_) => const Stream.empty());
    when(() => tabs.isPinned(any(), any())).thenReturn(true);
    when(() => tabs.isFull).thenReturn(false);
    when(() => tabs.writeUnavailable).thenReturn(false);
  });

  pb.Community community(pb.CommunityRole role, {bool private = true}) =>
      pb.Community(
        communityId: '7',
        name: 'Chess club',
        memberCount: Int64(12),
        visibility: private
            ? pb.CommunityVisibility.COMMUNITY_VISIBILITY_PRIVATE
            : pb.CommunityVisibility.COMMUNITY_VISIBILITY_PUBLIC,
        viewerRole: role,
      );

  Future<void> open(WidgetTester tester, pb.Community shown) async {
    when(() => communities.getCommunity('7'))
        .thenAnswer((_) async => pb.GetCommunityResponse(community: shown));
    await pumpThemed(
      tester,
      PinnedCommunitySummary(
        communityId: '7',
        communities: communities,
        tabs: tabs,
      ),
      size: const Size(360, 800),
    );
    await tester.pumpAndSettle();
  }

  final button = find.byType(AppPillButton);
  String label(WidgetTester tester) =>
      tester.widget<AppPillButton>(button).label;

  testWidgets('a private community is asked to join, then shows the request, '
      'which can be withdrawn', (tester) async {
    when(
      () => communities.joinCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: '7',
      ),
    ).thenAnswer(
      (_) async => community(pb.CommunityRole.COMMUNITY_ROLE_REQUESTED),
    );
    when(
      () => communities.leaveCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: '7',
      ),
    ).thenAnswer((_) async => community(pb.CommunityRole.COMMUNITY_ROLE_NONE));
    await open(tester, community(pb.CommunityRole.COMMUNITY_ROLE_NONE));
    expect(label(tester), 'Request');

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(label(tester), 'Requested');

    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(
      find.text('Withdraw your request to join Chess club?'),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(AppPillButton, 'Withdraw'));
    await tester.pumpAndSettle();
    expect(label(tester), 'Request');
  });

  testWidgets('a member can leave, after a question', (tester) async {
    await open(
      tester,
      community(pb.CommunityRole.COMMUNITY_ROLE_MEMBER, private: false),
    );
    expect(label(tester), 'Joined');
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Leave Chess club?'), findsOneWidget);
  });

  testWidgets('the owner has no way to leave here', (tester) async {
    await open(
      tester,
      community(pb.CommunityRole.COMMUNITY_ROLE_OWNER, private: false),
    );
    expect(label(tester), 'Joined');
    expect(tester.widget<AppPillButton>(button).onPressed, isNull);
  });
}
