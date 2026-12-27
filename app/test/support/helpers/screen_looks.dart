import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'focus_walk.dart';
import 'readable_check.dart';
import 'screen_golden.dart';

/// A window a screen is pictured in.
class ScreenLook {
  const ScreenLook(
    this.name,
    this.size,
    this.brightness, {
    this.textScale = 1,
    this.direction = TextDirection.ltr,
  });

  final String name;
  final Size size;
  final Brightness brightness;
  final double textScale;
  final TextDirection direction;

  double get width => size.width;
  double get height => size.height;
}

const kPhoneLight = ScreenLook('phone_light', Size(390, 844), Brightness.light);
const kPhoneDark = ScreenLook('phone_dark', Size(390, 844), Brightness.dark);
const kTabletLight = ScreenLook(
  'tablet_light',
  Size(744, 1133),
  Brightness.light,
);
const kDesktopDark = ScreenLook(
  'desktop_dark',
  Size(1440, 900),
  Brightness.dark,
);

/// Text at twice its size on a phone, where a row or a header breaks first.
const kPhoneLargeText = ScreenLook(
  'phone_text_200',
  Size(390, 844),
  Brightness.light,
  textScale: 2,
);

/// The windows of a whole screen: each layout once, each theme on both sides
/// of the phone boundary.
const kScreenLooks = [kPhoneLight, kPhoneDark, kTabletLight, kDesktopDark];

/// The windows of a dialog or a menu: it looks the same on every page.
const kOverlayLooks = [kPhoneLight, kPhoneDark];

/// One picture of a screen per look, in `goldens/` beside the test file. See
/// `screen_golden.dart` for where they are compared and how to renew them.
///
/// The pictures are the reference of the shared-parts work: a change that
/// moves a screen shows up here, and one that should not, does not. [open]
/// must draw nothing that depends on the day the test runs.
///
/// Off CI the pictures are not compared; the screen is still opened, so it
/// must build and fit.
///
/// Each is also checked for text and icons too faint to read, and for controls
/// a screen reader cannot name.
///
/// The phone's light look and the desktop's dark one are also walked with Tab:
/// every control must show that it has the keyboard focus, with nothing over it.
void pictureScreen(
  String name,
  Future<void> Function(WidgetTester tester, ScreenLook look) open, {
  List<ScreenLook> looks = kScreenLooks,
}) {
  for (final look in looks) {
    testWidgets('$name, ${look.name}', (tester) async {
      // The debug ribbon would hide the header's last button.
      WidgetsApp.debugAllowBannerOverride = false;
      addTearDown(() => WidgetsApp.debugAllowBannerOverride = true);
      await open(tester, look);
      expect(tester.takeException(), isNull);
      await expectScreenGolden(tester, '${name}_${look.name}');
      expect(await faintInk(tester), isEmpty, reason: 'enough contrast');
      expect(await unspoken(tester), isEmpty, reason: 'for a screen reader');
    });
    if (look != kPhoneLight && look != kDesktopDark) continue;
    testWidgets('$name, ${look.name}: Tab shows where it is', (tester) async {
      await open(tester, look);
      final unseen = [
        for (final stop in await walkFocus(tester))
          if (!stop.isSeen || stop.covered) stop,
      ];
      expect(tester.takeException(), isNull);
      expect(unseen, isEmpty, reason: unseen.join('\n'));
    });
  }
}
