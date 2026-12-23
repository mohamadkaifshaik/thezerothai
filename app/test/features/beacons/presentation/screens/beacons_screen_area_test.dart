import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/beacons/presentation/beacons_screen.dart';
import 'package:dzeroth/features/location/data/location_repository.dart';
import 'package:dzeroth/features/location/domain/location_feature_flag.dart';
import 'package:dzeroth/features/location/domain/location_models.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/rigs/beacons_rig.dart';
import '../../../../support/rigs/theme_harness.dart' show MatrixEnv;
import '../../../../support/fakes/fake_beacons_server.dart';
import '../../../../support/fakes/fake_location_repository.dart';

const _consent = ConsentInfo(granted: true, copyVersion: 2);

/// `/plans` with a saved area (audit P1-2): "Near <area>" first and loaded;
/// with location on and no area, the choose-an-area prompt over Public.
void main() {
  late FakeBeaconsServer server;
  final start = DateTime.now().add(const Duration(days: 1));

  setUp(() => server = FakeBeaconsServer());

  Future<void> open(
    WidgetTester tester,
    LocationRepository location, {
    Size size = const Size(360, 800),
  }) => pumpPlansRouter(
    tester,
    beacons: server,
    location: location,
    env: MatrixEnv(brightness: Brightness.light, size: size, textScale: 1),
    features: const {kFeatureBeacons, kFeatureLocation},
    routes: [
      GoRoute(path: '/plans', builder: (_, _) => const BeaconsScreen()),
      GoRoute(path: '/plans/:id', builder: (_, _) => const SizedBox()),
    ],
  ).then((_) {});

  for (final size in const [Size(360, 800), Size(1280, 900)]) {
    testWidgets('a saved area opens on the plans near it (${size.width})', (
      tester,
    ) async {
      server.nearbyArea = fakeAreaOne;
      server.nearby.add(
        pb.NearbyBeacon(
          view: beaconView(startAt: start, id: '3000', title: 'Near tea'),
          proximity: pb.AreaProximity.AREA_PROXIMITY_SAME_AREA,
        ),
      );
      server.public.add(
        beaconView(startAt: start, id: '3001', title: 'Far tea'),
      );
      await open(
        tester,
        FakeLocationRepository(
          settings: const LocationSettingsData(
            area: fakeAreaOne,
            consent: _consent,
          ),
        ),
        size: size,
      );

      expect(find.text('Alpha Nagar'), findsWidgets);
      expect(find.text('Near tea'), findsOneWidget);
      expect(find.text('Far tea'), findsNothing);
      expect(find.text(kPlansAreaPrompt), findsNothing);

      await tester.tap(find.text('Alpha Nagar').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('All public plans'));
      await tester.pumpAndSettle();
      expect(find.text('Far tea'), findsOneWidget);
    });
  }

  testWidgets('location on, no area: the prompt over the Public list', (
    tester,
  ) async {
    server.public.add(beaconView(startAt: start, id: '3001', title: 'Far tea'));
    await open(
      tester,
      FakeLocationRepository(settings: const LocationSettingsData()),
    );

    expect(find.text(kPlansAreaPrompt), findsOneWidget);
    expect(find.text(kPlansChooseArea), findsOneWidget);
    expect(find.text('Far tea'), findsOneWidget);
  });
}
