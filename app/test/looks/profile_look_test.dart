import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes/failing_image_cache.dart';
import '../support/fixtures/beacons_fixtures.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/profile_tablet_rig.dart';

// How a profile looks, with its menu and its list of people.

const _other = '/profile/$kRigOtherHandle';

/// Plans years away from the real clock, so each names its whole date and the
/// pictures read the same on any day.
pb.BeaconView _plan(int n, String title, DateTime startAt) => beaconView(
  id: '$n'.padLeft(19, '0'),
  title: title,
  venue: 'Cubbon Park, main gate',
  activity: pb.BeaconActivity.BEACON_ACTIVITY_WALK,
  organiserId: kRigOtherId,
  organiserName: 'Kaif Shaik',
  accepted: 2,
  openSpots: 5,
  status: startAt.isBefore(DateTime(2020))
      ? pb.BeaconStatus.BEACON_STATUS_ENDED
      : pb.BeaconStatus.BEACON_STATUS_OPEN,
  startAt: startAt,
);

void main() {
  setUpAll(() async {
    await loadScreenFonts();
    // Set before the rig saves the previous one: reading the default builds
    // the real manager (path_provider).
    CachedNetworkImageProvider.defaultCacheManager = FailingImageCacheManager();
  });

  Future<void> open(
    WidgetTester tester,
    ScreenLook look, {
    String location = '/profile/$kRigOwnHandle',
  }) {
    // Only formatted, as "Joined March 2026".
    final rig = ProfileTabletRig()
      ..joinedAt = DateTime.utc(2026, 3, 14)
      ..followedBy = true
      ..plansHosted = 14
      ..plans = [
        _plan(1, 'Sunrise walk', DateTime(2099, 6, 7, 6, 15)),
        _plan(2, 'Lake loop', DateTime(2099, 6, 9, 18)),
      ]
      ..pastPlans = [_plan(3, 'Night market', DateTime(2019, 5, 4, 19))];
    return rig.pump(
      tester,
      location: location,
      flags: const {
        ...kProfileTabletFlags,
        'beacons',
        'messaging',
        'lists',
        'reports',
      },
      shareLinks: ShareLinks(origin: 'https://dzeroth.com'),
      width: look.width,
      height: look.height,
      brightness: look.brightness,
      textScale: look.textScale,
      textDirection: look.direction,
    );
  }

  pictureScreen('profile_own', open);
  pictureScreen(
    'profile_other',
    (tester, look) => open(tester, look, location: _other),
  );
  pictureScreen('profile_plans', (tester, look) async {
    await open(tester, look, location: _other);
    await tester.tap(
      find.descendant(of: find.byType(AppTabBar), matching: find.text('Plans')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sunrise walk'), findsWidgets);
  });
  pictureScreen('profile_menu', (tester, look) async {
    await open(tester, look, location: _other);
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await tester.pumpAndSettle();
    expect(find.text('Block'), findsOneWidget);
  }, looks: kOverlayLooks);
  pictureScreen(
    'followers',
    (tester, look) => open(tester, look, location: '$_other/followers'),
    looks: [...kScreenLooks, kPhoneLargeText],
  );
}
