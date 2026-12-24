import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/widgets/shell/explore_retap_signal.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/bloc/suggestions_cubit.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/search/data/recent_searches_store.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/domain/explore_tab.dart';
import 'package:dzeroth/features/search/presentation/bloc/trends_cubit.dart';
import 'package:dzeroth/features/search/presentation/explore_screen.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_feed_grid.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_feed_tile.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_nearby_section.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_people_section.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_photos_section.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_plans_section.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_trends_section.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fixtures/explore_feed_fixtures.dart';
import '../../../support/fakes/fake_beacons_server.dart';
import '../../../support/fakes/fake_explore_feed_repository.dart';
import '../../../support/fakes/fake_search_repository.dart';
import '../../../support/rigs/search_field_rig.dart';
import '../../../support/fixtures/suggestions_fixtures.dart';
import '../../../support/rigs/theme_harness.dart';

class _MockGraph extends Mock implements GraphRepository {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

const _allFlags = {
  'search',
  'trends',
  'graph',
  'follow_suggestions',
  'beacons',
  'location',
  'trending_posts',
  'trending_media',
  'communities',
  'lists',
  'media',
};

void main() {
  late FakeSuggestionsRepository suggestions;
  late SuggestionsCubit cubit;
  late FakeBeaconsServer beacons;
  late FakeExploreFeedRepository feed;
  late _MockOnboarding onboarding;
  late ExploreRetapSignal retap;

  setUp(() {
    suggestions = FakeSuggestionsRepository([
      for (var i = 1; i <= 5; i++) suggestedUser(i),
    ]);
    cubit = SuggestionsCubit(repository: suggestions);
    beacons = FakeBeaconsServer();
    feed = FakeExploreFeedRepository();
    onboarding = _MockOnboarding();
    retap = ExploreRetapSignal();
  });

  tearDown(() {
    retap.dispose();
    return cubit.close();
  });

  Future<void> open(
    WidgetTester tester, {
    Set<String> features = _allFlags,
    Size size = const Size(360, 800),
    ExploreScreen screen = const ExploreScreen(),
    bool withFeed = true,
  }) async {
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        enabledFeatures: features,
        profile: identity.Profile(userId: 'me', handle: 'me'),
      ),
    );
    await pumpThemed(
      tester,
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<GraphRepository>.value(value: _MockGraph()),
          RepositoryProvider<BeaconsRepository>.value(value: beacons),
          RepositoryProvider<SearchRepository>.value(
            value: FakeSearchRepository(),
          ),
          RepositoryProvider<RecentSearchesStore>.value(
            value: FakeRecentSearchesStore(),
          ),
          RepositoryProvider<ExploreRetapSignal>.value(value: retap),
          if (withFeed)
            RepositoryProvider<ExploreFeedRepository>.value(value: feed),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<SuggestionsCubit>.value(value: cubit),
            BlocProvider<TrendsCubit>(
              create: (_) => TrendsCubit(repository: FakeSearchRepository()),
            ),
          ],
          child: screen,
        ),
      ),
      size: size,
    );
    await tester.pump();
  }

  AppTabBar tabBar(WidgetTester tester) =>
      tester.widget<AppTabBar>(find.byType(AppTabBar));

  // The grid is an empty sliver until it lands, so it never counts as
  // onstage.
  final feedBody = find.byType(ExploreFeedBody, skipOffstage: false);

  List<String> tabLabels(WidgetTester tester) => [
    for (final t in tabBar(tester).tabs) t.label,
  ];

  for (final width in [360.0, 1000.0]) {
    testWidgets('at ${width.toInt()} dp the tabs are For you, Nearby and Photos', (
      tester,
    ) async {
      await open(tester, size: Size(width, 800));
      expect(tabLabels(tester), ['For you', 'Nearby', 'Photos']);
      for (final gone in ['Trending', 'Latest', 'Media', 'Communities']) {
        expect(
          find.descendant(
            of: find.byType(AppTabBar),
            matching: find.text(gone),
          ),
          findsNothing,
          reason: gone,
        );
      }
    });
  }

  testWidgets('opens on For you, whose photos start the feed', (tester) async {
    await open(tester);
    expect(tabBar(tester).selectedIndex, 0);
    expect(find.byType(ExploreTrendsSection), findsOneWidget);
    expect(feed.calls, 1);
  });

  testWidgets('pulling down on Explore refreshes the feed', (tester) async {
    await open(
      tester,
      screen: const ExploreScreen(initialTab: ExploreTab.photos),
    );
    await tester.pumpAndSettle();
    expect(feed.calls, 1);
    await tester.fling(find.byType(TabBarView), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(feed.calls, 2);
    expect(feed.tokens.last, isNull);
  });

  testWidgets('tapping Explore again refreshes the feed from the top', (
    tester,
  ) async {
    await open(
      tester,
      screen: const ExploreScreen(initialTab: ExploreTab.photos),
    );
    await tester.pumpAndSettle();
    expect(feed.calls, 1);
    retap.retap();
    await tester.pumpAndSettle();
    expect(feed.calls, 2);
    expect(feed.tokens.last, isNull);
  });

  /// The vertical scroll positions of the Explore screen: the outer one (the
  /// header, which the grid's own scroll view hands its scrolling to first) and
  /// the grid's inner one.
  ({ScrollPosition outer, ScrollPosition inner}) positions(
    WidgetTester tester,
  ) {
    final vertical = [
      for (final e in find.byType(Scrollable).evaluate())
        if ((e as StatefulElement).state is ScrollableState &&
            axisDirectionToAxis(
                  ((e.state) as ScrollableState).widget.axisDirection,
                ) ==
                Axis.vertical)
          (e.state as ScrollableState).position,
    ];
    expect(vertical, hasLength(2), reason: 'outer header + the grid');
    return (outer: vertical.first, inner: vertical.last);
  }

  group('the grid autoplay seed', () {
    setUp(() {
      feed.pages[null] = ExploreFeedPage(items: exploreFeedItems(60));
    });

    testWidgets('one per visit: kept across scrolls, refreshes and tabs, new '
        'when Explore opens again', (tester) async {
      var drawn = 0;
      int next() => ++drawn * 1000;
      await open(
        tester,
        screen: ExploreScreen(
          initialTab: ExploreTab.photos,
          newAutoplaySeed: next,
        ),
      );
      await tester.pumpAndSettle();
      int seed() => tester.widget<ExploreFeedBody>(feedBody).autoplaySeed;
      expect(seed(), 1000);
      expect(
        tester
            .widget<ExploreFeedTile>(find.byType(ExploreFeedTile).first)
            .autoplaySeed,
        1000,
      );

      await tester.drag(
        find.byType(ExploreFeedTile).first,
        const Offset(0, -900),
      );
      await tester.pumpAndSettle();
      // To the top, then a refresh.
      retap.retap();
      await tester.pumpAndSettle();
      retap.retap();
      await tester.pumpAndSettle();
      Finder tab(String label) => find.descendant(
        of: find.byType(AppTabBar),
        matching: find.text(label),
      );
      await tester.tap(tab('For you'));
      await tester.pumpAndSettle();
      await tester.tap(tab('Photos'));
      await tester.pumpAndSettle();
      expect(seed(), 1000);
      expect(drawn, 1);

      await tester.pumpWidget(const SizedBox());
      await open(
        tester,
        screen: ExploreScreen(
          initialTab: ExploreTab.photos,
          newAutoplaySeed: next,
        ),
      );
      await tester.pumpAndSettle();
      expect(seed(), 2000);
      expect(drawn, 2);
    });
  });

  testWidgets('the grid keeps its scroll when the tab is switched with the '
      'header showing', (tester) async {
    feed.pages[null] = ExploreFeedPage(items: exploreFeedItems(60));
    await open(
      tester,
      screen: const ExploreScreen(initialTab: ExploreTab.photos),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byType(ExploreFeedTile).first,
      const Offset(0, -900),
    );
    await tester.pumpAndSettle();
    final offset = positions(tester).inner.pixels;
    expect(offset, greaterThan(300));
    // A short pull down floats the header back without moving the grid.
    await tester.drag(find.byType(TabBarView), const Offset(0, 60));
    await tester.pumpAndSettle();
    expect(positions(tester).inner.pixels, offset);

    Finder tab(String label) =>
        find.descendant(of: find.byType(AppTabBar), matching: find.text(label));
    await tester.tap(tab('For you'));
    await tester.pumpAndSettle();
    await tester.tap(tab('Photos'));
    await tester.pumpAndSettle();

    expect(positions(tester).inner.pixels, offset);
  });

  group('tapping Explore again with the grid scrolled', () {
    setUp(() {
      feed.pages[null] = ExploreFeedPage(items: exploreFeedItems(60));
    });

    testWidgets('after only the header moved, goes to the top, no refresh', (
      tester,
    ) async {
      await open(
        tester,
        screen: const ExploreScreen(initialTab: ExploreTab.photos),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(ExploreFeedTile).first,
        const Offset(0, -40),
      );
      await tester.pumpAndSettle();
      final p = positions(tester);
      expect(p.outer.pixels, greaterThan(1));
      expect(p.inner.pixels, lessThanOrEqualTo(1));
      retap.retap();
      await tester.pumpAndSettle();
      expect(p.outer.pixels, 0);
      expect(p.inner.pixels, 0);
      expect(feed.calls, 1);
      retap.retap();
      await tester.pumpAndSettle();
      expect(feed.calls, 2);
    });

    testWidgets('after the grid scrolled too, both return to the top', (
      tester,
    ) async {
      await open(
        tester,
        screen: const ExploreScreen(initialTab: ExploreTab.photos),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byType(ExploreFeedTile).first,
        const Offset(0, -900),
      );
      await tester.pumpAndSettle();
      final p = positions(tester);
      expect(p.outer.pixels, greaterThan(1));
      expect(p.inner.pixels, greaterThan(1));
      retap.retap();
      await tester.pumpAndSettle();
      expect(p.outer.pixels, 0);
      expect(p.inner.pixels, 0);
      expect(feed.calls, 1);
      retap.retap();
      await tester.pumpAndSettle();
      expect(feed.calls, 2);
      expect(feed.tokens.last, isNull);
    });
  });

  testWidgets('tapping Explore again does nothing while For you is open', (
    tester,
  ) async {
    await open(
      tester,
      screen: const ExploreScreen(initialTab: ExploreTab.photos),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('For you'));
    await tester.pumpAndSettle();
    expect(feed.calls, 1);
    retap.retap();
    await tester.pumpAndSettle();
    expect(feed.calls, 1);
  });

  testWidgets('without beacons and location there is no Nearby tab', (
    tester,
  ) async {
    await open(tester, features: _allFlags.difference({'beacons', 'location'}));
    expect(tabLabels(tester), ['For you', 'Photos']);
    expect(beacons.calls, isEmpty);
  });

  testWidgets('tapping For you shows the trends and people sections', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('For you'));
    await tester.pumpAndSettle();
    expect(tabBar(tester).selectedIndex, 0);
    expect(find.byType(ExploreTrendsSection), findsOneWidget);
    expect(find.byType(ExplorePeopleSection), findsOneWidget);
    expect(find.byType(ExplorePlansSection), findsOneWidget);
  });

  testWidgets('the Nearby tab lists the plans, asked for once', (tester) async {
    await open(
      tester,
      screen: const ExploreScreen(initialTab: ExploreTab.nearby),
    );
    expect(tabBar(tester).selectedIndex, 1);
    expect(find.byType(ExploreNearbySection), findsOneWidget);
    expect(beacons.calls, ['nearby']);
  });

  testWidgets('photos on For you: whole rows, and See all opens the tab', (
    tester,
  ) async {
    feed.pages[null] = ExploreFeedPage(items: exploreFeedItems(8));
    await open(tester, size: const Size(390, 3000));
    await tester.pumpAndSettle();
    // Eight photos fill two rows of the mosaic, not two and a bit.
    expect(find.text(kExplorePhotosTitle), findsOneWidget);
    expect(find.byType(ExploreFeedTile), findsNWidgets(6));
    final big = tester.getSize(find.byType(ExploreFeedTile).first);
    final small = tester.getSize(find.byType(ExploreFeedTile).at(1));
    expect(big.width, closeTo(small.width * 2 + 4, 0.1));
    expect(big.height, closeTo(small.height * 2 + 4, 0.1));
    await tester.tap(
      find.bySemanticsLabel('See all photos people posted'),
    );
    await tester.pumpAndSettle();
    expect(tabBar(tester).selectedIndex, 2);
    expect(feed.calls, 1);
  });

  testWidgets('no photos: For you leaves the section out', (tester) async {
    await open(tester);
    await tester.pumpAndSettle();
    expect(find.text(kExplorePhotosTitle), findsNothing);
  });

  testWidgets('without a feed repository the Photos tab is empty', (
    tester,
  ) async {
    await open(
      tester,
      screen: const ExploreScreen(initialTab: ExploreTab.photos),
      withFeed: false,
    );
    expect(tester.takeException(), isNull);
    expect(tabBar(tester).selectedIndex, 2);
    expect(feedBody, findsNothing);
  });

  group('exploreTabOfLink', () {
    test('maps the link values', () {
      expect(exploreTabOfLink('for-you'), ExploreTab.forYou);
      expect(exploreTabOfLink('nearby'), ExploreTab.nearby);
      expect(exploreTabOfLink('photos'), ExploreTab.photos);
      // The photos' name until they had a tab of their own.
      expect(exploreTabOfLink('explore'), ExploreTab.photos);
      expect(exploreTabOfLink('trending'), isNull);
      expect(exploreTabOfLink(null), isNull);
    });

    test('resolveExploreTab falls back to For you', () {
      expect(
        resolveExploreTab(ExploreTab.forYou, const []),
        ExploreTab.forYou,
      );
      expect(
        resolveExploreTab(ExploreTab.photos, ExploreTab.values),
        ExploreTab.photos,
      );
    });
  });
}
