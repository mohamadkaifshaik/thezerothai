import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pbenum.dart';
import 'package:flutter_test/flutter_test.dart';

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
  }) async {
    final rig = CommunitiesTabletRig()..server.viewerRole = role;
    await rig.pump(
      tester,
      location: location,
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
    );
  }

  pictureScreen('communities', open, looks: [...kScreenLooks, kPhoneLargeText]);
  pictureScreen(
    'community',
    (tester, look) => open(tester, look, location: _community),
  );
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
