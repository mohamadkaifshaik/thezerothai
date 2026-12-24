import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fakes/fake_beacons_server.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/communities_tablet_rig.dart';

// How the Communities pages look.

const _community = '/communities/$kRigCommunityId';

void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    String location = '/communities',
    CommunityRole role = CommunityRole.COMMUNITY_ROLE_MEMBER,
    bool plans = false,
  }) async {
    final rig = CommunitiesTabletRig()..server.viewerRole = role;
    if (plans) {
      rig.beacons = FakeBeaconsServer()
        ..byCommunity[kRigCommunityId] = [
          for (final (i, title) in const [
            'Blitz evening at the library',
            'Endgames for beginners',
          ].indexed)
            beaconView(
              id: '9$i',
              startAt: DateTime(2099, 6, 5 + i, 18),
              title: title,
              venue: 'State Central Library',
              activity: BeaconActivity.BEACON_ACTIVITY_STUDY,
              openSpots: 5,
              accepted: 2 - i,
              communityId: kRigCommunityId,
            )..viewer.canRequest = true,
        ];
    }
    await rig.pump(
      tester,
      location: location,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
      flags: {...kCommunitiesTabletFlags, if (plans) 'beacons'},
    );
  }

  pictureScreen('communities', open, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen(
    'community',
    (tester, look) => open(tester, look, location: _community, plans: true),
  );
  pictureScreen('community_plans', (tester, look) async {
    await open(tester, look, location: _community, plans: true);
    await tester.tap(find.text('Plans, 2'));
    await tester.pumpAndSettle();
  });
  pictureScreen(
    'community_members',
    (tester, look) => open(tester, look, location: '$_community/members'),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
  pictureScreen(
    'community_log',
    (tester, look) => open(
      tester,
      look,
      location: '$_community/moderation-log',
      role: CommunityRole.COMMUNITY_ROLE_MODERATOR,
    ),
  );
  pictureScreen(
    'community_new',
    (tester, look) => open(tester, look, location: '/communities/new'),
  );
}
