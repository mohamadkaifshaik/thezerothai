import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_header.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/features/posts/presentation/drafts/pending_posts_cubit.dart';
import 'package:dzeroth/features/profile/presentation/profile_screen.dart';
import 'package:dzeroth/features/timeline/data/timeline_repository.dart';
import 'package:dzeroth/features/timeline/data/timeline_store.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/helpers/profile_hero_finders.dart';
import '../../../../support/fixtures/posts_fixtures.dart';
import '../../../../support/fixtures/timeline_fixtures.dart';

class MockIdentityRepository extends Mock implements IdentityRepository {}

class MockGraphRepository extends Mock implements GraphRepository {}

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

/// The Posts tab under `ProfileHeader`.
void main() {
  late MockIdentityRepository identityRepository;
  late MockGraphRepository graphRepository;
  late MockTimelineRepository timeline;
  late MockPostsRepository posts;
  late MockOnboardingBloc onboardingBloc;
  late PendingPostsCubit pending;

  final targetFeed = FeedKey.user('target-uid');
  final ownFeed = FeedKey.user('viewer-uid');

  setUp(() {
    identityRepository = MockIdentityRepository();
    graphRepository = MockGraphRepository();
    timeline = MockTimelineRepository();
    posts = MockPostsRepository();
    onboardingBloc = MockOnboardingBloc();
    pending = PendingPostsCubit();
    when(() => graphRepository.cached(any())).thenReturn(null);
    when(() => timeline.rateLimitedFor()).thenReturn(null);
    when(() => timeline.sinceRefresh(any())).thenReturn(null);
    when(() => timeline.sinceRefreshAttempt(any())).thenReturn(null);
    when(() => posts.removedPosts).thenAnswer((_) => const Stream.empty());
  });

  setUpAll(() => registerFallbackValue(const FeedKey.home()));

  tearDown(() => pending.close());

  void arrange({
    required String profileUserId,
    Set<String> features = const {'posts'},
    int postsCount = 2,
    bool blocking = false,
  }) {
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        enabledFeatures: features,
        profile: identity.Profile(userId: 'viewer-uid', handle: 'viewer'),
      ),
    );
    when(() => identityRepository.getProfile(handle: 'kaif')).thenAnswer(
      (_) async => identity.Profile(
        userId: profileUserId,
        handle: 'kaif',
        displayName: 'Kaif',
        postsCount: Int64(postsCount),
      ),
    );
    when(() => graphRepository.profileRelationshipFor(profileUserId))
        .thenAnswer(
          (_) async => ProfileRelationship(
            relationship: graph.Relationship(
              userId: profileUserId,
              blocking: blocking,
            ),
          ),
        );
  }

  void stubFeed(FeedKey key, TimelineSnapshot snapshot) {
    when(() => timeline.cached(key)).thenAnswer((_) async => snapshot);
    when(() => timeline.refresh(key)).thenAnswer((_) async => snapshot);
  }

  Future<void> open(
    WidgetTester tester, {
    ThemeData? theme,
    double textScale = 1,
    bool keepSize = false,

    /// False while a sending row is on screen: its progress bar animates
    /// forever, so pumpAndSettle would time out.
    bool settle = true,
  }) async {
    // The 3:1 band and the taller header need a taller screen to
    // build the first posts of the lazy list.
    if (!keepSize) {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<IdentityRepository>.value(
            value: identityRepository,
          ),
          RepositoryProvider<GraphRepository>.value(value: graphRepository),
          RepositoryProvider<TimelineRepository>.value(value: timeline),
          RepositoryProvider<PostsRepository>.value(value: posts),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
            BlocProvider<PendingPostsCubit>.value(value: pending),
          ],
          child: MaterialApp(
            theme: theme ?? appLightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: const ProfileScreen(handle: 'kaif'),
          ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
      await tester.pump();
    }
  }

  testWidgets('another profile: header, Posts tab and its posts', (
    tester,
  ) async {
    arrange(profileUserId: 'target-uid');
    stubFeed(targetFeed, snapshotOf([2, 1], authorId: 'target-uid'));
    pending.add(
      PendingPost(
        localId: 'k',
        text: 'my pending post',
        author: common.AuthorSnapshot(userId: 'viewer-uid', handle: 'viewer'),
        createdAt: DateTime.now(),
      ),
    );

    await open(tester);

    expect(
      find.descendant(
        of: find.byType(ProfileHeader),
        matching: find.text('Kaif'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(AppTabBar), matching: find.text('Posts')),
      findsOneWidget,
    ); // the tab; the hero's stat is "2" over "Posts"
    expect(heroStatText('posts', 2), findsOneWidget);
    expect(find.text('post 2'), findsOneWidget);
    expect(find.text('post 1'), findsOneWidget);
    // Someone else's profile never shows the viewer's pending posts.
    expect(find.text('my pending post'), findsNothing);
    // The Replies tab needs the `replies` sub-feature.
    expect(find.text('Replies'), findsNothing);
  });

  testWidgets('Replies is absent even with the replies feature enabled', (
    tester,
  ) async {
    final repliesFeed = FeedKey.user('viewer-uid', includeReplies: true);
    arrange(profileUserId: 'viewer-uid', features: {'posts', 'replies'});
    stubFeed(ownFeed, snapshotOf([2, 1], authorId: 'viewer-uid'));
    await open(tester);
    expect(find.text('Replies'), findsNothing);
    verifyNever(() => timeline.cached(repliesFeed));
    verifyNever(() => timeline.refresh(repliesFeed));
  });

  testWidgets('profile tabs form one equal-width group', (tester) async {
    arrange(profileUserId: 'viewer-uid', features: {'posts', 'replies'});
    stubFeed(ownFeed, snapshotOf([1], authorId: 'viewer-uid'));
    await open(tester);

    final bar = tester.widget<AppTabBar>(find.byType(AppTabBar));
    expect(bar.tabs.map((tab) => tab.label), ['Posts', 'Articles']);
    expect(bar.style, AppTabBarStyle.zNotifications);
    expect(bar.semanticLabel, 'Profile timelines');
    // Two labels fit their equal shares: no scroller, the tabs split the row.
    expect(
      find.descendant(
        of: find.byType(AppTabBar),
        matching: find.byType(SingleChildScrollView),
      ),
      findsNothing,
    );
    final cells = find.descendant(
      of: find.byType(AppTabBar),
      matching: find.byType(InkWell),
    );
    expect(cells, findsNWidgets(2));
    expect(
      tester.getSize(cells.at(0)).width,
      moreOrLessEquals(tester.getSize(cells.at(1)).width),
    );
  });

  for (final entry in {'dark': appDarkTheme, 'light': appLightTheme}.entries) {
    for (final width in const [360.0, 600.0, 1200.0]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        testWidgets(
          'responsive matrix (W1-9): ${entry.key} ${width.toInt()}dp x$scale '
          'header, tabs and posts do not overflow',
          (tester) async {
            arrange(
              profileUserId: 'viewer-uid',
              features: {'posts', 'replies'},
            );
            stubFeed(ownFeed, snapshotOf([2, 1], authorId: 'viewer-uid'));
            tester.view.physicalSize = Size(width, 2400);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            await open(
              tester,
              theme: entry.value,
              textScale: scale,
              keepSize: true,
            );

            expect(tester.takeException(), isNull);
            expect(find.text('Replies'), findsNothing);
            expect(find.text('post 2'), findsOneWidget);
          },
        );
      }
    }
  }

  testWidgets('own empty Posts tab offers a Write a post action', (
    tester,
  ) async {
    arrange(profileUserId: 'viewer-uid', postsCount: 0);
    stubFeed(ownFeed, snapshotOf([], authorId: 'viewer-uid'));
    await open(tester);

    expect(find.text("You haven't posted yet"), findsOneWidget);
    expect(find.text('Write a post'), findsOneWidget);
  });

  testWidgets("another profile's empty Posts tab has no action", (
    tester,
  ) async {
    arrange(profileUserId: 'target-uid', postsCount: 0);
    stubFeed(targetFeed, snapshotOf([], authorId: 'target-uid'));
    await open(tester);

    expect(find.text("@kaif hasn't posted yet"), findsOneWidget);
    expect(find.text('Write a post'), findsNothing);
  });

  testWidgets('own profile: pending post above the feed, count shown', (
    tester,
  ) async {
    arrange(profileUserId: 'viewer-uid');
    stubFeed(ownFeed, snapshotOf([2, 1], authorId: 'viewer-uid'));
    pending.add(
      PendingPost(
        localId: 'k',
        text: 'my pending post',
        author: common.AuthorSnapshot(userId: 'viewer-uid', handle: 'viewer'),
        createdAt: DateTime.now(),
      ),
    );

    await open(tester, settle: false);

    expect(find.text('my pending post'), findsOneWidget);
    expect(find.text('Posting...'), findsOneWidget);
    expect(find.text('post 2'), findsOneWidget);
  });

  testWidgets('deleting an own post removes it and decrements the count', (
    tester,
  ) async {
    arrange(profileUserId: 'viewer-uid');
    stubFeed(ownFeed, snapshotOf([2, 1], authorId: 'viewer-uid'));
    when(
      () => posts.deletePost(
        postId: postId(2),
        idempotencyKey: any(named: 'idempotencyKey'),
      ),
    ).thenAnswer((_) async {});

    await open(tester);
    expect(heroStatText('posts', 2), findsOneWidget);

    await tester.tap(find.byTooltip('More options').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(AppPillButton, 'Delete'));
    await tester.pumpAndSettle();

    expect(find.text('post 2'), findsNothing);
    expect(find.text('post 1'), findsOneWidget);
    expect(heroStatText('posts', 1), findsOneWidget);
  });

  testWidgets('blocked by the viewer: banner first, posts only after "Show '
      'posts"', (tester) async {
    arrange(
      profileUserId: 'target-uid',
      features: const {'posts', 'graph'},
      blocking: true,
    );
    stubFeed(targetFeed, snapshotOf([2, 1], authorId: 'target-uid'));

    await open(tester);

    expect(find.text('You blocked @kaif ·'), findsOneWidget);
    expect(find.text('post 2'), findsNothing);
    // Nothing is requested while the posts stay hidden.
    verifyNever(() => timeline.cached(any()));
    verifyNever(() => timeline.refresh(any()));

    await tester.tap(find.text('Show posts'));
    await tester.pumpAndSettle();

    expect(find.text('post 2'), findsOneWidget);
    expect(find.text('You blocked @kaif ·'), findsNothing);
  });

  testWidgets('muted author: posts stay visible', (tester) async {
    arrange(profileUserId: 'target-uid', features: const {'posts', 'graph'});
    when(() => graphRepository.profileRelationshipFor('target-uid')).thenAnswer(
      (_) async => ProfileRelationship(
        relationship: graph.Relationship(userId: 'target-uid', muting: true),
      ),
    );
    stubFeed(targetFeed, snapshotOf([2], authorId: 'target-uid'));

    await open(tester);

    expect(find.textContaining('You blocked'), findsNothing);
    expect(find.text('post 2'), findsOneWidget);
  });

  testWidgets('empty: own and other profiles say so', (tester) async {
    arrange(profileUserId: 'viewer-uid', postsCount: 0);
    stubFeed(ownFeed, const TimelineSnapshot(sinceToken: 's'));
    await open(tester);
    expect(find.text("You haven't posted yet"), findsOneWidget);
  });

  testWidgets('empty: another profile', (tester) async {
    arrange(profileUserId: 'target-uid', postsCount: 0);
    stubFeed(targetFeed, const TimelineSnapshot(sinceToken: 's'));
    await open(tester);
    expect(find.text("@kaif hasn't posted yet"), findsOneWidget);
  });

  testWidgets('posts flag off: placeholder body and no timeline RPC', (
    tester,
  ) async {
    arrange(profileUserId: 'target-uid', features: const {});

    await open(tester);

    expect(find.text("This profile's posts are coming soon."), findsOneWidget);
    expect(heroStat('posts'), findsNothing);
    verifyNever(() => timeline.cached(any()));
    verifyNever(() => timeline.refresh(any()));
  });

  testWidgets('dark mode, wide layout: no overflow', (tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    arrange(profileUserId: 'target-uid');
    stubFeed(targetFeed, snapshotOf([2, 1], authorId: 'target-uid'));

    await open(tester, theme: appDarkTheme);

    expect(tester.takeException(), isNull);
    expect(find.text('post 2'), findsOneWidget);
  });

  group('tapping profile on posts', () {
    Future<List<String>> openWithRouter(
      WidgetTester tester, {
      required String profileUserId,
      required String postAuthorId,
    }) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      arrange(profileUserId: profileUserId);
      stubFeed(
        FeedKey.user(profileUserId),
        snapshotOf([1], authorId: postAuthorId),
      );

      final pushed = <String>[];
      final router = GoRouter(
        initialLocation: '/profile/kaif',
        routes: [
          GoRoute(
            path: '/profile/:handle',
            builder: (context, state) =>
                ProfileScreen(handle: state.pathParameters['handle']!),
          ),
          GoRoute(
            path: '/u/:userId',
            builder: (context, state) {
              pushed.add('/u/${state.pathParameters['userId']}');
              return const Scaffold(body: Text('pushed profile'));
            },
          ),
          GoRoute(
            path: '/post/:id',
            builder: (context, state) {
              pushed.add('/post/${state.pathParameters['id']}');
              return const Scaffold(body: Text('pushed post'));
            },
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<IdentityRepository>.value(
              value: identityRepository,
            ),
            RepositoryProvider<GraphRepository>.value(value: graphRepository),
            RepositoryProvider<TimelineRepository>.value(value: timeline),
            RepositoryProvider<PostsRepository>.value(value: posts),
          ],
          child: MultiBlocProvider(
            providers: [
              BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
              BlocProvider<PendingPostsCubit>.value(value: pending),
            ],
            child: MaterialApp.router(
              theme: appLightTheme,
              routerConfig: router,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return pushed;
    }

    testWidgets(
      'own profile: tapping own avatar or author name does not push a duplicate profile',
      (tester) async {
        final pushed = await openWithRouter(
          tester,
          profileUserId: 'viewer-uid',
          postAuthorId: 'viewer-uid',
        );

        await tester.tap(
          find.bySemanticsLabel('Open profile of @hviewer-uid'),
        );
        await tester.pumpAndSettle();
        expect(pushed, isEmpty);

        await tester.tap(find.text('@hviewer-uid').first);
        await tester.pumpAndSettle();
        expect(pushed, isEmpty);
      },
    );

    testWidgets(
      'other profile: tapping the same profile avatar or author name does not push a duplicate profile',
      (tester) async {
        final pushed = await openWithRouter(
          tester,
          profileUserId: 'target-uid',
          postAuthorId: 'target-uid',
        );

        await tester.tap(
          find.bySemanticsLabel('Open profile of @htarget-uid'),
        );
        await tester.pumpAndSettle();
        expect(pushed, isEmpty);

        await tester.tap(find.text('@htarget-uid').first);
        await tester.pumpAndSettle();
        expect(pushed, isEmpty);
      },
    );

    testWidgets(
      'profile: tapping a different author on a post still opens their profile',
      (tester) async {
        final pushed = await openWithRouter(
          tester,
          profileUserId: 'target-uid',
          postAuthorId: 'other-uid',
        );

        await tester.tap(
          find.bySemanticsLabel('Open profile of @hother-uid'),
        );
        await tester.pumpAndSettle();
        expect(pushed, ['/u/other-uid']);
      },
    );
  });
}
