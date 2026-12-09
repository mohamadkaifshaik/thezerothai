import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/user/follow_pill.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/rigs/communities_tablet_rig.dart';

/// The compact pills of the communities pages take a tap anywhere in their
/// 48 dp box (the shared `AppPillButton`), at a phone, a tablet and a desktop
/// width, and each tap next to a neighbour still goes to the nearest control.
///
/// - The Join pill of an Explore row on phones and in the wide Explore tab.
/// - Pin to Home beside Join on the community hero.

const _widths = <double>[360, 1024, 1440];

/// The Join pill of the "Book club" Explore row.
Finder _joinPill() => find
    .descendant(
      of: find.byKey(const ValueKey('explore-78')),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is AppPillButton ||
            widget is Semantics && widget.properties.label == 'Join Book club',
      ),
    )
    .first;

/// The pill (the 36 dp `Ink`) inside [button].
Rect _pillOf(WidgetTester tester, Finder button) =>
    tester.getRect(find.descendant(of: button, matching: find.byType(Ink)));

/// Scrolls [button] into view and checks the whole box is on screen (an
/// off-screen `tapAt` silently misses).
Future<Rect> _boxInView(WidgetTester tester, Finder button) async {
  expect(button, findsOneWidget);
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  final box = tester.getRect(button);
  final view = Offset.zero & tester.view.physicalSize;
  expect(view.contains(box.topLeft) && view.contains(box.bottomRight), isTrue);
  expect(box.height, AppSpacing.minTapTarget);
  expect(_pillOf(tester, button).height, AppSize.pillCompact);
  return box;
}

void main() {
  group('the Join pill of an Explore row takes a tap anywhere in its box', () {
    for (final width in _widths) {
      for (final dy in <double>[-5, 5]) {
        final where = dy < 0 ? 'above' : 'below';
        testWidgets('$width dp: 5 dp $where the 36 dp pill joins, and opens '
            'nothing', (tester) async {
          final rig = CommunitiesTabletRig();
          await rig.pump(tester, width: width, height: 1100);
          await showExploreTab(tester);
          await _boxInView(tester, _joinPill());
          final pill = _pillOf(tester, _joinPill());
          await tester.tapAt(
            Offset(pill.center.dx, dy < 0 ? pill.top + dy : pill.bottom + dy),
          );
          await tester.pumpAndSettle();
          expect(rig.server.count('join:78'), 1);
          expect(rig.uri.path, AppRouter.communitiesPath);
        });
      }
    }
  });

  group('the Join pill and its row: each tap goes to the nearest', () {
    for (final width in _widths) {
      testWidgets('$width dp: just outside the box opens the row, just '
          'inside it joins', (tester) async {
        final rig = CommunitiesTabletRig();
        await rig.pump(tester, width: width, height: 1100);
        await showExploreTab(tester);
        final box = await _boxInView(tester, _joinPill());
        final pill = _pillOf(tester, _joinPill());
        final row = tester.getRect(
          find
              .descendant(
                of: find.byKey(const ValueKey('explore-78')),
                matching: find.byType(InkWell),
              )
              .first,
        );
        // Under the row: a card row whose name would get under 140 dp beside
        // the pill (R10 review item 14; 360 in the test font).
        final paneRow = box.top >= row.bottom - 0.5;
        if (paneRow) {
          // The pill sits under the row: its box starts where the row's ink
          // ends (the 6 dp band was the row's dead space).
          expect(row.bottom, box.top);
        } else {
          // Inline the pill follows the row's ink, which ends at the box.
          expect(row.right, lessThanOrEqualTo(box.left));
          expect(box.left - row.right, lessThan(AppSpacing.sm));
        }
        // Just outside the box, on the row: the row opens the community.
        final outside = paneRow
            ? Offset(pill.center.dx, box.top - 1)
            : Offset(box.left - 1, pill.top + 5);
        expect(row.contains(outside), isTrue);
        await tester.tapAt(outside);
        await tester.pumpAndSettle();
        expect(rig.uri.path, AppRouter.communityPath('78'));
        expect(rig.server.count('join:'), 0);

        rig.router.pop();
        await tester.pumpAndSettle();
        expect(rig.uri.path, AppRouter.communitiesPath);
        expect(tester.getRect(_joinPill()), box);
        // Just inside the box, beside the pill: the Join pill.
        await tester.tapAt(
          paneRow
              ? Offset(pill.center.dx, box.top + 1)
              : Offset(box.left + 1, pill.top - 5),
        );
        await tester.pumpAndSettle();
        expect(rig.server.count('join:78'), 1);
        expect(rig.uri.path, AppRouter.communitiesPath);
      });
    }
  });

  group('the community hero: Pin to Home and Join side by side', () {
    // The hero's Join (the List hero's Follow pill, on navy).
    Finder heroJoin() => find
        .ancestor(of: find.text('Join'), matching: find.byType(FollowPill))
        .first;
    // A phone draws Pin as the List hero's stadium button; tablet and
    // desktop as the shared Pin to Home pill.
    Finder pin() => find
        .ancestor(
          of: find.text('Pin to Home'),
          matching: find.byWidgetPredicate(
            (w) => w is OutlinedButton || w is AppPillButton,
          ),
        )
        .first;

    Future<CommunitiesTabletRig> pumpHero(
      WidgetTester tester,
      double width,
    ) async {
      final rig = CommunitiesTabletRig();
      rig.server.viewerRole = pb.CommunityRole.COMMUNITY_ROLE_NONE;
      await rig.pump(
        tester,
        location: AppRouter.communityPath(kRigCommunityId),
        width: width,
        height: 1100,
      );
      return rig;
    }

    for (final width in _widths) {
      testWidgets('$width dp: both are 48 dp targets with clear air between; '
          'each tap goes to its own button', (tester) async {
        final rig = await pumpHero(tester, width);
        final pinBox = tester.getRect(pin());
        final joinBox = tester.getRect(heroJoin());
        expect(pinBox.height, greaterThanOrEqualTo(AppSpacing.minTapTarget));
        expect(
          tester.getSize(find.bySemanticsLabel('Join Chess club')).height,
          greaterThanOrEqualTo(AppSpacing.minTapTarget - 0.5),
        );
        // Side by side, Pin first, and they do not overlap.
        expect(joinBox.left, greaterThanOrEqualTo(pinBox.right));
        // The gap between them takes nothing.
        await tester.tapAt(
          Offset((pinBox.right + joinBox.left) / 2, pinBox.center.dy),
        );
        await tester.pumpAndSettle();
        expect(rig.pinCalls, 0);
        expect(rig.server.count('join:'), 0);

        await tester.tap(pin());
        await tester.pumpAndSettle();
        expect(rig.pinCalls, 1);
        expect(rig.server.count('join:'), 0);

        await tester.tap(heroJoin());
        await tester.pumpAndSettle();
        expect(rig.server.count('join:$kRigCommunityId'), 1);
        expect(rig.pinCalls, 1);
      });
    }
  });

  for (final width in _widths) {
    testWidgets('$width dp: the row and its Join pill stay one spoken node '
        'each; the pill node is the 48 dp box', (tester) async {
      final handle = tester.ensureSemantics();
      final rig = CommunitiesTabletRig();
      await rig.pump(tester, width: width, height: 1100);
      // R10 (F23): the directory is the Explore tab at every width.
      await showExploreTab(tester);
      final box = await _boxInView(tester, _joinPill());
      expect(find.bySemanticsLabel('Join Book club'), findsOneWidget);
      final node = tester.getSemantics(find.bySemanticsLabel('Join Book club'));
      expect(node.rect.size, box.size);
      expect(find.bySemanticsLabel(RegExp(r'^Book club, ')), findsOneWidget);
      handle.dispose();
    });
  }
}
