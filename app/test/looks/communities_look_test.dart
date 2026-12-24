import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pbenum.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart';
import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes/fake_beacons_server.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/communities_tablet_rig.dart';

// How the Communities pages look.

const _community = '/communities/$kRigCommunityId';

/// Three the viewer is in, with news, then some to join.
List<Community> _directory() => [
  for (final (id, name, members, posts, plans, category, joined, private)
      in const [
        (kRigCommunityId, 'Chess club', 3100, 6, 2, 'LEARNING', true, false),
        ('81', 'Sunday Shuttlers', 412, 0, 4, 'SPORTS', true, false),
        ('82', 'Bengaluru Film Photographers', 1900, 0, 0, 'ART', true, false),
        ('83', 'Filter Coffee Society', 3100, 0, 4, 'FOOD', false, false),
        ('84', 'Turf Football South', 860, 0, 1, 'SPORTS', false, false),
        ('85', 'Flat 12 Board Games', 85, 0, 0, 'GAMING', false, true),
        ('86', 'Lakeside Readers', 240, 0, 0, 'LEARNING', false, false),
      ])
    Community(
      communityId: id,
      name: name,
      memberCount: Int64(members),
      newPostCount: posts,
      plansThisWeek: plans,
      category: CommunityCategory.values.firstWhere(
        (c) => c.name.endsWith('_$category'),
      ),
      viewerRole: joined
          ? CommunityRole.COMMUNITY_ROLE_MEMBER
          : CommunityRole.COMMUNITY_ROLE_NONE,
      visibility: private
          ? CommunityVisibility.COMMUNITY_VISIBILITY_PRIVATE
          : CommunityVisibility.COMMUNITY_VISIBILITY_PUBLIC,
    ),
];

void main() {
  setUpAll(loadScreenFonts);

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    String location = '/communities',
    CommunityRole role = CommunityRole.COMMUNITY_ROLE_MEMBER,
    bool plans = false,
    List<Community>? directory,
  }) async {
    final rig = CommunitiesTabletRig()..server.viewerRole = role;
    if (directory != null) rig.server.directory = directory;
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

  pictureScreen(
    'communities',
    (tester, look) => open(tester, look, plans: true, directory: _directory()),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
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
    (tester, look) async {
      await open(tester, look, location: '/communities/new');
      await tester.enterText(createFormField('Name'), 'Balcony Farmers');
      await tester.enterText(
        createFormField('Description'),
        'Tomatoes, herbs and too many chillies, grown above the city.',
      );
      await tester.tap(find.bySemanticsLabel('Category Food'));
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
    },
  );
}
