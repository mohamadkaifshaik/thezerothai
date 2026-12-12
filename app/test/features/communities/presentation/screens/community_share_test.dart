import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/share/native_share.dart';
import 'package:dzeroth/core/share/share_links.dart';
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
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fixtures/timeline_fixtures.dart';
import '../../../../support/rigs/theme_harness.dart';

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockCommunities extends Mock implements CommunitiesRepository {}

class _MockTabs extends Mock implements HomeTabsRepository {}

class _MockGraph extends Mock implements GraphRepository {}

class _NoNativeShare implements NativeShare {
  const _NoNativeShare();

  @override
  bool get isAvailable => false;

  @override
  Future<NativeShareStatus> shareUrl(String url, {Rect? anchor}) async =>
      NativeShareStatus.unavailable;
}

const _id = '1234567890123456789';
const _origin = 'https://dzeroth.com';

/// "Share Community" in the community options menu: Copy link puts exactly
/// `<origin>/communities/<id>` on the clipboard, at phone and wide widths, for
/// every role; no share origin means no entry.
void main() {
  final feed = FeedKey.community(_id);
  late MockTimelineRepository timeline;
  late MockPostsRepository posts;
  late _MockCommunities communities;
  late _MockTabs tabs;
  late _MockOnboarding onboarding;
  late List<String> clipboard;

  setUpAll(() => registerFallbackValue(HomeTabKind.community));

  setUp(() {
    timeline = MockTimelineRepository();
    posts = MockPostsRepository();
    communities = _MockCommunities();
    tabs = _MockTabs();
    onboarding = _MockOnboarding();
    clipboard = [];
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
    when(() => timeline.sinceRefresh(feed)).thenReturn(null);
    when(() => timeline.sinceRefreshAttempt(feed)).thenReturn(null);
    when(() => timeline.rateLimitedFor()).thenReturn(null);
    when(() => timeline.cached(feed)).thenAnswer((_) async => snapshotOf([]));
    when(() => timeline.refresh(feed)).thenAnswer((_) async => snapshotOf([]));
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

  void stubRole(pb.CommunityRole role) {
    when(() => communities.getCommunity(_id)).thenAnswer(
      (_) async => pb.GetCommunityResponse(
        community: pb.Community(
          communityId: _id,
          name: 'Chess club',
          memberCount: Int64(3),
          viewerRole: role,
        ),
      ),
    );
  }

  Future<void> open(
    WidgetTester tester, {
    bool scope = true,
    Size size = const Size(390, 1600),
  }) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            clipboard.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null),
    );
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'viewer', handle: 'me'),
        enabledFeatures: const {'communities', 'posts'},
      ),
    );
    await pumpThemed(
      tester,
      ShareLinksScope(
        links: scope
            ? const ShareLinks(origin: _origin, nativeShare: _NoNativeShare())
            : null,
        child: MultiRepositoryProvider(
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
      ),
      size: size,
      useScaffold: false,
    );
  }

  Finder menu() => find.byTooltip('Community options');

  test('the community link is the origin and the in-app route only', () {
    const links = ShareLinks(origin: _origin);
    expect(links.communityUrl(_id), '$_origin/communities/$_id');
    expect(links.communityUrl(_id), '$_origin${AppRouter.communityPath(_id)}');
  });

  for (final (label, size) in [
    ('phone', const Size(390, 1600)),
    ('wide', const Size(1024, 1600)),
  ]) {
    for (final role in [
      pb.CommunityRole.COMMUNITY_ROLE_NONE,
      pb.CommunityRole.COMMUNITY_ROLE_MEMBER,
      pb.CommunityRole.COMMUNITY_ROLE_BANNED,
      pb.CommunityRole.COMMUNITY_ROLE_OWNER,
    ]) {
      testWidgets('$label, ${role.name}: Copy link copies the community link', (
        tester,
      ) async {
        stubRole(role);
        await open(tester, size: size);
        expect(menu(), findsOneWidget);
        expect(tester.getSize(menu()).shortestSide, greaterThanOrEqualTo(48));
        await tester.tap(menu());
        await tester.pumpAndSettle();
        await tester.tap(find.text('Share Community'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy link'));
        await tester.pumpAndSettle();
        expect(clipboard, ['$_origin/communities/$_id']);
        expect(find.text('Copied to clipboard'), findsOneWidget);
      });
    }
  }

  testWidgets('no share origin: no Share Community entry', (tester) async {
    stubRole(pb.CommunityRole.COMMUNITY_ROLE_MEMBER);
    await open(tester, scope: false);
    await tester.tap(menu());
    await tester.pumpAndSettle();
    expect(find.text('Share Community'), findsNothing);
  });
}
