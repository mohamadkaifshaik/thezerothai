import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/shared/widgets/primitives/display/app_chip.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/beacon_row.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/small_plan_card.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/bloc/suggestions_cubit.dart';
import 'package:dzeroth/features/location/domain/location_models.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/search/data/recent_searches_store.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/domain/explore_feed.dart';
import 'package:dzeroth/features/search/domain/explore_tab.dart';
import 'package:dzeroth/features/search/presentation/bloc/trends_cubit.dart';
import 'package:dzeroth/features/search/presentation/explore_screen.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_nearby_section.dart';
import 'package:dzeroth/features/search/presentation/widgets/explore/explore_plans_section.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/location/v1/location.pb.dart' as loc;
import 'package:dzeroth/gen/dzeroth/location/v1/location.pbenum.dart'
    as locenum;
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/feedback/app_notice_banner.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fixtures/beacons_fixtures.dart';
import '../../../support/fakes/fake_beacons_server.dart';
import '../../../support/fakes/fake_explore_feed_repository.dart';
import '../../../support/fakes/fake_search_repository.dart';
import '../../../support/rigs/search_field_rig.dart';
import '../../../support/fixtures/suggestions_fixtures.dart';
import '../../../support/rigs/theme_harness.dart';
import '../../../support/helpers/ui_tooltip_finder.dart';

class _MockGraph extends Mock implements GraphRepository {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

const _alpha = AreaRef(
  id: 'in.x.a',
  name: 'Alpha',
  type: AreaType.area,
  cityId: 'in.x',
  cityName: 'Xcity',
);

/// Explore's Nearby view: available with `location` and `beacons`, the prompt, the
/// list with its count and scope switch, and the area line on each card.
/// Explore opens on its Explore tab; the For you tests open the other tab.
void main() {
  late FakeBeaconsServer beacons;
  late FakeExploreFeedRepository feed;
  late _MockOnboarding onboarding;
  late SuggestionsCubit suggestions;
  final start = DateTime.now().add(const Duration(days: 1));

  pb.NearbyBeacon row(
    int i, {
    pb.AreaProximity proximity = pb.AreaProximity.AREA_PROXIMITY_SAME_AREA,
    bool withArea = true,
  }) {
    final view = beaconView(
      startAt: start,
      id: '${3000 + i}',
      title: 'Plan $i',
    );
    if (withArea) {
      view.beacon.area = loc.AreaSummary(
        areaId: 'in.x.b',
        name: 'Beta',
        kind: locenum.AreaKind.AREA_KIND_AREA,
        cityId: 'in.x',
        cityName: 'Xcity',
      );
    }
    return pb.NearbyBeacon(view: view, proximity: proximity);
  }

  setUp(() {
    beacons = FakeBeaconsServer()..nearbyArea = _alpha;
    feed = FakeExploreFeedRepository();
    onboarding = _MockOnboarding();
    suggestions = SuggestionsCubit(
      repository: FakeSuggestionsRepository([suggestedUser(1)]),
    );
  });

  tearDown(() => suggestions.close());

  Future<void> open(
    WidgetTester tester, {
    Set<String> features = const {'search', 'trends', 'beacons', 'location'},
    Size size = const Size(360, 800),
    double textScale = 1,
    ExploreTab? tab = ExploreTab.forYou,
    FakeSearchRepository? search,
  }) async {
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        enabledFeatures: features,
        profile: identity.Profile(userId: 'me', handle: 'me'),
      ),
    );
    final repository = search ?? FakeSearchRepository();
    await pumpThemed(
      tester,
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<GraphRepository>.value(value: _MockGraph()),
          RepositoryProvider<BeaconsRepository>.value(value: beacons),
          RepositoryProvider<SearchRepository>.value(value: repository),
          RepositoryProvider<RecentSearchesStore>.value(
            value: FakeRecentSearchesStore(),
          ),
          RepositoryProvider<ExploreFeedRepository>.value(value: feed),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<SuggestionsCubit>.value(value: suggestions),
            BlocProvider<TrendsCubit>(
              create: (_) => TrendsCubit(repository: repository),
            ),
          ],
          child: ExploreScreen(initialTab: tab),
        ),
      ),
      size: size,
      textScale: textScale,
    );
  }

  Future<void> openNearby(WidgetTester tester, {Size? size}) async {
    await open(
      tester,
      size: size ?? const Size(360, 800),
      tab: ExploreTab.nearby,
    );
  }

  List<String> tabLabels(WidgetTester tester) => [
    for (final t in tester.widget<AppTabBar>(find.byType(AppTabBar)).tabs)
      t.label,
  ];

  testWidgets('For you lays out live plans, three ranks and two suggestions', (
    tester,
  ) async {
    beacons.nearby.addAll([row(1), row(2), row(3)]);
    beacons.nearbyCount = pb.NearbyCount(plans: 8);
    await suggestions.close();
    suggestions = SuggestionsCubit(
      repository: FakeSuggestionsRepository([
        suggestedUser(1)..bio = 'Hosts cricket plans',
        suggestedUser(2),
        suggestedUser(3),
      ]),
    );
    final search = FakeSearchRepository()
      ..trendsResult = TrendsResult(
        computedAt: DateTime.now(),
        trends: [
          for (var rank = 1; rank <= 5; rank++)
            searchTrend('tag$rank', 2140, rank),
        ],
      );
    await open(
      tester,
      size: const Size(390, 844),
      features: const {
        'search',
        'trends',
        'beacons',
        'location',
        'graph',
        'follow_suggestions',
      },
      search: search,
    );

    final field = find.byType(TextField);
    // A 44 dp pill drawn in the field's 48 dp touch target.
    expect(tester.getSize(field).height, 48);
    final pill = tester
        .widget<TextField>(field)
        .decoration!
        .enabledBorder!
        .getOuterPath(Offset.zero & tester.getSize(field))
        .getBounds();
    expect(pill.height, 44);
    expect(find.byUiTooltip('Explore settings'), findsOneWidget);
    expect(find.text('Plans near Alpha'), findsOneWidget);
    expect(find.byType(SmallPlanCard), findsNWidgets(3));
    expect(find.text('2.14K posts'), findsNWidgets(3));
    expect(find.text('#tag4'), findsNothing);
    // One for the plans, one for the trends.
    expect(find.text('See all'), findsNWidgets(2));
    expect(find.text('People to follow'), findsOneWidget);
    expect(find.textContaining(' · Hosts cricket plans'), findsOneWidget);
    expect(find.text('Follow'), findsNWidgets(2));
  });

  testWidgets('For you: the floating header scrolls away and comes back '
      'whole at large text sizes', (tester) async {
    beacons.nearby.add(row(1));
    await open(tester, size: const Size(320, 480), textScale: 2);
    final search = find.byType(TextField);
    final initial = tester.getRect(search);
    final heading = find.text('Plans near Alpha');
    final nearbyTop = tester.getTopLeft(heading).dy;
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -60));
    await tester.pumpAndSettle();
    // The header floats (it snaps away with the list), the list moves up.
    expect(tester.getRect(search).top, lessThan(initial.top));
    expect(tester.getTopLeft(heading).dy, lessThan(nearbyTop));

    await tester.drag(find.byType(CustomScrollView), const Offset(0, 60));
    await tester.pumpAndSettle();
    // Back in place, the field at its full size.
    expect(tester.getRect(search), initial);
    expect(tester.takeException(), isNull);
  });

  group('pull to refresh', () {
    testWidgets('For you refreshes Nearby and the trends', (tester) async {
      beacons.nearby.add(row(1));
      final search = FakeSearchRepository();
      await open(tester, search: search);
      beacons.calls.clear();
      search.calls.clear();

      await tester.fling(
        find.byType(CustomScrollView).first,
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(beacons.calls, contains('nearby'));
      expect(search.calls.where((c) => c.startsWith('trends:')), isNotEmpty);
    });

    testWidgets('Explore refreshes the feed, not Nearby or the trends', (
      tester,
    ) async {
      beacons.nearby.add(row(1));
      final search = FakeSearchRepository();
      await open(tester, search: search, tab: ExploreTab.photos);
      expect(feed.calls, 1);
      beacons.calls.clear();
      search.calls.clear();

      await tester.fling(find.byType(TabBarView), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(feed.calls, 2);
      expect(beacons.calls, isNot(contains('nearby')));
      expect(search.calls.where((c) => c.startsWith('trends:')), isEmpty);
    });
  });

  group('which tabs show', () {
    testWidgets(
      'location and beacons: Nearby has a tab, and For you its plans',
      (tester) async {
        await open(tester);
        expect(tabLabels(tester), ['For you', 'Nearby', 'Photos']);
        expect(find.byType(ExplorePlansSection), findsOneWidget);
        expect(beacons.calls, ['nearby']);
      },
    );

    testWidgets('the direct link opens Nearby with one call', (tester) async {
      await open(tester, tab: ExploreTab.nearby);
      expect(beacons.calls, ['nearby']);
    });

    testWidgets('the direct link with location off falls back to the tabs', (
      tester,
    ) async {
      await open(
        tester,
        features: {'search', 'trends', 'beacons'},
        tab: ExploreTab.nearby,
      );
      expect(beacons.calls, isEmpty);
      expect(tabLabels(tester), ['For you', 'Photos']);
    });

    testWidgets('location off: no Nearby tab, no plans on For you', (
      tester,
    ) async {
      await open(tester, features: const {'search', 'trends', 'beacons'});
      expect(tabLabels(tester), ['For you', 'Photos']);
      expect(find.byType(ExplorePlansSection), findsNothing);
      expect(find.text('Nearby'), findsNothing);
    });

    testWidgets('beacons off: no Nearby tab, no plans on For you', (
      tester,
    ) async {
      await open(tester, features: const {'search', 'trends', 'location'});
      expect(tabLabels(tester), ['For you', 'Photos']);
      expect(find.byType(ExplorePlansSection), findsNothing);
      expect(find.text('Nearby'), findsNothing);
    });

    testWidgets('FEATURE_DISABLED falls back to the tabs', (tester) async {
      beacons.nearbyRefusals.add(
        const FeatureDisabledException('off', feature: 'location'),
      );
      await openNearby(tester);
      expect(tabLabels(tester), ['For you', 'Photos']);
      expect(find.byType(ExploreNearbySection), findsNothing);
    });
  });

  group('count copy', () {
    test('none, few, exact, about', () {
      expect(nearbyCountText(null), isNull);
      expect(nearbyCountText(pb.NearbyCount()), isNull);
      expect(nearbyCountText(pb.NearbyCount(few: true)), 'A few plans');
      expect(nearbyCountText(pb.NearbyCount(plans: 14)), '14 plans');
      expect(nearbyCountText(pb.NearbyCount(plans: 120)), 'About 120 plans');
      expect(nearbyCountText(pb.NearbyCount(plans: 1000)), 'About 1000+ plans');
    });
  });

  group('the plans of For you', () {
    testWidgets('a card opens its plan, See all opens Plans', (tester) async {
      beacons.nearby.addAll([row(1), row(2)]);
      final handle = tester.ensureSemantics();
      await open(tester);
      expect(
        find.bySemanticsLabel(RegExp('^Coffee, Plan 1, Public')),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('See all plans near alpha'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('no area: asks for one', (tester) async {
      beacons.nearbyRefusals.add(const StateConflictException('area_not_set'));
      await open(tester);
      expect(find.text('Plans near you'), findsOneWidget);
      expect(find.text(kNearbyChooseArea), findsOneWidget);
    });

    testWidgets('none near: says so in one line', (tester) async {
      await open(tester);
      expect(find.text('No plans near Alpha yet'), findsOneWidget);
      expect(find.byType(SmallPlanCard), findsNothing);
    });

    testWidgets('a failure offers another try', (tester) async {
      beacons.nearbyRefusals.add(const NetworkException('offline'));
      await open(tester);
      beacons.nearby.add(row(1));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(SmallPlanCard), findsOneWidget);
    });
  });

  group('the Nearby tab', () {
    testWidgets('no area: the prompt, no list', (tester) async {
      beacons.nearbyRefusals.add(const StateConflictException('area_not_set'));
      await openNearby(tester);
      expect(find.text(kNearbyPromptTitle), findsOneWidget);
      expect(find.text(kNearbyChooseArea), findsOneWidget);
      expect(find.byType(BeaconRow), findsNothing);
    });

    testWidgets('list with the exact count, the scope switch and labels', (
      tester,
    ) async {
      beacons.nearby.addAll([
        row(1),
        row(2, proximity: pb.AreaProximity.AREA_PROXIMITY_NEIGHBOURING),
        row(3, proximity: pb.AreaProximity.AREA_PROXIMITY_SAME_CITY),
        row(4, withArea: false),
      ]);
      beacons.nearbyCount = pb.NearbyCount(plans: 14);
      await openNearby(tester, size: const Size(360, 3000));

      expect(find.text('In your area · Alpha'), findsOneWidget);
      expect(find.text('14 plans'), findsOneWidget);
      expect(find.widgetWithText(AppFilterPill, 'Your area'), findsOneWidget);
      expect(
        find.widgetWithText(AppFilterPill, 'All of Xcity'),
        findsOneWidget,
      );
      expect(find.byType(BeaconRow), findsWidgets);
      expect(find.text('In your area'), findsWidgets);
      expect(find.text('Nearby: Beta'), findsOneWidget);
      expect(find.text('In Xcity'), findsOneWidget);
      expect(find.textContaining(' km'), findsNothing);
    });

    testWidgets('a few plans reads "A few plans"', (tester) async {
      beacons.nearby.add(row(1));
      beacons.nearbyCount = pb.NearbyCount(few: true);
      await openNearby(tester);
      expect(find.text('A few plans'), findsOneWidget);
    });

    testWidgets('the City scope asks the server again', (tester) async {
      beacons.nearby.add(row(1));
      await openNearby(tester);
      await tester.tap(find.widgetWithText(AppFilterPill, 'All of Xcity'));
      await tester.pumpAndSettle();
      expect(beacons.nearbyScopes.last, pb.NearbyScope.NEARBY_SCOPE_CITY);
    });

    testWidgets('a city area has no scope switch', (tester) async {
      beacons.nearbyArea = const AreaRef(
        id: 'in.x',
        name: 'Xcity',
        type: AreaType.city,
        cityId: 'in.x',
        cityName: 'Xcity',
      );
      beacons.nearby.add(row(1));
      await openNearby(tester);
      expect(find.byType(AppFilterPill), findsNothing);
    });

    testWidgets('empty: No plans near <area> yet', (tester) async {
      await openNearby(tester);
      expect(find.text('No plans near Alpha yet'), findsOneWidget);
    });

    testWidgets('error with retry', (tester) async {
      beacons.nearbyRefusals.add(const NetworkException('offline'));
      await openNearby(tester);
      expect(find.text('Try again'), findsOneWidget);
      beacons.nearby.add(row(1));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.byType(BeaconRow), findsOneWidget);
    });

    testWidgets('scrolling asks for the next page', (tester) async {
      beacons.nearby.addAll([for (var i = 0; i < 25; i++) row(i)]);
      await openNearby(tester);
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, -6000),
        4000,
      );
      await tester.pumpAndSettle();
      expect(beacons.calls, ['nearby', 'nearby']);
      expect(find.text('Load more'), findsNothing);
    });

    testWidgets('pull to refresh asks again', (tester) async {
      beacons.nearby.add(row(1));
      await openNearby(tester);
      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pumpAndSettle();
      expect(beacons.calls.length, 2);
    });

    testWidgets('tablet and desktop widths keep the list', (tester) async {
      for (final size in const [Size(800, 900), Size(1280, 900)]) {
        beacons = FakeBeaconsServer()
          ..nearbyArea = _alpha
          ..nearby.add(row(1));
        await openNearby(tester, size: size);
        expect(find.byType(BeaconRow), findsOneWidget, reason: '$size');
        expect(tester.takeException(), isNull, reason: '$size');
      }
    });
  });

  testWidgets('Nearby: a refresh that fails says so over the plans it keeps', (
    tester,
  ) async {
    beacons.nearby.addAll([row(1), row(2)]);
    await openNearby(tester);
    expect(find.byType(BeaconRow), findsNWidgets(2));

    beacons.nearbyRefusals.add(const NetworkException('offline'));
    await tester.fling(find.text('Plan 1'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(find.byType(BeaconRow), findsNWidgets(2));
    expect(find.byType(AppNoticeBanner), findsOneWidget);
  });
}
