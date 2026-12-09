import 'dart:math' as math;

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/feature_flags/ui_shell_feature_flag.dart';
import 'package:dzeroth/core/router/main_shell.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/core/widgets/shell/app_bottom_bar.dart';
import 'package:dzeroth/core/widgets/shell/shell_bottom_inset_sliver.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/messages/presentation/bloc/messages_badge_cubit.dart';
import 'package:dzeroth/features/notifications/presentation/bloc/unread_badge_cubit.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/domain/explore_tab.dart';
import 'package:dzeroth/features/search/presentation/bloc/trends_cubit.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:dzeroth/features/search/presentation/explore_screen.dart';
import 'package:dzeroth/features/search/presentation/explore_trending_screen.dart';
import 'package:dzeroth/features/search/data/recent_searches_store.dart';
import 'package:dzeroth/features/search/presentation/widgets/search/app_search_field.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/helpers/dz_finders.dart';
import '../../../support/fakes/fake_explore_feed_repository.dart';
import '../../../support/fakes/fake_search_repository.dart';
import '../../../support/rigs/search_field_rig.dart';

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockGraph extends Mock implements GraphRepository {}

class _MemoryThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

/// The Explore destination of `MainShell` (second after Home, needs
/// `search` + `ui_shell`), the screen at the responsive widths and text scales,
/// and the desktop side column's search pill (hidden on Explore itself).
/// Explore opens on its Explore tab (the feed grid); the trends live under
/// For you, which the trends group opens with [pump]'s `forYou`.
/// How tall the phone Explore header draws its search pill (the Dzeroth
/// header's own rule).
double phonePillHeight(TextScaler scaler) =>
    math.max(44, scaler.scale(15) * 1.2 + 16);

/// The pill the search field draws: its border's outline in the field's box.
Rect drawnPill(WidgetTester tester) {
  final field = find.byType(TextField);
  final border = tester.widget<TextField>(field).decoration!.enabledBorder!;
  return border.getOuterPath(tester.getRect(field)).getBounds();
}

void main() {
  late _MockOnboardingBloc onboarding;
  late _MockAuthBloc auth;

  setUp(() {
    onboarding = _MockOnboardingBloc();
    auth = _MockAuthBloc();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(status: AuthStatus.authenticated),
    );
  });

  Future<GoRouter> pump(
    WidgetTester tester, {
    String location = '/explore',
    Size size = const Size(360, 900),
    Set<String> flags = const {'posts', 'notifications', 'search'},
    bool newShell = true,
    Brightness brightness = Brightness.light,
    double textScale = 1,
    FakeSearchRepository? search,
    bool forYou = false,
  }) async {
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {...flags, if (newShell) kFeatureUiShell},
        profile: identity.Profile(
          userId: 'u-alice',
          handle: 'alice',
          displayName: 'Alice A',
        ),
      ),
    );
    GoRoute route(String path, Widget Function() child) => GoRoute(
      path: path,
      builder: (context, state) =>
          MainShell(location: state.matchedLocation, child: child()),
    );
    final router = GoRouter(
      initialLocation: location,
      routes: [
        route('/home', () => const Center(child: Text('page home'))),
        GoRoute(
          path: '/explore',
          builder: (context, state) => MainShell(
            location: state.matchedLocation,
            child: ExploreScreen(
              initialTab: forYou
                  ? ExploreTab.forYou
                  : exploreTabOfLink(state.uri.queryParameters['tab']),
            ),
          ),
        ),
        route('/explore/trending', () => const ExploreTrendingScreen()),
        route('/notifications', () => const Center(child: Text('page n'))),
        route('/profile/alice', () => const Center(child: Text('page p'))),
        GoRoute(
          path: '/search',
          builder: (context, state) => Scaffold(
            body: Text('search q=${state.uri.queryParameters['q']}'),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    final messages = MessagesBadgeCubit();
    addTearDown(messages.close);
    final unread = UnreadBadgeCubit();
    addTearDown(unread.close);
    final trends = TrendsCubit(repository: search ?? FakeSearchRepository());
    addTearDown(trends.close);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<OnboardingBloc>.value(value: onboarding),
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<UnreadBadgeCubit>.value(value: unread),
          BlocProvider<MessagesBadgeCubit>.value(value: messages),
          BlocProvider<TrendsCubit>.value(value: trends),
          BlocProvider<ThemeModeCubit>(
            create: (_) => ThemeModeCubit(_MemoryThemeStore()),
          ),
        ],
        child: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<GraphRepository>.value(value: _MockGraph()),
            RepositoryProvider<SearchRepository>.value(
              value: search ?? FakeSearchRepository(),
            ),
            RepositoryProvider<RecentSearchesStore>.value(
              value: FakeRecentSearchesStore(),
            ),
            RepositoryProvider<ExploreFeedRepository>.value(
              value: FakeExploreFeedRepository(),
            ),
          ],
          child: MaterialApp.router(
            theme: buildAppTheme(brightness: brightness),
            routerConfig: router,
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
    return router;
  }

  Future<void> submitSearch(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
  }

  group('which flag combinations show the destination', () {
    final cases = <(String, Set<String>, bool, bool)>[
      ('search + ui_shell', {'posts', 'search'}, true, true),
      ('search alone (legacy chrome)', {'posts', 'search'}, false, false),
      ('ui_shell alone', {'posts'}, true, false),
      ('neither', {'posts'}, false, false),
    ];
    for (final (name, flags, newShell, shown) in cases) {
      testWidgets('$name: ${shown ? 'shown' : 'hidden'}', (tester) async {
        await pump(tester, location: '/home', flags: flags, newShell: newShell);
        expect(
          find.descendant(
            of: find.byType(AppBottomBar),
            matching: byNavIcon(Icons.search),
          ),
          shown ? findsOneWidget : findsNothing,
        );
      });
    }
  });

  testWidgets('every flag on: the bar holds exactly 5 items', (tester) async {
    await pump(
      tester,
      location: '/home',
      flags: {
        'posts',
        'notifications',
        'messaging',
        'bookmarks',
        'search',
        'beacons',
      },
    );

    final cells = find.descendant(
      of: find.byType(AppBottomBar),
      matching: find.byType(InkResponse),
    );
    expect(cells, findsNWidgets(5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('sits second, right after Home, in the bar', (tester) async {
    await pump(tester, location: '/home');

    final bar = find.byType(AppBottomBar);
    double x(IconData icon) => tester
        .getCenter(find.descendant(of: bar, matching: byNavIcon(icon)))
        .dx;
    expect(x(Icons.home), lessThan(x(Icons.search)));
    expect(x(Icons.search), lessThan(x(Icons.emoji_events_outlined)));
    // Profile is not a phone bar cell any more (ADR-0034).
    expect(
      find.descendant(of: bar, matching: byNavIcon(Icons.person_outline)),
      findsNothing,
    );
  });

  testWidgets('/explore selects it with the selected glyph', (tester) async {
    await pump(tester);

    expect(byNavIcon(Icons.manage_search), findsOneWidget);
    expect(byNavIcon(Icons.home_outlined), findsOneWidget);
    expect(byNavIcon(Icons.home), findsNothing);
  });

  testWidgets('tapping it goes to /explore (a root: no back button)', (
    tester,
  ) async {
    final router = await pump(tester, location: '/home');

    await tester.tap(
      find.descendant(
        of: find.byType(AppBottomBar),
        matching: byNavIcon(Icons.search),
      ),
    );
    await tester.pumpAndSettle();

    expect(router.routeInformationProvider.value.uri.path, '/explore');
    expect(find.byType(BackButton), findsNothing);
    expect(find.byType(AppSearchField), findsOneWidget);
  });

  testWidgets('the rail item goes to /explore too', (tester) async {
    final router = await pump(
      tester,
      location: '/home',
      size: const Size(1200, 900),
    );

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: byNavIcon(Icons.search),
      ),
    );
    await tester.pumpAndSettle();

    expect(router.routeInformationProvider.value.uri.path, '/explore');
  });

  testWidgets('the centre pill opens the search page', (tester) async {
    await pump(tester);

    await submitSearch(tester, 'go');

    expect(find.text('search q=go'), findsOneWidget);
  });

  group('desktop side column pill (W4-18)', () {
    testWidgets('shows on Home at 1200', (tester) async {
      await pump(tester, location: '/home', size: const Size(1200, 900));
      expect(find.byType(AppSearchField), findsOneWidget);
    });

    testWidgets('is hidden on /explore (only the centre header has it)', (
      tester,
    ) async {
      await pump(tester, size: const Size(1536, 900));
      expect(find.byType(AppSearchField), findsOneWidget);
      final x = tester.getCenter(find.byType(AppSearchField)).dx;
      expect(x, lessThan(1536 - AppSize.sideColumn));
    });

    testWidgets('is absent with search off', (tester) async {
      await pump(
        tester,
        location: '/home',
        size: const Size(1536, 900),
        flags: {'posts'},
      );
      expect(find.byType(AppSearchField), findsNothing);
    });

    testWidgets('opens the search page', (tester) async {
      await pump(tester, location: '/home', size: const Size(1200, 900));
      await submitSearch(tester, 'go');
      expect(find.text('search q=go'), findsOneWidget);
    });
  });

  group('responsive matrix: no overflow', () {
    for (final size in const [
      Size(360, 740),
      Size(600, 900),
      Size(1200, 900),
      Size(1536, 900),
    ]) {
      for (final brightness in Brightness.values) {
        for (final scale in const [1.0, 1.5, 2.0]) {
          testWidgets('${size.width.toInt()}dp ${brightness.name} x$scale', (
            tester,
          ) async {
            await pump(
              tester,
              size: size,
              brightness: brightness,
              textScale: scale,
            );
            expect(tester.takeException(), isNull);
            // Two tabs, For you and Explore; the old Trending tab is gone.
            expect(find.text('For you'), findsOneWidget);
            expect(
              find.descendant(
                of: find.byType(AppTabBar),
                matching: find.text('Explore'),
              ),
              findsOneWidget,
            );
            expect(find.text('Trending'), findsNothing);
            expect(find.byType(AppSearchField), findsOneWidget);
            final pill = tester.getSize(find.byType(AppSearchField));
            // Every layout gives the field a 48 dp target. On phones the
            // Dzeroth header draws its pill 44 dp tall inside it.
            expect(pill.height, greaterThanOrEqualTo(48));
            if (size.width < AppBreakpoints.mobile) {
              expect(
                drawnPill(tester).height,
                phonePillHeight(TextScaler.linear(scale)),
              );
            }
            // The pinned header reserves its height up front: the field fits.
            expect(
              pill.height,
              lessThanOrEqualTo(
                searchFieldHeightFor(TextScaler.linear(scale)) + AppSpacing.sm,
              ),
            );
          });
        }
      }
    }
  });

  group('phone header: the pill looks 44 dp, its targets are 48 dp', () {
    for (final scale in const [1.0, 1.5, 2.0]) {
      testWidgets('x$scale', (tester) async {
        final handle = tester.ensureSemantics();
        await pump(tester, size: const Size(360, 740), textScale: scale);
        final scaler = TextScaler.linear(scale);
        final look = phonePillHeight(scaler);
        final field = find.byType(TextField);
        final box = tester.getRect(field);
        final drawn = drawnPill(tester);

        // The look is the Dzeroth header's: a pill of max(44, text + 16) dp,
        // and the tabs start where they did (the header kept its height).
        expect(drawn.height, look);
        expect(drawn.center.dy, closeTo(box.center.dy, 0.01));
        // What is painted is that pill: the fill stops at its edge, not at
        // the edge of the field's taller box.
        final edge = drawn.top - box.top;
        final shapes = <Rect>[];
        expect(
          tester.renderObject(find.byType(InputDecorator)),
          paints..everything((method, args) {
            if (method == #drawRRect) shapes.add((args[0] as RRect).outerRect);
            return true;
          }),
        );
        // The fill, then the (clear) outline half a stroke inside it.
        expect(shapes.first, Rect.fromLTWH(0, edge, box.width, look));
        for (final shape in shapes) {
          expect(shape.top, greaterThanOrEqualTo(edge));
          expect(shape.bottom, lessThanOrEqualTo(edge + look));
        }
        expect(
          tester.getRect(find.byType(AppTabBar)).top,
          8 + math.max(52, look + 8),
        );

        // The field's box (its touch target) and its node are 48 dp or more.
        expect(box.height, math.max(48, look));
        final node = tester.getSemantics(
          find.bySemanticsLabel(RegExp('Search query')),
        );
        expect(node.rect.height, greaterThanOrEqualTo(48));

        // A tap at the top edge of the target (above the drawn pill when it
        // is shorter than 48 dp) reaches the field.
        expect(find.text('Cancel'), findsNothing);
        await tester.tapAt(Offset(drawn.center.dx, box.top + 0.5));
        await tester.pumpAndSettle();
        expect(find.text('Cancel'), findsOneWidget);

        // Cancel: 48 dp tall, as a node too; a tap at its edge unfocuses.
        final cancel = find.widgetWithText(TextButton, 'Cancel');
        final cancelBox = tester.getRect(cancel);
        expect(cancelBox.height, greaterThanOrEqualTo(48));
        expect(
          tester.getSemantics(find.text('Cancel')).rect.height,
          greaterThanOrEqualTo(48),
        );
        await tester.tapAt(Offset(cancelBox.center.dx, cancelBox.top + 1));
        await tester.pumpAndSettle();
        expect(find.text('Cancel'), findsNothing);
        expect(tester.takeException(), isNull);
        handle.dispose();
      });
    }
  });

  testWidgets('semantics: the field is labelled', (tester) async {
    final handle = tester.ensureSemantics();
    await pump(tester);
    expect(find.bySemanticsLabel(RegExp('Search query')), findsOneWidget);
    handle.dispose();
  });

  group('trends (W4-17/18)', () {
    const withTrends = {'posts', 'search', 'trends'};

    Trend trend(int rank, {String? tag, int posts = 120}) =>
        Trend(tag: tag ?? 'tag$rank', rank: rank, postCount: Int64(posts));

    FakeSearchRepository repo(int n) =>
        FakeSearchRepository()
          ..trendsResult = TrendsResult(
            trends: [for (var i = 1; i <= n; i++) trend(i)],
            computedAt: DateTime.now().subtract(const Duration(hours: 2)),
          );

    testWidgets('flag off: no trends section, no call', (tester) async {
      final search = repo(3);
      await pump(tester, search: search, forYou: true);
      expect(find.text('Trending'), findsNothing);
      expect(search.calls, isEmpty);
    });

    /// The Explore scroll view.
    Finder exploreScrollable() => find
        .descendant(
          of: find.byType(ExploreScreen),
          matching: find.byType(Scrollable),
        )
        .first;

    /// Jumps Explore to its end. A jump is not a user scroll, so the
    /// floating bar stays up (nothing relies on it hiding).
    Future<void> jumpToEnd(WidgetTester tester) async {
      final position = tester
          .state<ScrollableState>(exploreScrollable())
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
    }

    /// Height of the page's `ShellBottomInsetSliver` (a zero-tall sliver
    /// counts as offstage, so the finders include it).
    double insetHeight(WidgetTester tester) => tester
        .widget<SizedBox>(
          find.descendant(
            of: find.byType(ShellBottomInsetSliver, skipOffstage: false),
            matching: find.byType(SizedBox, skipOffstage: false),
          ),
        )
        .height!;

    Finder pill() => find.descendant(
      of: find.byType(AppFloatingBottomBar),
      matching: find.byType(Material),
    );

    double barOpacity(WidgetTester tester) => tester
        .widget<AnimatedOpacity>(
          find.ancestor(
            of: find.byType(AppBottomBar),
            matching: find.byType(AnimatedOpacity),
          ),
        )
        .opacity;

    testWidgets('For you shows the top 4 trends under a Trending heading', (
      tester,
    ) async {
      final search = repo(30);
      await pump(tester, flags: withTrends, search: search, forYou: true);
      await jumpToEnd(tester);
      // The end of the page clears the floating bar, which is still up.
      expect(barOpacity(tester), 1);
      expect(find.text('#tag3'), findsOneWidget);
      expect(find.text('#tag4'), findsOneWidget);
      expect(find.text('#tag5', skipOffstage: false), findsNothing);
      expect(find.text('Show more'), findsNothing);
      expect(find.text('Trending'), findsOneWidget);
      expect(search.calls, ['trends:'], reason: 'one call for all 30');
    });

    testWidgets('See all on the Trending heading pushes the whole list, and '
        'Back returns to For you', (tester) async {
      final handle = tester.ensureSemantics();
      final router = await pump(
        tester,
        flags: withTrends,
        search: repo(30),
        forYou: true,
      );
      final seeAll = find.byKey(const ValueKey('explore-see-all-trending'));
      expect(seeAll, findsOneWidget);
      final target = tester.getSize(seeAll);
      expect(target.height, greaterThanOrEqualTo(48));
      expect(target.width, greaterThanOrEqualTo(48));
      final node = tester.getSemantics(
        find.bySemanticsLabel('See all trending'),
      );
      expect(
        node,
        isSemantics(
          label: 'See all trending',
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(node.rect.height, greaterThanOrEqualTo(48));

      await tester.tap(seeAll);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/explore/trending');
      expect(find.byType(ExploreTrendingScreen), findsOneWidget);
      // The whole list: past For you's top 4.
      expect(find.text('#tag5'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/explore');
      expect(find.byType(ExploreTrendingScreen), findsNothing);
      expect(find.text('#tag4'), findsOneWidget);
      expect(seeAll, findsOneWidget);
      handle.dispose();
    });

    testWidgets('no See all where the Trending page would send the caller '
        'away (ui_shell off)', (tester) async {
      await pump(
        tester,
        flags: withTrends,
        search: repo(30),
        forYou: true,
        newShell: false,
      );
      expect(find.text('#tag1'), findsOneWidget);
      expect(find.text('See all'), findsNothing);
      expect(
        find.byKey(const ValueKey('explore-see-all-trending')),
        findsNothing,
      );
    });

    group('the end of a short page (bottom inset)', () {
      /// The bottom of the last row (`#tag3`) on a page tall enough to show
      /// everything without scrolling.
      Future<double> lastRowBottomUnscrolled(WidgetTester tester) async {
        await pump(
          tester,
          flags: withTrends,
          forYou: true,
          search: repo(10),
          size: const Size(360, 2000),
        );
        return tester.getRect(find.text('#tag3')).bottom;
      }

      testWidgets('ui_shell on: a page that does not scroll with the bar '
          'still brings its last row above the pill', (tester) async {
        final rowBottom = await lastRowBottomUnscrolled(tester);
        // The last row sits 40 dp above the bottom edge: inside the 78 dp the
        // floating bar takes, on a page whose content alone fits.
        final height = (rowBottom + 40).roundToDouble();
        await pump(
          tester,
          flags: withTrends,
          forYou: true,
          search: repo(10),
          size: Size(360, height),
        );
        await jumpToEnd(tester);

        expect(barOpacity(tester), 1);
        final pillTop = tester.getRect(pill()).top;
        expect(pillTop, height - 78);
        expect(
          tester.getRect(find.text('#tag3')).bottom,
          lessThanOrEqualTo(pillTop),
        );
        // A tap on the last row reaches it, not the bar.
        await tester.tap(find.text('#tag3'));
        await tester.pumpAndSettle();
        expect(find.text('search q=#tag3'), findsOneWidget);
      });

      testWidgets('ui_shell off: the docked bar, the page ends at its top', (
        tester,
      ) async {
        final rowBottom = await lastRowBottomUnscrolled(tester);
        final height = (rowBottom + 40).roundToDouble();
        await pump(
          tester,
          flags: withTrends,
          forYou: true,
          search: repo(10),
          size: Size(360, height),
          newShell: false,
        );
        await jumpToEnd(tester);

        expect(find.byType(AppFloatingBottomBar), findsNothing);
        final barTop = tester.getRect(find.byType(AppBottomBar)).top;
        expect(barTop, height - 56);
        final explore = tester.getRect(exploreScrollable());
        expect(explore.bottom, barTop);
        expect(
          tester.getRect(find.text('#tag3')).bottom,
          lessThanOrEqualTo(barTop),
        );
        // The inset adds nothing under the docked bar.
        expect(insetHeight(tester), 0);
      });
    });

    testWidgets('a row shows the rank, name and post count; tap searches', (
      tester,
    ) async {
      final search = FakeSearchRepository()
        ..trendsResult = TrendsResult(
          trends: [trend(1, tag: 'launch', posts: 1200)],
          computedAt: DateTime.now(),
        );
      await pump(tester, flags: withTrends, search: search, forYou: true);
      expect(find.text('1'), findsOneWidget);
      expect(find.text('#launch'), findsOneWidget);
      expect(find.text('1,200 posts'), findsOneWidget);
      await tester.tap(find.text('#launch'));
      await tester.pumpAndSettle();
      expect(find.text('search q=#launch'), findsOneWidget);
    });

    testWidgets('empty list: Nothing is trending yet', (tester) async {
      final search = FakeSearchRepository()
        ..trendsResult = const TrendsResult();
      await pump(tester, flags: withTrends, search: search, forYou: true);
      expect(find.text('Nothing is trending yet'), findsOneWidget);
    });

    testWidgets('a failed first call shows a message and Retry', (
      tester,
    ) async {
      final search = FakeSearchRepository()
        ..error = const SearchRateLimitedException();
      await pump(tester, flags: withTrends, search: search, forYou: true);
      expect(find.textContaining('a bit too fast'), findsOneWidget);
      search
        ..error = null
        ..trendsResult = TrendsResult(
          trends: [trend(1)],
          computedAt: DateTime.now(),
        );
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('#tag1'), findsOneWidget);
      expect(search.calls.length, 2);
    });

    testWidgets('a list over 36 hours old says so', (tester) async {
      final search = FakeSearchRepository()
        ..trendsResult = TrendsResult(
          trends: [trend(1)],
          computedAt: DateTime.now().subtract(const Duration(hours: 40)),
        );
      await pump(tester, flags: withTrends, search: search, forYou: true);
      expect(find.textContaining('more than a day old'), findsOneWidget);
    });

    testWidgets('FEATURE_DISABLED hides the section quietly', (tester) async {
      final search = FakeSearchRepository()
        ..error = const SearchUnavailableException('trends');
      await pump(tester, flags: withTrends, search: search, forYou: true);
      expect(find.text('Nothing is trending yet'), findsNothing);
      expect(find.textContaining('loaded'), findsNothing);
    });

    testWidgets('side column card: top 5, Show more goes to Explore', (
      tester,
    ) async {
      final search = repo(8);
      final router = await pump(
        tester,
        location: '/home',
        size: const Size(1200, 900),
        flags: withTrends,
        search: search,
      );
      expect(find.text("Talked about today"), findsOneWidget);
      expect(find.text('#tag5'), findsOneWidget);
      expect(find.text('#tag6'), findsNothing);
      await tester.tap(find.text('Show more'));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/explore');
      // The trends live on For you: the link must open that tab.
      expect(router.state.uri.queryParameters['tab'], 'for-you');
      expect(find.byType(ExploreScreen), findsOneWidget);
      expect(find.text('Trending'), findsOneWidget);
      expect(find.text('#tag1'), findsOneWidget);
    });

    testWidgets('card flag off: no card, no call', (tester) async {
      final search = repo(8);
      await pump(
        tester,
        location: '/home',
        size: const Size(1200, 900),
        search: search,
      );
      expect(find.text("Talked about today"), findsNothing);
      expect(search.calls, isEmpty);
    });

    testWidgets('Explore + side column at 1200: exactly one GetTrends', (
      tester,
    ) async {
      final search = repo(8);
      await pump(
        tester,
        size: const Size(1200, 900),
        flags: withTrends,
        forYou: true,
        search: search,
      );
      // The page lists the trends itself: no second list beside it.
      expect(find.text("Talked about today"), findsNothing);
      expect(find.text('Trending'), findsOneWidget);
      expect(search.calls, ['trends:']);
    });

    for (final size in const [Size(360, 740), Size(1536, 900)]) {
      for (final b in Brightness.values) {
        testWidgets('no overflow at ${size.width.toInt()}dp ${b.name} x2.0', (
          tester,
        ) async {
          await pump(
            tester,
            size: size,
            flags: withTrends,
            forYou: true,
            search: repo(30),
            textScale: 2,
            brightness: b,
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}
