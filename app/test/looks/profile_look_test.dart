import 'package:cached_network_image/cached_network_image.dart';
import 'package:dzeroth/core/share/share_links.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fakes/failing_image_cache.dart';
import '../support/helpers/screen_golden.dart';
import '../support/helpers/screen_looks.dart';
import '../support/rigs/profile_tablet_rig.dart';

// How a profile looks, with its menu and its list of people.

const _other = '/profile/$kRigOtherHandle';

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
      ..plansHosted = 14;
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
