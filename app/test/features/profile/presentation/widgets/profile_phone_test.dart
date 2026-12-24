import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_header.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_media_grid.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_media_strip.dart';
import 'package:dzeroth/features/timeline/domain/feed_key.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:dzeroth/shared/widgets/user/follow_pill.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';


import '../../../../support/helpers/app_fonts.dart';
import '../../../../support/helpers/ui_tooltip_finder.dart';
import '../../../../support/rigs/profile_tablet_rig.dart';

/// The profile on a phone: the header, the tab bar and the Media grid. Real
/// fonts, so the equal tabs fit their share as on a device.
void main() {
  setUpAll(() async {
    await loadAppFonts();
    registerFallbackValue(const FeedKey.home());
  });

  final header = find.byType(ProfileHeader);

  group('the screen', () {
    testWidgets('own profile: header and the Profile tab bar with '
        'Posts selected', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, width: 390, flags: kProfileTabletFlags);

      expect(header, findsOneWidget);
      final bar = tester.widget<AppTabBar>(
        inProfilePage(find.byType(AppTabBar)),
      );
      // The Notifications-style bar the other tabbed screens use.
      expect(bar.style, AppTabBarStyle.zNotifications);
      expect(bar.selectedIndex, 0);
      expect(
        [for (final t in bar.tabs) t.label],
        ['Posts', 'Reposts', 'Media', 'Articles'],
      );
      // All four tabs share the row (no scroller).
      expect(
        find.descendant(
          of: find.byType(AppTabBar),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
      // The status-bar icons stand on the drawing (Alice's has a light sky).
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).systemOverlayStyle,
        SystemUiOverlayStyle.dark,
      );
    });

    testWidgets('selecting Media shows a 3-column grid, 2 dp apart, and a '
        'tile opens the photo', (tester) async {
      final rig = ProfileTabletRig()..mediaPosts = 7;
      await rig.pump(tester, width: 390, flags: kProfileTabletFlags);

      await tester.tap(
        find.descendant(
          of: find.byType(AppTabBar),
          matching: find.text('Media'),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<AppTabBar>(find.byType(AppTabBar)).selectedIndex, 2);

      expect(find.byType(ProfileMediaGridSliver), findsOneWidget);
      final tiles = find.byType(ProfileMediaThumb);
      expect(tiles, findsWidgets);
      final rects = [
        for (final e in tiles.evaluate())
          tester.getRect(find.byWidget(e.widget)),
      ];
      // Square tiles, three to a row, a 2 dp gap.
      expect(rects.first.width, closeTo(rects.first.height, 0.01));
      final firstRow = rects.where((r) => r.top == rects.first.top).toList();
      expect(firstRow, hasLength(3));
      expect(
        firstRow[1].left - firstRow[0].right,
        closeTo(AppProfileLayout.mediaGap, 0.01),
      );
      // No post card: the grid replaces the rows.
      expect(find.textContaining('media post'), findsNothing);

      await tester.tap(tiles.first);
      await tester.pumpAndSettle();
      expect(rig.uri.path, startsWith('/post/m'));
    });

    testWidgets("another person's profile: Follow and Message, no Edit", (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        location: '/profile/$kRigOtherHandle',
        width: 390,
        flags: {...kProfileTabletFlags, 'messaging', 'reports'},
      );

      expect(header, findsOneWidget);
      expect(find.text('Edit profile'), findsNothing);
      expect(find.byUiTooltip('Settings'), findsNothing);
      // Kaif's drawing has a dark sky.
      expect(
        tester.widget<AppBar>(find.byType(AppBar)).systemOverlayStyle,
        SystemUiOverlayStyle.light,
      );
      expect(find.byTooltip('Message @$kRigOtherHandle'), findsOneWidget);
      expect(find.widgetWithText(FollowPill, 'Follow'), findsOneWidget);
    });

    testWidgets('large text: the scrolling bar takes over, no label is cut', (
      tester,
    ) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        width: 360,
        flags: kProfileTabletFlags,
        textScale: 2,
      );
      await tester.drag(find.byType(NestedScrollView), const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(
        tester.widget<AppTabBar>(find.byType(AppTabBar)).style,
        AppTabBarStyle.zNotifications,
      );
      // The labels no longer fit their equal share: the bar scrolls instead.
      expect(
        find.descendant(
          of: find.byType(AppTabBar),
          matching: find.byType(SingleChildScrollView),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
