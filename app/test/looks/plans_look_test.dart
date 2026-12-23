import 'package:dzeroth/features/beacons/presentation/widgets/form/discard_plan_dialog.dart';
import 'package:dzeroth/features/location/domain/location_models.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes/fake_location_repository.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/plans_tablet_rig.dart';

// How the Plans pages look.

/// A day that is always ahead, so the cards print the same date on any day
/// the test runs. The single-figure day shows how a card pads it.
DateTime _start(int hour) => DateTime(2099, 6, 5, hour);

void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    String location = '/plans',
    bool organiser = false,
    bool near = false,
    bool forms = false,
  }) async {
    final rig = PlansTabletRig()..clock = () => DateTime(2099, 6, 4, 11);
    var hour = 9;
    for (final list in [rig.server.public, rig.server.mine]) {
      for (var i = 0; i < list.length; i++) {
        final b = list[i].beacon;
        list[i] = beaconView(
          startAt: _start(hour++),
          id: b.beaconId,
          title: b.title,
          venue: b.venue,
          canManage: organiser,
        );
      }
    }
    if (near) {
      rig.location = FakeLocationRepository(
        settings: const LocationSettingsData(
          area: fakeAreaOne,
          consent: ConsentInfo(granted: true, copyVersion: 2),
        ),
      );
      rig.server
        ..nearbyArea = fakeAreaOne
        ..nearbyCount = (pb.NearbyCount()..plans = 12);
      const plans = [
        ('Filter coffee and sketching', BeaconActivity.BEACON_ACTIVITY_COFFEE),
        ('Doubles, all levels', BeaconActivity.BEACON_ACTIVITY_SPORTS),
        ('Dosa trail, four stops', BeaconActivity.BEACON_ACTIVITY_MEAL),
        ('Sunrise walk', BeaconActivity.BEACON_ACTIVITY_WALK),
        ('Quiet study hour', BeaconActivity.BEACON_ACTIVITY_STUDY),
      ];
      for (final (i, (title, activity)) in plans.indexed) {
        rig.server.nearby.add(
          pb.NearbyBeacon(
            view: beaconView(
              startAt: DateTime(2099, 6, 5 + i ~/ 2, 9 + i),
              id: '$i',
              title: title,
              venue: 'Venue of plan ${i + 1}',
              activity: activity,
              accepted: i,
            ),
            proximity: pb.AreaProximity.AREA_PROXIMITY_SAME_AREA,
          ),
        );
      }
    }
    final id = kRigPlans.first.$1;
    rig.server.going[id] = [
      participant(userId: 'sana', name: 'Sana Iyer'),
      participant(userId: 'kabir', name: 'Kabir Rao'),
    ];
    rig.server.requests[id] = [
      participant(
        userId: 'meera',
        name: 'Meera Nair',
        state: ParticipantState.PARTICIPANT_STATE_REQUESTED,
        note: 'I can bring a board game.',
      ),
    ];
    await rig.pump(
      tester,
      location: location,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
      realForms: forms,
    );
  }

  final plan = '/plans/${kRigPlans.first.$1}';

  pictureScreen(
    'plans',
    (tester, look) => open(tester, look, near: true),
    looks: [
      ...kScreenLooks,
      kPhoneLargeText,
      const ScreenLook('tablet_wide_light', Size(1024, 768), Brightness.light),
    ],
  );
  pictureScreen('plans_place', (tester, look) async {
    await open(tester, look, near: true);
    await tester.tap(find.text('Alpha Nagar').first);
    await tester.pumpAndSettle();
  }, looks: kOverlayLooks);
  pictureScreen(
    'plans_mine',
    (tester, look) => open(tester, look, location: '/plans/mine'),
  );
  pictureScreen('plan', (tester, look) => open(tester, look, location: plan));
  pictureScreen(
    'plan_people',
    (tester, look) =>
        open(tester, look, location: '$plan/people', organiser: true),
  );
  pictureScreen('plan_discard', (tester, look) async {
    await open(tester, look);
    confirmDiscardPlan(
      tester.element(find.byType(Scaffold).first),
      title: 'Discard this plan?',
      body: 'Your plan is not posted yet.',
    ).ignore();
    await tester.pumpAndSettle();
    expect(find.text('Discard'), findsOneWidget);
  }, looks: kOverlayLooks);
  Future<void> form(WidgetTester tester, ScreenLook look, String location) =>
      open(tester, look, location: location, organiser: true, forms: true);
  pictureScreen(
    'plan_new',
    (tester, look) => form(tester, look, '/plans/new'),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen(
    'plan_edit',
    (tester, look) => form(tester, look, '$plan/edit'),
  );
}
