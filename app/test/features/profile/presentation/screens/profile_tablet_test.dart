import 'dart:async';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/shell_geometry.dart';
import 'package:dzeroth/features/graph/presentation/graph_list_screen.dart';
import 'package:dzeroth/features/graph/presentation/widgets/who_to_follow_card.dart';
import 'package:dzeroth/features/profile/presentation/profile_screen.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_media_strip.dart';
import 'package:dzeroth/features/search/presentation/widgets/search/app_search_field.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_side_column.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/context_pane_rig.dart' show expectTabletPanes;
import '../../../../support/rigs/profile_tablet_rig.dart';
import '../../../../support/rigs/theme_harness.dart';

const _widths = <double>[360, 599, 600, 839, 840, 1024, 1199, 1200];

bool _tabletFlags(Set<String> flags) => true;

/// The labels of the page's tab bar, and the selected one.
(List<String>, String) _tabs(WidgetTester tester) {
  final bar = tester.widget<AppTabBar>(inProfilePage(find.byType(AppTabBar)));
  final labels = [for (final t in bar.tabs) t.label];
  return (labels, labels[bar.selectedIndex]);
}

const _allTabs = ['Posts', 'Reposts', 'Media', 'Articles'];

/// The narrowest window with room for the side column.
const _besideMin = 1024.0;

void main() {
  group('Profile: widths', () {
    for (final MapEntry(key: mode, value: flags) in kProfileFlagModes.entries) {
      for (final w in _widths) {
        // Where it fits, the side column carries the Media grid, lent by the
        // page.
        final sideMedia = w >= _besideMin;
        testWidgets(
          '$mode at $w: tabs in the page, '
          '${sideMedia ? 'Media strip in the side column' : 'no Media strip'}',
          (tester) async {
            final rig = ProfileTabletRig();
            await rig.pump(tester, width: w, flags: flags);
            expect(tester.takeException(), isNull);

            // The Media tab is the media (F).
            expect(_tabs(tester).$1, _allTabs);
            if (sideMedia) {
              expect(find.byType(ProfileMediaStrip), findsOneWidget);
              // One Media feed call: the page's own Media tab feed.
              expect(rig.count('feed:$kRigOwnId:media'), 1);
            } else {
              expect(find.byType(ProfileMediaStrip), findsNothing);
              expect(find.byType(ProfileMediaStripPlaceholder), findsNothing);
              // Nobody opened Media: no call for it.
              expect(rig.count('feed:$kRigOwnId:media'), 0);
            }
            expect(rig.count('feed:$kRigOwnId:posts'), 1);
            expect(rig.count('profile:'), 1);
            expect(
              find.byType(AppSideColumn),
              sideMedia ? findsOneWidget : findsNothing,
            );
          },
        );
      }
    }
  });

  group('Profile: pushed and the Media tab', () {
    testWidgets('pushed over Home at 1024: the strip beside it, gone '
        'after pop', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester, location: AppRouter.homePath);

      unawaited(rig.router.push(AppRouter.profileByIdPath(kRigOtherId)));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.byType(ProfileMediaStrip), findsOneWidget);
      expect(rig.count('feed:$kRigOtherId:media'), 1);

      rig.router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileMediaStrip), findsNothing);
    });

    for (final w in <double>[744, 1024]) {
      testWidgets('at $w: the Media feed is asked for once', (tester) async {
        final rig = ProfileTabletRig();
        await rig.pump(tester, width: w);
        expect(rig.count('feed:$kRigOwnId:media'), w >= _besideMin ? 1 : 0);
        await tester.tap(inProfilePage(find.text('Media')).first);
        await tester.pumpAndSettle();
        expect(_tabs(tester).$2, 'Media');
        expect(rig.count('feed:$kRigOwnId:media'), 1);
        expect(
          find.byType(ProfileMediaStrip),
          w >= _besideMin ? findsOneWidget : findsNothing,
        );
      });
    }
  });

  group('Profile: state across resizes', () {
    testWidgets('the same page, its tab and one call per feed across '
        '1024/839/840/1199/1200/599/600/1024', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester);
      await tester.tap(inProfilePage(find.text('Reposts')));
      await tester.pumpAndSettle();
      final page = tester.state<NestedScrollViewState>(
        find.byType(NestedScrollView),
      );
      for (final w in <double>[839, 840, 1199, 1200, 599, 600, 1024]) {
        await rig.resize(tester, w);
        expect(tester.takeException(), isNull, reason: '$w');
        expect(_tabs(tester).$2, 'Reposts', reason: '$w');
        // The side column carries the Media grid where it fits.
        expect(
          find.byType(ProfileMediaStrip),
          w >= _besideMin ? findsOneWidget : findsNothing,
          reason: '$w',
        );
      }
      expect(
        tester.state<NestedScrollViewState>(find.byType(NestedScrollView)),
        same(page),
      );
      expect(rig.count('profile:'), 1);
      expect(rig.count('feed:$kRigOwnId:posts'), 1);
      expect(rig.count('feed:$kRigOwnId:reposts'), 1);
      // One Media call, for the side column.
      expect(rig.count('feed:$kRigOwnId:media'), 1);
    });
  });

  group('Profile: layout', () {
    forEachThemeAndWidth(
      'tablet matrix (section 5.5): profile',
      (tester, env) async {
        final width = env.size.width;
        final rig = ProfileTabletRig();
        await rig.pump(
          tester,
          width: width,
          height: env.size.height,
          textScale: env.textScale,
          brightness: env.brightness,
        );
        expect(tester.takeException(), isNull);
        // The page takes the content the side column leaves.
        final page = tester.getRect(find.byType(ProfileScreen));
        final content = width - AppSize.railCompact;
        expect(page.left, AppSize.railCompact);
        final feed = ShellGeometry.tabletFeedWidthFor(content);
        // With the column, a line between the two.
        expect(page.width, feed == null ? content : feed - 1);
      },
      widths: kTabletMatrixWidths,
      textScales: kTabletTextScales,
      heights: kTabletHeights,
    );

    for (final w in <double>[834, 1024]) {
      testWidgets('the header menu stays anchored at $w (section 4.2)', (
        tester,
      ) async {
        final rig = ProfileTabletRig();
        await rig.pump(
          tester,
          width: w,
          location: AppRouter.profilePath(kRigOtherHandle),
        );
        final more = inProfilePage(find.byType(PopupMenuButton<String>));
        await tester.tap(more.first);
        await tester.pumpAndSettle();
        expect(find.text('Mute'), findsOneWidget);
        expect(find.byType(Dialog), findsNothing);
        final menu = tester.getRect(
          find
              .ancestor(of: find.text('Mute'), matching: find.byType(Material))
              .first,
        );
        final trigger = tester.getRect(more.first);
        // Anchored at its button, inside the primary pane.
        expect((menu.top - trigger.top).abs(), lessThan(trigger.height + 8));
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
      });
    }
  });

  group('GraphList (Followers / Following)', () {
    for (final MapEntry(key: mode, value: flags) in kProfileFlagModes.entries) {
      for (final w in _widths) {
        testWidgets('$mode at $w, pushed from the profile: people to follow '
            'beside it where they fit', (tester) async {
          final rig = ProfileTabletRig();
          await rig.pump(tester, width: w, flags: flags);
          await tester.tap(
            inProfilePage(find.bySemanticsLabel('12 followers')),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byType(GraphListScreen), findsOneWidget);
          expect(rig.count('followers:$kRigOwnId'), 1);
          expect(find.byType(ProfileMediaStrip), findsNothing);
          if (_tabletFlags(flags) && w >= 600 && w < 1200) {
            final beside = w >= _besideMin;
            expect(
              find.byType(WhoToFollowCard),
              beside ? findsOneWidget : findsNothing,
            );
            if (!beside) {
              expectTabletPanes(tester, find.byType(GraphListScreen), w);
            }
          }
        });
      }
    }

    testWidgets('band B: back on the profile the Media feed is not asked for '
        'again', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(tester);
      await tester.tap(inProfilePage(find.bySemanticsLabel('34 following')));
      await tester.pumpAndSettle();
      expect(find.byType(GraphListScreen), findsOneWidget);
      rig.router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(rig.count('feed:$kRigOwnId:media'), 1);
    });

    testWidgets('a typed /profile/:h/followers at 1024: no pane, no search '
        'field, no Who to follow', (tester) async {
      final rig = ProfileTabletRig();
      await rig.pump(
        tester,
        location: AppRouter.followersPath(kRigOtherHandle),
      );
      expect(find.byType(AppSearchField), findsNothing);
      expect(find.byType(WhoToFollowCard), findsNothing);
    });
  });
}
