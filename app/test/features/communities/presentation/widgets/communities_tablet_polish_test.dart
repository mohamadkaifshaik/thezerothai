import 'dart:async';

import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/communities_tablet_rig.dart';

/// T8a polish: the fixes of the T8a UX review (items 1-8 and the log's
/// copy). Every item is tablet-only; phones and desktop keep T8a's tests.

final _communityPath = AppRouter.communityPath(kRigCommunityId);

// R10 (F23): Explore is a tab at every tablet width (the tablet layout has no
// side pane), so the copy says "from Explore".
List<pb.Community> _directoryOf(int n) => [
  for (var i = 0; i < n; i++)
    pb.Community(
      communityId: '${100 + i}',
      name: 'Club $i',
      memberCount: Int64(2),
      viewerRole: pb.CommunityRole.COMMUNITY_ROLE_NONE,
    ),
];

void main() {
  group('2. the description (R10 review item 11: in the header)', () {
    testWidgets('band B: the description is in the page header, no card and '
        'no pane', (tester) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, location: _communityPath, width: 1024);
      expect(find.text('About this community'), findsNothing);
      expect(
        inCommunitiesPage(find.text('Openings, endgames and puzzles')),
        findsOneWidget,
      );
      // Rules are in the About tab only: the Posts tab is open.
      expect(inCommunitiesPage(find.text('Rules')), findsNothing);
    });

    testWidgets('band B: no description, no card', (tester) async {
      final rig = CommunitiesTabletRig();
      rig.server.description = '';
      await rig.pump(tester, location: _communityPath, width: 1024);
      expect(find.text('About this community'), findsNothing);
      await tester.tap(find.text('About'));
      await tester.pumpAndSettle();
      expect(inCommunitiesPage(find.text('Rules')), findsOneWidget);
    });

    testWidgets('band A: no pane, the description stays in the page only', (
      tester,
    ) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, location: _communityPath, width: 744);
      expect(find.text('About this community'), findsNothing);
    });
  });

  group('3. pages pushed over Home draw inline, never a pane', () {
    testWidgets('a community pushed over Home: no pane on the first frame or '
        'after, the page is the community', (tester) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, location: AppRouter.homePath, width: 1024);
      unawaited(rig.router.push(_communityPath));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(
        inCommunitiesPage(find.text('Openings, endgames and puzzles')),
        findsOneWidget,
      );
      await tester.tap(find.text('About'));
      await tester.pumpAndSettle();
      expect(inCommunitiesPage(find.text('Be kind')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('/communities pushed over Home: no pane, Explore '
        'communities inline', (tester) async {
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, location: AppRouter.homePath, width: 1024);
      unawaited(rig.router.push(AppRouter.communitiesPath));
      await tester.pump();
      await tester.pumpAndSettle();
      await showDirectory(tester);
      expect(
        inCommunitiesPage(find.byKey(const ValueKey('community-78'))),
        findsOneWidget,
      );
    });
  });

  group('5. the directory: all rows, no Show more', () {
    for (final w in <double>[744, 1024]) {
      testWidgets('at $w, 12 rows: all reachable, no Show more, no pane', (
        tester,
      ) async {
        final rig = CommunitiesTabletRig();
        rig.server.directory = _directoryOf(12);
        await rig.pump(tester, width: w, height: 1100);
        await showDirectory(tester);
        await tester.scrollUntilVisible(
          inCommunitiesPage(find.byKey(const ValueKey('community-111'))),
          100,
          scrollable: find
              .descendant(
                of: findCommunitiesPage(),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.text('Show more'), findsNothing);
        expect(rig.server.count('directory'), 1);
      });
    }
  });

  group('the Join pill takes a tap anywhere in its 48 dp box', () {
    for (final dy in <double>[-5, 5]) {
      testWidgets('band B, ${dy < 0 ? 'above' : 'below'} the 36 dp pill', (
        tester,
      ) async {
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, width: 1024, height: 1100);
        await showDirectory(tester);
        final pill = inCommunitiesPage(
          find.descendant(
            of: find.byKey(const ValueKey('community-78')),
            matching: find.byType(AppPillButton),
          ),
        );
        final ink = tester.getRect(
          find.descendant(of: pill, matching: find.byType(InkWell)),
        );
        expect(tester.getSize(pill).height, AppSpacing.minTapTarget);
        // One spoken button, as before (the wider target is not announced).
        expect(find.bySemanticsLabel('Join Book club'), findsOneWidget);
        await tester.tapAt(
          Offset(ink.center.dx, dy < 0 ? ink.top + dy : ink.bottom + dy),
        );
        await tester.pumpAndSettle();
        expect(rig.server.count('join:78'), 1);
      });
    }
  });
}
