import 'package:dzeroth/core/icons/dz_icons.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/domain/graph_list_extra.dart';
import 'package:dzeroth/features/graph/presentation/graph_list_screen.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/graph/v1/graph.pb.dart' as graph;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/layout/app_back_header.dart';
import 'package:dzeroth/shared/widgets/user/follow_pill.dart';
import 'package:dzeroth/shared/widgets/user/verified_badge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/helpers/geometry.dart';
import '../../../support/helpers/verified_ticks.dart';

class MockIdentityRepository extends Mock implements IdentityRepository {}

class MockGraphRepository extends Mock implements GraphRepository {}

void main() {
  late MockIdentityRepository identityRepository;
  late MockGraphRepository graphRepository;

  setUp(() {
    identityRepository = MockIdentityRepository();
    graphRepository = MockGraphRepository();
    when(
      () => graphRepository.commonGround(any(), hosting: any(named: 'hosting')),
    ).thenAnswer((_) async => const []);
  });

  Widget wrap(Widget child) {
    return MultiRepositoryProvider(
      providers: [
        RepositoryProvider<IdentityRepository>.value(value: identityRepository),
        RepositoryProvider<GraphRepository>.value(value: graphRepository),
      ],
      child: MaterialApp(home: child),
    );
  }

  testWidgets('uses the uid passed via extra, without calling GetProfile', (
    tester,
  ) async {
    when(
      () => graphRepository.listFollowers(
        userId: 'target-uid',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async => const GraphPage(items: [], nextPageToken: ''));
    when(
      () => graphRepository.listFollowing(
        userId: 'target-uid',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async => const GraphPage(items: [], nextPageToken: ''));

    await tester.pumpWidget(
      wrap(const GraphListScreen(handle: 'kaif', userId: 'target-uid')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Followers'), findsOneWidget);
    expect(find.text('Following'), findsOneWidget);
    // No display name from the caller (a deep link): the handle is the title.
    expect(find.text('@kaif'), findsOneWidget);
    verifyNever(
      () => identityRepository.getProfile(handle: any(named: 'handle')),
    );
  });

  testWidgets('resolves the uid via GetProfile when extra is not provided', (
    tester,
  ) async {
    when(() => identityRepository.getProfile(handle: 'kaif')).thenAnswer(
      (_) async => identity.Profile(userId: 'resolved-uid', handle: 'kaif'),
    );
    when(
      () => graphRepository.listFollowers(
        userId: 'resolved-uid',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer(
      (_) async => GraphPage(
        items: [
          graph.UserListItem(
            user: common.AuthorSnapshot(
              userId: 'f1',
              handle: 'follower1',
              displayName: 'Follower One',
            ),
            relationship: graph.Relationship(
              followState: graph.FollowState.FOLLOW_STATE_FOLLOWING,
            ),
          ),
        ],
        nextPageToken: '',
      ),
    );
    when(
      () => graphRepository.listFollowing(
        userId: 'resolved-uid',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async => const GraphPage(items: [], nextPageToken: ''));

    await tester.pumpWidget(wrap(const GraphListScreen(handle: 'kaif')));
    await tester.pumpAndSettle();

    expect(find.text('@follower1'), findsOneWidget);
    // The row's FollowButton must come from the list item, not a separate
    // GetRelationships round trip. Scoped to the OutlinedButton
    // because the "Following" tab label shares the text.
    expect(find.widgetWithText(FollowPill, 'Following'), findsOneWidget);
    verifyNever(() => graphRepository.relationshipFor(any()));
  });

  group('one useful line per person', () {
    setUp(() {
      for (final list in [
        graphRepository.listFollowers,
        graphRepository.listFollowing,
      ]) {
        when(
          () => list(
            userId: any(named: 'userId'),
            pageSize: any(named: 'pageSize'),
            pageToken: any(named: 'pageToken'),
          ),
        ).thenAnswer(
          (_) async => GraphPage(
            items: [
              for (final id in ['a', 'b'])
                graph.UserListItem(
                  user: common.AuthorSnapshot(
                    userId: id,
                    handle: id,
                    displayName: 'Person $id',
                  ),
                  bio: 'Bio of $id',
                ),
            ],
            nextPageToken: '',
          ),
        );
      }
      when(
        () =>
            graphRepository.commonGround(any(), hosting: any(named: 'hosting')),
      ).thenAnswer(
        (_) async => [
          graph.CommonGround(
            userId: 'a',
            community: graph.CommonCommunity(
              communityId: '1',
              name: 'Quiet Readers',
            ),
          ),
        ],
      );
    });

    testWidgets('what you share, else their bio', (tester) async {
      await tester.pumpWidget(
        wrap(const GraphListScreen(handle: 'kaif', userId: 'target-uid')),
      );
      await tester.pumpAndSettle();
      expect(find.text('In Quiet Readers with you'), findsOneWidget);
      expect(find.text('Bio of a'), findsNothing);
      expect(find.text('Bio of b'), findsOneWidget);
      verify(() => graphRepository.commonGround(['a', 'b'], hosting: false))
          .called(1);
    });

    testWidgets('your own Following also asks what they host', (tester) async {
      await tester.pumpWidget(
        wrap(
          const GraphListScreen(
            handle: 'me',
            userId: 'me',
            viewerUserId: 'me',
            initialTab: GraphListTab.following,
          ),
        ),
      );
      await tester.pumpAndSettle();
      verify(() => graphRepository.commonGround(['a', 'b'], hosting: true))
          .called(1);
    });

    testWidgets('the tabs carry the counts, but not beside a third tab', (
      tester,
    ) async {
      GraphListScreen screen(String viewer) => GraphListScreen(
        key: ValueKey(viewer),
        handle: 'kaif',
        userId: 'target-uid',
        viewerUserId: viewer,
        followersCount: 2100,
        followingCount: 310,
      );
      await tester.pumpWidget(wrap(screen('target-uid')));
      await tester.pumpAndSettle();
      expect(find.text('Followers, 2.1K'), findsOneWidget);
      expect(find.text('Following, 310'), findsOneWidget);

      await tester.pumpWidget(wrap(screen('someone')));
      await tester.pumpAndSettle();
      expect(find.text('Followers'), findsOneWidget);
      expect(find.text('Followers you know'), findsOneWidget);
    });
  });

  testWidgets('shows a retry view when resolving the uid fails', (
    tester,
  ) async {
    when(() => identityRepository.getProfile(handle: 'ghost'))
        .thenThrow(const NotFoundException("doesn't exist"));

    await tester.pumpWidget(wrap(const GraphListScreen(handle: 'ghost')));
    await tester.pumpAndSettle();

    expect(find.text("This account doesn't exist."), findsOneWidget);
  });

  graph.UserListItem item(int i) => graph.UserListItem(
    user: common.AuthorSnapshot(
      userId: 'u$i',
      handle: 'user$i',
      displayName: 'User $i',
    ),
    relationship: graph.Relationship(
      followState: graph.FollowState.FOLLOW_STATE_NONE,
    ),
  );

  void stubFollowing(GraphPage page) {
    when(
      () => graphRepository.listFollowing(
        userId: 'target-uid',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async => page);
  }

  for (final tab in GraphListTab.values) {
    testWidgets('${tab.name} rows navigate to the selected profile', (
      tester,
    ) async {
      when(
        () => graphRepository.listFollowers(
          userId: 'target-uid',
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer((_) async => GraphPage(items: [item(7)], nextPageToken: ''));
      stubFollowing(GraphPage(items: [item(7)], nextPageToken: ''));
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => GraphListScreen(
              handle: 'kaif',
              userId: 'target-uid',
              initialTab: tab,
            ),
          ),
          GoRoute(
            path: '/u/:userId',
            builder: (_, state) => Scaffold(
              body: Text('Profile ${state.pathParameters['userId']}'),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        RepositoryProvider<GraphRepository>.value(
          value: graphRepository,
          child: MaterialApp.router(routerConfig: router),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('User 7'));
      await tester.pumpAndSettle();
      expect(
        router.routerDelegate.currentConfiguration.last.matchedLocation,
        '/u/u7',
      );
      expect(find.text('Profile u7'), findsOneWidget);
    });
  }

  testWidgets('45 followers load as 3 pages with no duplicates', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    stubFollowing(const GraphPage(items: [], nextPageToken: ''));
    final tokens = <String>[];
    when(
      () => graphRepository.listFollowers(
        userId: 'target-uid',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((invocation) async {
      final token = invocation.namedArguments[#pageToken] as String;
      tokens.add(token);
      return switch (token) {
        '' => GraphPage(
          items: [for (var i = 0; i < 20; i++) item(i)],
          nextPageToken: 'p2',
        ),
        'p2' => GraphPage(
          items: [for (var i = 20; i < 40; i++) item(i)],
          nextPageToken: 'p3',
        ),
        _ => GraphPage(
          items: [for (var i = 40; i < 45; i++) item(i)],
          nextPageToken: '',
        ),
      };
    });

    await tester.pumpWidget(
      wrap(const GraphListScreen(handle: 'kaif', userId: 'target-uid')),
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 8; i++) {
      await tester.drag(find.byType(ListView).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
    }

    expect(tokens, ['', 'p2', 'p3']);
    expect(find.text('@user44', skipOffstage: false), findsOneWidget);
    expect(find.text('@user0', skipOffstage: false), findsNothing);
  });

  testWidgets('empty followers shows an empty state', (tester) async {
    stubFollowing(const GraphPage(items: [], nextPageToken: ''));
    when(
      () => graphRepository.listFollowers(
        userId: 'target-uid',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenAnswer((_) async => const GraphPage(items: [], nextPageToken: ''));

    await tester.pumpWidget(
      wrap(const GraphListScreen(handle: 'kaif', userId: 'target-uid')),
    );
    await tester.pumpAndSettle();

    expect(find.text('No followers yet.'), findsOneWidget);
  });

  testWidgets('rate-limited shows a friendly view with no auto-retry', (
    tester,
  ) async {
    stubFollowing(const GraphPage(items: [], nextPageToken: ''));
    when(
      () => graphRepository.listFollowers(
        userId: 'target-uid',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).thenThrow(const RateLimitedException('slow down'));

    await tester.pumpWidget(
      wrap(const GraphListScreen(handle: 'kaif', userId: 'target-uid')),
    );
    await tester.pumpAndSettle(const Duration(seconds: 30));

    verify(
      () => graphRepository.listFollowers(
        userId: 'target-uid',
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    ).called(1);
    expect(find.textContaining('a bit too fast'), findsOneWidget);
    expect(find.byType(FollowPill), findsNothing);
  });

  testWidgets('the Following tab loads lazily and honors initialTab', (
    tester,
  ) async {
    stubFollowing(GraphPage(items: [item(1)], nextPageToken: ''));

    await tester.pumpWidget(
      wrap(
        const GraphListScreen(
          handle: 'kaif',
          userId: 'target-uid',
          initialTab: GraphListTab.following,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('@user1'), findsOneWidget);
    verifyNever(
      () => graphRepository.listFollowers(
        userId: any(named: 'userId'),
        pageSize: any(named: 'pageSize'),
        pageToken: any(named: 'pageToken'),
      ),
    );
  });

  group('PROTECTED_ACCOUNT (ADR-0025 D4)', () {
    testWidgets('a protected state replaces the error, with no Retry', (
      tester,
    ) async {
      stubFollowing(const GraphPage(items: [], nextPageToken: ''));
      when(
        () => graphRepository.listFollowers(
          userId: 'target-uid',
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer((_) async => throw const ProtectedAccountException());

      await tester.pumpWidget(
        wrap(const GraphListScreen(handle: 'kaif', userId: 'target-uid')),
      );
      await tester.pumpAndSettle();

      expect(find.text('This list is protected'), findsOneWidget);
      expect(
        find.text('Only approved followers can see who follows @kaif.'),
        findsOneWidget,
      );
      expect(find.text('Retry'), findsNothing);
      expect(findDz(DzIcons.lock), findsOneWidget);
    });

    testWidgets('the Following tab says whose list it is', (tester) async {
      when(
        () => graphRepository.listFollowers(
          userId: 'target-uid',
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer((_) async => const GraphPage(items: [], nextPageToken: ''));
      when(
        () => graphRepository.listFollowing(
          userId: 'target-uid',
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer((_) async => throw const ProtectedAccountException());

      await tester.pumpWidget(
        wrap(
          const GraphListScreen(
            handle: 'kaif',
            userId: 'target-uid',
            initialTab: GraphListTab.following,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Only approved followers can see who @kaif follows.'),
        findsOneWidget,
      );
    });

    testWidgets('other errors keep the error view with Retry', (tester) async {
      stubFollowing(const GraphPage(items: [], nextPageToken: ''));
      when(
        () => graphRepository.listFollowers(
          userId: 'target-uid',
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer((_) async => throw const NetworkException('offline'));

      await tester.pumpWidget(
        wrap(const GraphListScreen(handle: 'kaif', userId: 'target-uid')),
      );
      await tester.pumpAndSettle();

      expect(find.text('This list is protected'), findsNothing);
      expect(find.text('Retry'), findsOneWidget);
    });
  });

  group('the title tick', () {
    void stubEmpty(String userId) {
      when(
        () => graphRepository.listFollowers(
          userId: userId,
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer((_) async => const GraphPage(items: [], nextPageToken: ''));
      when(
        () => graphRepository.listFollowing(
          userId: userId,
          pageSize: any(named: 'pageSize'),
          pageToken: any(named: 'pageToken'),
        ),
      ).thenAnswer((_) async => const GraphPage(items: [], nextPageToken: ''));
    }

    Finder header() => find.byType(AppBackHeader);

    for (final (brand, subscriber, kind) in kTickCases) {
      testWidgets('from the extra: ${tickCaseName(brand, subscriber, kind)}', (
        tester,
      ) async {
        stubEmpty('target-uid');
        await tester.pumpWidget(
          wrap(
            GraphListScreen.forRoute(
              handle: 'kaif',
              extra: GraphListExtra(
                userId: 'target-uid',
                displayName: 'Kaif',
                verified: brand,
                subscriptionVerified: subscriber,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.descendant(of: header(), matching: find.text('Kaif')),
          findsOneWidget,
        );
        expect(shownTick(tester, within: header()), kind);
        if (kind != null) {
          expectTickAfterName(tester, find.text('Kaif'), 800);
        }
      });
    }

    testWidgets('a nameless extra puts the tick after the @handle title', (
      tester,
    ) async {
      stubEmpty('target-uid');
      await tester.pumpWidget(
        wrap(
          GraphListScreen.forRoute(
            handle: 'kaif',
            extra: const GraphListExtra(
              userId: 'target-uid',
              displayName: '',
              subscriptionVerified: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(shownTick(tester, within: header()), VerifiedKind.person);
      expectTickAfterName(tester, find.text('@kaif'), 800);
    });

    for (final extra in <Object?>[null, 'not an extra']) {
      testWidgets('a deep link (extra: $extra) titles @handle with no tick, '
          'even for a verified profile', (tester) async {
        when(() => identityRepository.getProfile(handle: 'kaif')).thenAnswer(
          (_) async => identity.Profile(
            userId: 'resolved-uid',
            handle: 'kaif',
            displayName: 'Kaif',
            verified: true,
            subscriptionVerified: true,
          ),
        );
        stubEmpty('resolved-uid');
        await tester.pumpWidget(
          wrap(GraphListScreen.forRoute(handle: 'kaif', extra: extra)),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(
          find.descendant(of: header(), matching: find.text('@kaif')),
          findsOneWidget,
        );
        expect(shownTick(tester, within: header()), isNull);
        expect(find.byType(VerifiedBadge), findsNothing);
      });
    }

    testWidgets('a long name gives way to the tick at 320 and 2x text', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 700);
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      const long =
          'A very long display name that would fill the whole header and '
          'then some more words again';
      stubEmpty('target-uid');
      await tester.pumpWidget(
        wrap(
          GraphListScreen.forRoute(
            handle: 'kaif',
            extra: const GraphListExtra(
              userId: 'target-uid',
              displayName: long,
              verified: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expectNoOverflow(tester);
      expectTickAfterName(tester, find.text(long), 320);
    });
  });
}
