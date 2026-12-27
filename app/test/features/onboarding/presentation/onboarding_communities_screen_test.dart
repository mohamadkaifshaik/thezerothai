import 'package:dzeroth/core/network/app_exception.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/communities/data/communities_repository.dart';
import 'package:dzeroth/features/lists/data/home_tabs_repository.dart';
import 'package:dzeroth/features/lists/domain/home_tab_entry.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/onboarding/presentation/onboarding_communities_screen.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart'
    as communities_pb;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockCommunitiesRepository extends Mock
    implements CommunitiesRepository {}

class _MockHomeTabsRepository extends Mock implements HomeTabsRepository {}

void main() {
  late _MockOnboardingBloc onboardingBloc;
  late _MockCommunitiesRepository communitiesRepo;
  late _MockHomeTabsRepository homeTabsRepo;

  setUpAll(() {
    registerFallbackValue(const OnboardingCommunitiesStepFinished());
    registerFallbackValue(<HomeTabEntry>[]);
    registerFallbackValue(communities_pb.Community());
  });

  setUp(() {
    onboardingBloc = _MockOnboardingBloc();
    communitiesRepo = _MockCommunitiesRepository();
    homeTabsRepo = _MockHomeTabsRepository();

    when(() => homeTabsRepo.tabs).thenReturn(const []);
    when(() => homeTabsRepo.noteCommunityInfo(any())).thenReturn(null);
    when(() => homeTabsRepo.setTabs(any())).thenAnswer((_) async {});
    when(() => homeTabsRepo.selectFirstPinnedNext()).thenReturn(null);
  });

  Widget buildSubject(OnboardingState state) {
    whenListen(
      onboardingBloc,
      Stream<OnboardingState>.value(
        state.copyWith(communitiesStepPending: false),
      ),
      initialState: state,
    );
    final router = GoRouter(
      initialLocation: '/onboarding/communities',
      routes: [
        GoRoute(
          path: '/onboarding/communities',
          builder: (_, _) => const OnboardingCommunitiesScreen(),
        ),
        GoRoute(
          path: '/home',
          builder: (_, _) => const Scaffold(body: Text('HOME_LANDED')),
        ),
      ],
    );

    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<CommunitiesRepository>.value(value: communitiesRepo),
        RepositoryProvider<HomeTabsRepository>.value(value: homeTabsRepo),
      ],
      child: BlocProvider<OnboardingBloc>.value(
        value: onboardingBloc,
        child: MaterialApp.router(theme: appLightTheme, routerConfig: router),
      ),
    );
  }

  testWidgets('lists public communities, joins selected, and pins Home tabs', (
    tester,
  ) async {
    final publicCommunity = communities_pb.Community(
      communityId: '1000000000000000001',
      name: 'Indie Builders',
      description: 'Shipping calm software together.',
      memberCount: Int64(42),
      visibility:
          communities_pb.CommunityVisibility.COMMUNITY_VISIBILITY_PUBLIC,
    );
    final privateCommunity = communities_pb.Community(
      communityId: '1000000000000000002',
      name: 'Secret Club',
      visibility:
          communities_pb.CommunityVisibility.COMMUNITY_VISIBILITY_PRIVATE,
    );

    when(
      () => communitiesRepo.listCommunities(pageSize: any(named: 'pageSize')),
    ).thenAnswer(
      (_) async =>
          CommunitiesPage(communities: [publicCommunity, privateCommunity]),
    );
    when(
      () => communitiesRepo.joinCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: publicCommunity.communityId,
      ),
    ).thenAnswer((_) async => publicCommunity);

    final state = OnboardingState(
      status: OnboardingStatus.ready,
      profile: identity.Profile(userId: 'u1', handle: 'kaif'),
      enabledFeatures: const {'communities', 'lists'},
      communitiesStepPending: true,
    );

    await tester.pumpWidget(buildSubject(state));
    await tester.pumpAndSettle();

    expect(find.text('Indie Builders'), findsOneWidget);
    expect(find.text('Secret Club'), findsNothing);

    await tester.tap(find.text('Indie Builders'));
    await tester.pump();
    expect(find.text('Join 1 and go to Home'), findsOneWidget);

    await tester.tap(find.text('Join 1 and go to Home'));
    await tester.pumpAndSettle();

    verify(
      () => communitiesRepo.joinCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: publicCommunity.communityId,
      ),
    ).called(1);
    verify(
      () => homeTabsRepo.setTabs([
        const HomeTabEntry(
          kind: HomeTabKind.community,
          id: '1000000000000000001',
          title: 'Indie Builders',
        ),
      ]),
    ).called(1);
    verify(() => homeTabsRepo.selectFirstPinnedNext()).called(1);
    verify(() => onboardingBloc.add(const OnboardingCommunitiesStepFinished()))
        .called(1);
    expect(find.text('HOME_LANDED'), findsOneWidget);
  });

  testWidgets('Skip finishes the step and opens Home without joining', (
    tester,
  ) async {
    when(
      () => communitiesRepo.listCommunities(pageSize: any(named: 'pageSize')),
    ).thenAnswer((_) async => const CommunitiesPage(communities: []));

    final state = OnboardingState(
      status: OnboardingStatus.ready,
      profile: identity.Profile(userId: 'u1', handle: 'kaif'),
      enabledFeatures: const {'communities'},
      communitiesStepPending: true,
    );

    await tester.pumpWidget(buildSubject(state));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();

    verifyNever(
      () => communitiesRepo.joinCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: any(named: 'communityId'),
      ),
    );
    verify(() => onboardingBloc.add(const OnboardingCommunitiesStepFinished()))
        .called(1);
    expect(find.text('HOME_LANDED'), findsOneWidget);
  });

  testWidgets('a community that could not be joined is said and not pinned', (
    tester,
  ) async {
    communities_pb.Community community(int n, String name) =>
        communities_pb.Community(
          communityId: '100000000000000000$n',
          name: name,
          visibility:
              communities_pb.CommunityVisibility.COMMUNITY_VISIBILITY_PUBLIC,
        );
    final joins = community(1, 'Indie Builders');
    final fails = community(2, 'Night Runners');
    when(
      () => communitiesRepo.listCommunities(pageSize: any(named: 'pageSize')),
    ).thenAnswer((_) async => CommunitiesPage(communities: [joins, fails]));
    when(
      () => communitiesRepo.joinCommunity(
        idempotencyKey: any(named: 'idempotencyKey'),
        communityId: any(named: 'communityId'),
      ),
    ).thenAnswer((i) async {
      if (i.namedArguments[#communityId] == fails.communityId) {
        throw const NetworkException('offline');
      }
      return joins;
    });
    await tester.pumpWidget(
      buildSubject(
        OnboardingState(
          status: OnboardingStatus.ready,
          profile: identity.Profile(userId: 'u1', handle: 'kaif'),
          enabledFeatures: const {'communities', 'lists'},
          communitiesStepPending: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Indie Builders'));
    await tester.tap(find.text('Night Runners'));
    await tester.pump();
    await tester.tap(find.text('Join 2 and go to Home'));
    await tester.pumpAndSettle();

    final pinned =
        verify(() => homeTabsRepo.setTabs(captureAny())).captured.single
            as List<HomeTabEntry>;
    expect(pinned.map((t) => t.title), ['Indie Builders']);
    expect(find.text('HOME_LANDED'), findsOneWidget);
    expect(find.textContaining("Couldn't join Night Runners"), findsOneWidget);
  });
}
