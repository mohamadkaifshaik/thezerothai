import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/communities/presentation/community_screen.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/lists/data/home_tabs_repository.dart';
import 'package:dzeroth/features/lists/domain/home_tab_entry.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/timeline/data/timeline_repository.dart';
import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as posts_pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/fixtures/timeline_fixtures.dart';
import '../../../../support/rigs/theme_harness.dart';

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockCommunities extends Mock implements CommunitiesRepository {}

class _MockTabs extends Mock implements HomeTabsRepository {}

class _MockGraph extends Mock implements GraphRepository {}

const _id = '1234567890123456789';

/// The feed follows the viewer's standing: after a Join or Leave (here or on
/// another screen) rows stamped for the old standing are read again from page
/// one; the empty Posts tab invites the viewer to Join or to post.
void main() {
  final feed = FeedKey.community(_id);
  late MockTimelineRepository timeline;
  late MockPostsRepository posts;
  late _MockCommunities communities;
  late _MockTabs tabs;
  late _MockOnboarding onboarding;

  setUpAll(() => registerFallbackValue(HomeTabKind.community));

  pb.Community community(pb.CommunityRole role) => pb.Community(
    communityId: _id,
    name: 'Chess club',
    memberCount: Int64(3),
    viewerRole: role,
    status: pb.CommunityStatus.COMMUNITY_STATUS_ACTIVE,
  );

  TimelineSnapshot stamped(posts_pb.ReplyPermission p) => TimelineSnapshot(
    entries: [
      for (final n in [2, 1])
        TimelineEntry.post(
          postId(n),
          postId(n),
          postView(n)..viewerReplyPermission = p,
        ),
    ],
    sinceToken: 's',
  );

  setUp(() {
    timeline = MockTimelineRepository();
    posts = MockPostsRepository();
    communities = _MockCommunities();
    tabs = _MockTabs();
    onboarding = _MockOnboarding();
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
    when(() => timeline.sinceRefresh(feed)).thenReturn(null);
    when(() => timeline.sinceRefreshAttempt(feed)).thenReturn(null);
    when(() => timeline.rateLimitedFor()).thenReturn(null);
    when(() => timeline.forgetFeed(feed)).thenAnswer((_) async {});
    when(() => tabs.changes).thenAnswer((_) => const Stream.empty());
    when(() => tabs.isPinned(any(), any())).thenReturn(false);
    when(() => tabs.isFull).thenReturn(false);
    when(() => tabs.writeUnavailable).thenReturn(false);
    when(
      () => communities.listMembers(
        communityId: any(named: 'communityId'),
        pageSize: any(named: 'pageSize'),
      ),
    ).thenAnswer((_) async => const CommunityMembersPage(members: []));
  });

  void stubFeed(TimelineSnapshot cached, [TimelineSnapshot? fresh]) {
    when(() => timeline.cached(feed)).thenAnswer((_) async => cached);
    when(() => timeline.refresh(feed)).thenAnswer((_) async => fresh ?? cached);
  }

  void stubRole(pb.CommunityRole role) {
    when(() => communities.getCommunity(_id)).thenAnswer(
      (_) async => pb.GetCommunityResponse(community: community(role)),
    );
  }

  Future<void> open(
    WidgetTester tester, {
    Set<String> features = const {'communities', 'posts'},
  }) async {
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'viewer', handle: 'me'),
        enabledFeatures: features,
      ),
    );
    await pumpThemed(
      tester,
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<TimelineRepository>.value(value: timeline),
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<CommunitiesRepository>.value(value: communities),
          RepositoryProvider<HomeTabsRepository>.value(value: tabs),
          RepositoryProvider<GraphRepository>.value(value: _MockGraph()),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: const CommunityScreen(communityId: _id),
        ),
      ),
      size: const Size(390, 1600),
      useScaffold: false,
    );
    await tester.pumpAndSettle();
  }

  const allowed = posts_pb.ReplyPermission.REPLY_PERMISSION_ALLOWED;
  const notAllowed = posts_pb.ReplyPermission.REPLY_PERMISSION_NOT_ALLOWED;

  testWidgets('Join: the feed is read again so members can reply', (
    tester,
  ) async {
    stubRole(pb.CommunityRole.COMMUNITY_ROLE_NONE);
    stubFeed(stamped(notAllowed));
    when(
      () => communities.joinCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: _id,
      ),
    ).thenAnswer(
      (_) async => community(pb.CommunityRole.COMMUNITY_ROLE_MEMBER),
    );
    await open(tester);
    verifyNever(() => timeline.forgetFeed(feed));

    when(() => timeline.refresh(feed))
        .thenAnswer((_) async => stamped(allowed));
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();

    verify(() => timeline.forgetFeed(feed)).called(1);
  });

  testWidgets('joined elsewhere: rows stamped for an outsider are read again '
      'on open, once', (tester) async {
    stubRole(pb.CommunityRole.COMMUNITY_ROLE_MEMBER);
    stubFeed(stamped(notAllowed));
    await open(tester);
    // The server keeps answering the old stamp: no loop.
    verify(() => timeline.forgetFeed(feed)).called(1);
  });

  testWidgets('rows that match the standing are never read again', (
    tester,
  ) async {
    stubRole(pb.CommunityRole.COMMUNITY_ROLE_MEMBER);
    stubFeed(stamped(allowed));
    await open(tester);
    verifyNever(() => timeline.forgetFeed(feed));
  });

  testWidgets('empty feed, outsider: Join Community joins', (tester) async {
    stubRole(pb.CommunityRole.COMMUNITY_ROLE_NONE);
    stubFeed(snapshotOf([]));
    when(
      () => communities.joinCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: _id,
      ),
    ).thenAnswer(
      (_) async => community(pb.CommunityRole.COMMUNITY_ROLE_MEMBER),
    );
    await open(tester);
    expect(
      find.text('Join this Community to start the conversation.'),
      findsOneWidget,
    );
    final cta = find.widgetWithText(AppPillButton, 'Join Community');
    expect(cta, findsOneWidget);
    expect(tester.getSize(cta).height, greaterThanOrEqualTo(48));

    await tester.tap(cta);
    await tester.pumpAndSettle();
    verify(
      () => communities.joinCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: _id,
      ),
    ).called(1);
    expect(find.text('Write the first post'), findsOneWidget);
  });

  testWidgets('empty feed, member: Write the first post', (tester) async {
    stubRole(pb.CommunityRole.COMMUNITY_ROLE_MEMBER);
    stubFeed(snapshotOf([]));
    await open(tester);
    expect(find.text('Write the first post'), findsOneWidget);
    expect(find.text('Join Community'), findsNothing);
  });

  testWidgets('empty feed, member with posts off: no call to action', (
    tester,
  ) async {
    stubRole(pb.CommunityRole.COMMUNITY_ROLE_MEMBER);
    stubFeed(snapshotOf([]));
    await open(tester, features: const {'communities'});
    expect(find.text('Write the first post'), findsNothing);
    expect(find.text('Join Community'), findsNothing);
  });

  testWidgets('empty feed, banned: no call to action', (tester) async {
    stubRole(pb.CommunityRole.COMMUNITY_ROLE_BANNED);
    stubFeed(snapshotOf([]));
    await open(tester);
    expect(find.text('Write the first post'), findsNothing);
    expect(find.text('Join Community'), findsNothing);
    expect(find.text('No posts yet'), findsOneWidget);
  });
}
