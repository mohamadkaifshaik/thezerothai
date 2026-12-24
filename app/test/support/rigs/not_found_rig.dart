import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/beacons/data/beacons_repository.dart';
import 'package:dzeroth/features/home/presentation/not_found_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/search/data/recent_searches_store.dart';
import 'package:dzeroth/features/search/data/search_repository.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../fakes/fake_beacons_server.dart';
import '../fakes/fake_search_repository.dart';
import '../fixtures/beacons_fixtures.dart';
import 'search_field_rig.dart';

/// Three plans near the viewer, in 2099.
FakeBeaconsServer notFoundPlans() {
  pb.NearbyBeacon plan(
    String id,
    String title,
    String venue,
    DateTime start,
    pb.BeaconActivity activity,
  ) => pb.NearbyBeacon(
    view: beaconView(
      id: id,
      title: title,
      venue: venue,
      startAt: start,
      activity: activity,
      accepted: 2,
      openSpots: 5,
    ),
    proximity: pb.AreaProximity.AREA_PROXIMITY_SAME_AREA,
  );
  return FakeBeaconsServer()
    ..nearby.addAll([
      plan(
        '1',
        'Sunrise walk',
        'Cubbon Park, main gate',
        DateTime(2099, 12, 27, 6, 15),
        pb.BeaconActivity.BEACON_ACTIVITY_WALK,
      ),
      plan(
        '2',
        'Filter coffee and sketching',
        'Third Wave, Indiranagar',
        DateTime(2099, 12, 27, 17, 30),
        pb.BeaconActivity.BEACON_ACTIVITY_COFFEE,
      ),
      plan(
        '3',
        'Third plan',
        'Hall',
        DateTime(2099, 12, 28, 9),
        pb.BeaconActivity.BEACON_ACTIVITY_MEAL,
      ),
    ]);
}

/// The page for an address nothing answers, behind a real router.
class NotFoundRig {
  NotFoundRig({
    required this.plans,
    this.features = const {'search', 'beacons', 'location'},
  });

  final FakeBeaconsServer plans;
  final Set<String> features;

  /// The last page opened from it.
  String? opened;

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.light,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final onboarding = MockSearchOnboardingBloc();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: features,
      ),
    );
    Widget page(BuildContext _, GoRouterState state) {
      opened = '${state.uri}';
      return const Scaffold();
    }

    final router = GoRouter(
      initialLocation: '/nowhere',
      errorBuilder: (_, _) => const NotFoundScreen(),
      routes: [
        for (final path in ['/home', '/search', '/plans/:id'])
          GoRoute(path: path, builder: page),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<BeaconsRepository>.value(value: plans),
          RepositoryProvider<SearchRepository>.value(
            value: FakeSearchRepository(),
          ),
          RepositoryProvider<RecentSearchesStore>.value(
            value: FakeRecentSearchesStore(),
          ),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboarding,
          child: MaterialApp.router(
            routerConfig: router,
            debugShowCheckedModeBanner: false,
            theme: buildAppTheme(brightness: brightness),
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
}
