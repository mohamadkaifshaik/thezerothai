import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/app/session_wiring.dart' show UnexpectedErrorReporter;
import 'package:dzeroth/core/feature_flags/service_feature_gate.dart';
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/storage/session_epoch.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/plan_card.dart';
import 'package:dzeroth/features/engagement/data/bookmarks_repository.dart';
import 'package:dzeroth/features/engagement/data/engagement_repository.dart';
import 'package:dzeroth/features/engagement/domain/saved_view.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/bookmarks_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bloc/engagement_cubit.dart';
import 'package:dzeroth/features/engagement/presentation/bookmarks_screen.dart';
import 'package:dzeroth/features/engagement/presentation/widgets/history_post_list.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/posts/data/posts_repository.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as beacons;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/posts/v1/posts.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/post/card/post_card.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:dzeroth/shared/widgets/primitives/inputs/app_search_box.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../support/fakes/fake_transport.dart';
import '../../../support/fixtures/beacons_fixtures.dart';
import '../../../support/fixtures/bookmarks_fixtures.dart';
import '../../../support/fixtures/posts_fixtures.dart';
import '../../../support/helpers/geometry.dart';

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockEngagement extends Mock implements EngagementRepository {}

class _MockPosts extends Mock implements PostsRepository {}

class _MockBeacons extends Mock implements BeaconsRepository {}

pb.PostView _post(int n, String text) {
  final view = postView(n, text: text)..bookmarkedByViewer = true;
  view.post.author.displayName = 'User $n';
  return view;
}

pb.PostView _plan(int n, String title, Duration startsIn) {
  final view = _post(n, 'come along');
  view.post.beacon = pb.BeaconPreview(
    beaconId: postId(900 + n),
    title: title,
    activity: beacons.BeaconActivity.BEACON_ACTIVITY_COFFEE,
    status: beacons.BeaconStatus.BEACON_STATUS_OPEN,
    startAt: Timestamp.fromDateTime(DateTime.now().toUtc().add(startsIn)),
  );
  return view;
}

pb.PostView _article(int n, String title) {
  final view = _post(n, title);
  view.post.article = pb.ArticlePreview(
    articleId: 'a$n',
    title: title,
    readMinutes: 3,
  );
  return view;
}

/// The chips, the search and "starting soon" of `/bookmarks`, over the real
/// cubits and repository.
void main() {
  late FakeBookmarksServer server;
  late BookmarksRepository repo;
  late BookmarksCubit overlay;
  late EngagementCubit engagement;
  late _MockBeacons plans;

  setUp(() {
    server = FakeBookmarksServer();
    repo = BookmarksRepository(
      apiClient: ApiClient.withTransport(FakeTransport(server.handle)),
      gate: ServiceFeatureGate(isEnabled: () => true),
      epoch: SessionEpoch(),
    );
    overlay = BookmarksCubit(repository: repo, viewRoute: '/bookmarks');
    engagement = EngagementCubit(repository: _MockEngagement());
    plans = _MockBeacons();
    when(() => plans.listSaved()).thenAnswer((_) async => const []);
  });

  tearDown(() async {
    await engagement.close();
    await overlay.close();
    await repo.dispose();
  });

  Future<void> open(
    WidgetTester tester, {
    Set<String> features = const {
      'posts',
      'engagement',
      'bookmarks',
      'beacons',
      'post_beacon_embed',
    },
    SavedView view = SavedView.all,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final onboarding = _MockOnboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: features,
        profile: identity.Profile(userId: 'me', handle: 'me'),
      ),
    );
    final posts = _MockPosts();
    when(() => posts.subFeatureEnabled(any())).thenReturn(true);
    final router = GoRouter(
      initialLocation: '/bookmarks',
      routes: [
        GoRoute(
          path: '/bookmarks',
          builder: (context, state) => BookmarksScreen(initialView: view),
        ),
        GoRoute(
          path: '/plans/:id',
          builder: (context, state) =>
              Scaffold(body: Text('plan ${state.pathParameters['id']}')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<BookmarksRepository>.value(value: repo),
          RepositoryProvider<PostsRepository>.value(value: posts),
          RepositoryProvider<BeaconsRepository>.value(value: plans),
          RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<EngagementCubit>.value(value: engagement),
            BlocProvider<BookmarksCubit>.value(value: overlay),
          ],
          child: MaterialApp.router(
            routerConfig: router,
            theme: appLightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder searchAction() => find.byTooltip('Search saved');
  Finder chip(String label) => find.widgetWithText(AppFilterPill, label);
  Future<void> choose(WidgetTester tester, String label) async {
    await tester.ensureVisible(chip(label));
    await tester.tap(chip(label));
    await tester.pumpAndSettle();
  }

  bool selected(WidgetTester tester, String label) =>
      tester.widget<AppFilterPill>(chip(label)).selected;

  void mixed() => server.pages[''] = () => bookmarksPageOf([
    _post(4, 'pens that survive the monsoon'),
    _plan(3, 'Doubles', const Duration(days: 40)),
    _article(2, 'The 201 bus'),
    _post(1, 'loop done'),
  ]);

  group('chips', () {
    testWidgets('All, Posts, Plans and Articles narrow what is loaded', (
      tester,
    ) async {
      mixed();
      await open(tester);
      expect(selected(tester, 'All'), isTrue);
      expect(find.byType(PostCard), findsNWidgets(4));

      await choose(tester, 'Posts');
      expect(find.byType(PostCard), findsNWidgets(2));
      expect(find.text('loop done'), findsOneWidget);
      await choose(tester, 'Plans');
      expect(find.byType(PostCard), findsOneWidget);
      expect(find.text('Doubles'), findsOneWidget);
      await choose(tester, 'Articles');
      expect(find.byType(PostCard), findsOneWidget);
      expect(find.text('The 201 bus'), findsWidgets);
      await choose(tester, 'All');
      expect(find.byType(PostCard), findsNWidgets(4));
      expect(server.listTokens, [''], reason: 'one request for all of it');
    });

    testWidgets('Likes and History only when they are offered', (tester) async {
      mixed();
      await open(tester);
      expect(chip('Likes'), findsNothing);
      expect(chip('History'), findsNothing);
    });

    testWidgets('Plans only while plans are on', (tester) async {
      mixed();
      await open(
        tester,
        features: const {'posts', 'engagement', 'bookmarks'},
        view: SavedView.plans,
      );
      expect(chip('Plans'), findsNothing);
      expect(selected(tester, 'All'), isTrue);
    });

    testWidgets('a link can name a chip', (tester) async {
      mixed();
      await open(tester, view: SavedView.fromQuery('plans'));
      expect(selected(tester, 'Plans'), isTrue);
      expect(find.byType(PostCard), findsOneWidget);
      expect(SavedView.fromQuery('nonsense'), SavedView.all);
      expect(SavedView.fromQuery(null), SavedView.all);
    });

    testWidgets('the chosen chip is brought into view', (tester) async {
      mixed();
      await open(
        tester,
        view: SavedView.articles,
        size: const Size(320, 700),
        textScale: 2,
      );
      expect(tester.getRect(chip('Articles')).right, lessThanOrEqualTo(320));
    });

    testWidgets('a kind with nothing saved says what goes there', (
      tester,
    ) async {
      server.pages[''] = () => bookmarksPageOf([_post(1, 'only a post')]);
      await open(tester);
      await choose(tester, 'Articles');
      expect(find.text('No saved articles'), findsOneWidget);
      await choose(tester, 'Plans');
      expect(find.text('No saved plans'), findsOneWidget);
    });

    testWidgets('a rare kind asks for three pages, then waits for the reader', (
      tester,
    ) async {
      for (var i = 0; i < 8; i++) {
        server.pages[i == 0 ? '' : 't$i'] = () => bookmarksPageOf([
          for (var n = 0; n < 8; n++) _post(i * 8 + n + 1, 'post $i $n'),
        ], 't${i + 1}');
      }
      await open(tester);
      final before = server.listTokens.length;
      await choose(tester, 'Articles');
      expect(server.listTokens.length, before + 3);
      expect(find.byType(PostCard), findsNothing);
      expect(find.text('No saved articles'), findsNothing);
      await tester.tap(find.text(kShowMoreResultsLabel));
      await tester.pumpAndSettle();
      expect(server.listTokens.length, before + 6);
    });
  });

  group('search', () {
    testWidgets('narrows the rows by words, name and title; Close ends it', (
      tester,
    ) async {
      mixed();
      await open(tester);
      await tester.tap(searchAction());
      await tester.pumpAndSettle();
      final box = find.byType(AppSearchBox);
      expect(box, findsOneWidget);
      await tester.enterText(box, 'MONSOON');
      await tester.pumpAndSettle();
      expect(find.byType(PostCard), findsOneWidget);
      await tester.enterText(box, 'doubles');
      await tester.pumpAndSettle();
      expect(find.byType(PostCard), findsOneWidget);
      await tester.enterText(box, '@hu1');
      await tester.pumpAndSettle();
      expect(find.byType(PostCard), findsNWidgets(4));
      await tester.enterText(box, 'user 2');
      await tester.pumpAndSettle();
      expect(find.byType(PostCard), findsOneWidget);
      await tester.enterText(box, 'nothing like it');
      await tester.pumpAndSettle();
      expect(find.text('No matches'), findsOneWidget);

      await tester.tap(find.byTooltip('Close search'));
      await tester.pumpAndSettle();
      expect(box, findsNothing);
      expect(find.byType(PostCard), findsNWidgets(4));
    });

    testWidgets('it works inside a chip', (tester) async {
      mixed();
      await open(tester, view: SavedView.posts);
      await tester.tap(searchAction());
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(AppSearchBox), 'user 2');
      await tester.pumpAndSettle();
      expect(find.byType(PostCard), findsNothing, reason: 'an article');
    });

    testWidgets('Back closes the search first', (tester) async {
      mixed();
      await open(tester);
      await tester.tap(searchAction());
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(AppSearchBox), findsNothing);
      expect(find.byType(BookmarksScreen), findsOneWidget);
    });
  });

  group('saved plans', () {
    beacons.BeaconView saved(int n, String title, int days) => beaconView(
      id: postId(800 + n),
      title: title,
      startAt: DateTime.now().add(Duration(days: days)),
    );
    Finder card(String title) => find.widgetWithText(PlanCard, title);

    setUp(() {
      mixed();
      when(() => plans.listSaved()).thenAnswer(
        (_) async => [
          saved(1, 'Sunrise walk', 2),
          saved(2, 'Dosa trail', 9),
          saved(3, 'Quiet study', 12),
        ],
      );
    });

    testWidgets('All has the next one and the way to the others; Plans has '
        'them all above the posts', (tester) async {
      await open(tester, size: const Size(390, 2400));
      expect(find.text('Saved, starting soon'), findsOneWidget);
      expect(card('Sunrise walk'), findsOneWidget);
      expect(card('Dosa trail'), findsNothing);
      verifyNever(() => plans.getBeacon(any()));
      await tester.tap(find.text('See 2 more saved plans'));
      await tester.pumpAndSettle();
      expect(selected(tester, 'Plans'), isTrue);
      expect(find.byType(PlanCard), findsNWidgets(3));
      expect(
        tester.getRect(card('Quiet study')).bottom,
        lessThan(tester.getRect(find.byType(PostCard)).top),
      );
      await choose(tester, 'Posts');
      expect(find.byType(PlanCard), findsNothing);
    });

    testWidgets('with no saved post the page is not empty', (tester) async {
      server.pages[''] = () => bookmarksPageOf([]);
      await open(tester);
      expect(card('Sunrise walk'), findsOneWidget);
      expect(find.text(kBookmarksEmptyTitle), findsNothing);
      await choose(tester, 'Articles');
      expect(find.byType(PlanCard), findsNothing);
      expect(find.text(kBookmarksEmptyTitle), findsOneWidget);
    });

    testWidgets('a search finds them by title', (tester) async {
      await open(tester);
      await tester.tap(searchAction());
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'dosa');
      await tester.pumpAndSettle();
      expect(card('Dosa trail'), findsOneWidget);
      expect(find.byType(PlanCard), findsOneWidget);
      expect(find.byType(PostCard), findsNothing);
      expect(find.text('Saved, starting soon'), findsNothing);
    });

    testWidgets('one taken off on its page is gone on the way back', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(card('Sunrise walk'));
      await tester.pumpAndSettle();
      when(() => plans.listSaved())
          .thenAnswer((_) async => [saved(2, 'Dosa trail', 9)]);
      GoRouter.of(tester.element(find.text('plan ${postId(801)}'))).pop();
      await tester.pumpAndSettle();
      expect(card('Sunrise walk'), findsNothing);
      expect(find.text('See 1 saved plan'), findsOneWidget);
    });

    testWidgets('a server that cannot say leaves the posts alone', (
      tester,
    ) async {
      when(() => plans.listSaved())
          .thenAnswer((_) async => throw const NotFoundException('no'));
      await open(tester);
      expect(find.byType(PostCard), findsNWidgets(4));
    });
  });

  group('Saved, starting soon', () {
    void soon() {
      server.pages[''] = () => bookmarksPageOf([
        _plan(5, 'Past match', const Duration(hours: -3)),
        _plan(4, 'Later ride', const Duration(days: 5)),
        _plan(3, 'Doubles', const Duration(days: 2)),
        _plan(2, 'Next month', const Duration(days: 30)),
        _post(1, 'a post'),
      ]);
      when(() => plans.getBeacon(any())).thenAnswer(
        (call) async => beaconView(
          id: postId(903),
          title: 'Doubles',
          startAt: DateTime.now().add(const Duration(days: 2)),
        ),
      );
    }

    testWidgets('the next saved plan stands on top of All and Plans', (
      tester,
    ) async {
      soon();
      await open(tester);
      expect(find.text('Saved, starting soon'), findsOneWidget);
      verify(() => plans.getBeacon(postId(903))).called(1);
      final card = find.byType(PlanCard);
      expect(card, findsOneWidget);
      expect(
        tester.getRect(card).bottom,
        lessThanOrEqualTo(tester.getRect(find.byType(PostCard).first).top),
      );
      await choose(tester, 'Plans');
      expect(card, findsOneWidget);
      await choose(tester, 'Posts');
      expect(card, findsNothing);
      verifyNever(() => plans.getBeacon(any()));
      await choose(tester, 'All');
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(find.text('plan ${postId(903)}'), findsOneWidget);
    });

    testWidgets('nothing within a week, or plans off: no card, no request', (
      tester,
    ) async {
      mixed();
      await open(tester);
      expect(find.text('Saved, starting soon'), findsNothing);
      verifyNever(() => plans.getBeacon(any()));
    });

    testWidgets('a plan that cannot be read draws nothing', (tester) async {
      soon();
      when(() => plans.getBeacon(any()))
          .thenAnswer((_) async => throw const NotFoundException('gone'));
      await open(tester);
      expect(find.text('Saved, starting soon'), findsNothing);
      expect(find.byType(PostCard), findsWidgets);
    });

    testWidgets('it steps aside while searching', (tester) async {
      soon();
      await open(tester);
      await tester.tap(searchAction());
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(AppSearchBox), 'a post');
      await tester.pumpAndSettle();
      expect(find.byType(PlanCard), findsNothing);
    });
  });

  testWidgets('a small phone at twice the text size fits', (tester) async {
    mixed();
    await open(tester, size: const Size(320, 700), textScale: 2);
    expectNoOverflow(tester);
    await tester.tap(searchAction());
    await tester.pumpAndSettle();
    expectNoOverflow(tester);
  });
}
