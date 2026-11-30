import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/graph/data/graph_repository.dart';
import 'package:dzeroth/features/graph/presentation/bloc/suggestions_cubit.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/search/data/recent_searches_store.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/features/search/presentation/bloc/trends_cubit.dart';
import 'package:dzeroth/features/search/presentation/explore_screen.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/shared/widgets/primitives/app_tab_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fake_beacons_server.dart';
import '../../../support/fake_search_repository.dart';
import '../../../support/search_field_rig.dart';
import '../../../support/suggestions_fixtures.dart';
import '../../../support/theme_harness.dart';

class _MockGraph extends Mock implements GraphRepository {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

void main() {
  late FakeSuggestionsRepository suggestions;
  late SuggestionsCubit cubit;
  late FakeBeaconsServer beacons;
  late _MockOnboarding onboarding;

  setUp(() {
    suggestions = FakeSuggestionsRepository([
      for (var i = 1; i <= 5; i++) suggestedUser(i),
    ]);
    cubit = SuggestionsCubit(repository: suggestions);
    beacons = FakeBeaconsServer();
    onboarding = _MockOnboarding();
  });

  tearDown(() => cubit.close());

  Future<void> open(
    WidgetTester tester, {
    Set<String> features = const {
      'search',
      'trends',
      'graph',
      'follow_suggestions',
      'beacons',
    },
    Size size = const Size(360, 800),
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
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<OnboardingBloc>.value(value: onboarding),
            BlocProvider<SuggestionsCubit>.value(value: cubit),
            BlocProvider<TrendsCubit>(
              create: (_) => TrendsCubit(repository: FakeSearchRepository()),
            ),
          ],
          child: const ExploreScreen(),
        ),
      ),
      size: size,
    );
  }

  List<String> tabLabels(WidgetTester tester) => [
    for (final t in tester.widget<AppTabBar>(find.byType(AppTabBar)).tabs)
      t.label,
  ];

  testWidgets('only the five Explore tabs appear with discovery enabled', (
    tester,
  ) async {
    await open(
      tester,
      features: const {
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
      },
    );
    expect(tabLabels(tester), [
      'For you',
      'Trending',
      'Latest',
      'Media',
      'Communities',
    ]);
    expect(beacons.calls, ['nearby']);
  });

  testWidgets('plans and suggestions do not create tabs', (tester) async {
    await open(tester);
    expect(find.byType(AppTabBar), findsNothing);
    expect(beacons.calls, isEmpty);
  });
}
