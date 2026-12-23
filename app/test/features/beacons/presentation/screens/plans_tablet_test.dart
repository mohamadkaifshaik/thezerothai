import 'dart:async';

import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/core/widgets/shell/app_nav_rail.dart';
import 'package:dzeroth/features/beacons/domain/beacon_labels.dart';
import 'package:dzeroth/features/beacons/domain/beacons_feature_flag.dart';
import 'package:dzeroth/features/beacons/presentation/beacon_people_screen.dart';
import 'package:dzeroth/features/beacons/presentation/beacon_screen.dart';
import 'package:dzeroth/features/beacons/presentation/beacons_screen.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/beacon_row.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/rigs/plans_tablet_rig.dart';
import '../../../../support/rigs/theme_harness.dart';
import '../../../../support/helpers/ui_tooltip_finder.dart';

const _kIdC = '1234567890123456791';
final _mine1 = kRigMine[0].$1;

/// The heading of the viewer's next plans.
const _next = 'Your next plans';

/// The title text of a plan row.
Finder _row(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(BeaconRow));

Rect _primary(WidgetTester tester) =>
    tester.getRect(find.byKey(const ValueKey('tablet-primary')));

/// The back button in [scope].
Finder _back(Finder scope) =>
    find.descendant(of: scope, matching: find.byUiTooltip('Back'));

/// The Plans page from phone to desktop, and the pages behind it.
void main() {
  // The viewer's next plans have a place from 600 dp, and only there is
  // ListMyBeacons sent; two columns of cards from 840 dp of page.
  group('widths (/plans)', () {
    const widths = <double>[360, 599, 600, 839, 919, 920, 1024, 1199, 1200];
    for (final MapEntry(key: mode, value: flags) in kPlansFlagModes.entries) {
      for (final width in widths) {
        testWidgets('$mode at ${width.toInt()}', (tester) async {
          final rig = PlansTabletRig();
          await rig.pump(tester, width: width, flags: flags);

          final yours = width >= AppBreakpoints.mobile;
          expect(find.text(_next), yours ? findsOneWidget : findsNothing);
          expect(rig.server.mineLimits, yours ? [2] : isEmpty);
          expect(rig.count('list:'), 1);

          final first = tester.getRect(_row(kRigPlans[0].$2));
          final second = tester.getRect(_row(kRigPlans[1].$2));
          if (width >= 920) {
            expect(second.top, first.top, reason: 'side by side');
            expect(second.left, greaterThanOrEqualTo(first.right));
            // The next plans sit beside the cards, not over them.
            expect(
              tester.getRect(find.text(_next)).left,
              greaterThanOrEqualTo(second.right),
            );
          } else {
            expect(second.top, greaterThanOrEqualTo(first.bottom));
            expect(second.left, first.left);
          }
          expectNoOverflow(tester);
        });
      }
    }
  });

  group('two columns', () {
    testWidgets('desktop: the page takes the side column\'s room', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      await rig.pump(tester, width: 1440);
      expect(tester.getSize(find.byType(BeaconsScreen)).width, 974);

      // A plan is a page of the usual width again.
      await tester.tap(find.text(kRigPlans[0].$2));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(BeaconScreen)).width, 600);
    });

    testWidgets('RTL: the cards start at the right, the next plans end at '
        'the left', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(tester, textDirection: TextDirection.rtl);

      expect(tester.getRect(find.byType(AppNavRail)).right, 1024);
      final first = tester.getRect(_row(kRigPlans[0].$2));
      final second = tester.getRect(_row(kRigPlans[1].$2));
      expect(second.right, lessThanOrEqualTo(first.left));
      expect(
        tester.getRect(find.text(_next)).right,
        lessThanOrEqualTo(second.left),
      );
    });

    testWidgets('a card and a next plan open the plan with Back; the page '
        'reloads on return', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(tester);

      await tester.tap(find.text(kRigPlans[1].$2));
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.planPath(kBeaconIdB));
      expect(rig.router.canPop(), isTrue);
      await tester.tap(_back(find.byType(BeaconScreen)));
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.plansPath);
      expect(rig.count('list:'), 2);
      expect(rig.count('mine'), 2);

      await tester.tap(find.text(kRigMine[0].$2));
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.planPath(_mine1));
    });

    testWidgets('the header: My plans and New plan push their pages', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      await rig.pump(tester);

      await tester.tap(find.widgetWithText(AppPillButton, 'My plans'));
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.plansMinePath);
      rig.router.pop();
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(AppPillButton, 'New plan'));
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.planNewPath);
      rig.router.pop();
      await tester.pumpAndSettle();
      expect(rig.count('list:'), 3);
    });
  });

  group('one column (600-839)', () {
    testWidgets('the next plans over the cards; a row pushes the plan with '
        'Back; back reloads the page', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(tester, width: 744, height: 1133);

      expect(_primary(tester).width, 744 - AppSize.railCompact);
      expect(
        tester.getRect(find.byKey(const ValueKey('next-plans'))).bottom,
        lessThanOrEqualTo(tester.getRect(find.text(kRigPlans[0].$2)).top),
      );

      await tester.tap(find.text(kRigPlans[0].$2));
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.planPath(kBeaconIdA));
      expect(rig.router.canPop(), isTrue, reason: 'push');

      await tester.tap(_back(find.byType(BeaconScreen)));
      await tester.pumpAndSettle();
      expect(rig.uri.path, AppRouter.plansPath);
      expect(rig.count('list:'), 2);
      expect(rig.count('mine'), 2);
    });
  });

  group('a plan is its own page', () {
    for (final width in const <double>[360, 700, 1024, 1300]) {
      testWidgets('typed /plans/:id at ${width.toInt()}: the plan alone, one '
          'call, and Back goes up to /plans', (tester) async {
        final rig = PlansTabletRig();
        await rig.pump(
          tester,
          width: width,
          location: AppRouter.planPath(_kIdC),
        );
        expect(find.byType(BeaconRow), findsNothing);
        expect(rig.count('list:'), 0);
        expect(rig.count('get'), 1);

        await tester.tap(_back(find.byType(BeaconScreen)));
        await tester.pumpAndSettle();
        expect(rig.uri.path, AppRouter.plansPath);
        expect(find.byType(BeaconsScreen), findsOneWidget);
      });
    }

    testWidgets('a plan cancelled there says so on the list on return', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      rig.server.public[0] = beaconView(
        startAt: DateTime.now().add(const Duration(hours: 1)),
        id: kBeaconIdA,
        title: kRigPlans[0].$2,
        canManage: true,
      );
      await rig.pump(tester);
      expect(find.text('Cancelled'), findsNothing);
      await tester.tap(find.text(kRigPlans[0].$2));
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Cancel plan'));
      await tester.tap(find.text('Cancel plan'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppPillButton, 'Cancel plan').last);
      await tester.pumpAndSettle();
      expect(rig.count('cancel'), 1);

      await tester.tap(_back(find.byType(BeaconScreen)));
      await tester.pumpAndSettle();
      expect(find.text('Cancelled'), findsOneWidget);
    });
  });

  group('"Your next plans" states', () {
    testWidgets('empty: no card', (tester) async {
      final rig = PlansTabletRig();
      rig.server.mine.clear();
      await rig.pump(tester);

      expect(find.text(_next), findsNothing);
      expect(rig.server.mineLimits, [2]);
    });

    for (final (name, error) in <(String, AppException)>[
      ('failed', NetworkException('offline')),
      ('FEATURE_DISABLED on it alone', FeatureDisabledException('beacons')),
    ]) {
      testWidgets('$name: no card; the list stays; a pull asks again', (
        tester,
      ) async {
        final rig = PlansTabletRig();
        rig.server.mineRefusals.add(error);
        await rig.pump(tester, width: 700);
        expect(find.text(_next), findsNothing);
        expect(find.text(kRigPlans[0].$2), findsOneWidget);

        await tester.fling(
          find.text(kRigPlans[0].$2),
          const Offset(0, 400),
          1000,
        );
        await tester.pumpAndSettle();
        expect(find.text(_next), findsOneWidget);
        expect(rig.server.mineLimits, [2, 2]);
      });
    }
  });

  testWidgets('resizing: the same lists at every width, one load', (
    tester,
  ) async {
    final rig = PlansTabletRig();
    await rig.pump(tester, width: 1300);
    final list = rig.session!.list;
    for (final width in const <double>[1199, 919, 839, 1024, 1300]) {
      await rig.resize(tester, width);
      expect(find.text(kRigPlans[0].$2), findsOneWidget);
      expectNoOverflow(tester);
    }
    expect(rig.count('list:'), 1);
    expect(rig.count('mine'), 1);
    expect(rig.session!.list, same(list));
  });

  group('gates', () {
    testWidgets('beacons off at 1024: the paused page, full width; nothing '
        'created or sent', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(
        tester,
        flags: {...kPlansTabletFlags}..remove(kFeatureBeacons),
      );

      expect(find.text(kPlansPausedTitle), findsOneWidget);
      expect(_primary(tester).width, 1024 - AppSize.railCompact);
      expect(rig.session!.listIfCreated, isNull);
      expect(rig.session!.yourPlansIfCreated, isNull);
      expect(rig.server.calls, isEmpty);
    });

    testWidgets('beacons turning off in mid-session pauses the page', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      await rig.pump(tester);
      rig.flagChanges.add({...kPlansTabletFlags}..remove(kFeatureBeacons));
      await tester.pumpAndSettle();

      expect(find.byType(BeaconRow), findsNothing);
      expect(find.text(_next), findsNothing);
      expect(find.text(kPlansPausedTitle), findsOneWidget);
    });

    testWidgets('no app-level session: the page keeps its own', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(tester, hoisted: false);
      expect(find.text(kRigPlans[0].$2), findsOneWidget);
      expect(find.text(_next), findsOneWidget);
      expect(rig.count('list:'), 1);
      expect(rig.count('mine'), 1);
    });
  });

  group('meeting point in phone and wide plan details', () {
    for (final width in const <double>[360, 599, 700, 840, 1024, 1300]) {
      testWidgets('${width.toInt()}', (tester) async {
        final rig = PlansTabletRig();
        await rig.pump(
          tester,
          width: width,
          location: AppRouter.planPath(kBeaconIdA),
        );

        final venue = find.descendant(
          of: find.byType(BeaconScreen),
          matching: find.text('Venue of ${kRigPlans[0].$2}'),
        );
        expect(venue, findsOneWidget);
        final note = find.text(kMeetingPointNote);
        if (width < 600) {
          expect(note, findsNothing);
          expect(find.text('WHERE'), findsOneWidget);
        } else {
          expect(note, findsOneWidget);
          final venueRect = tester.getRect(venue);
          expect(
            tester.getRect(note).top,
            greaterThanOrEqualTo(venueRect.bottom),
          );
          expect(tester.getRect(note).left, venueRect.left);
        }
        expectNoOverflow(tester);
      });
    }
  });

  // R-inline: PlanPeople's summary under the header at every width.
  group('PlanPeople summary (all widths)', () {
    Future<PlansTabletRig> organiser(WidgetTester tester, double width) async {
      final rig = PlansTabletRig();
      rig.server.public[0] = beaconView(
        startAt: DateTime.now().add(const Duration(hours: 1)),
        id: kBeaconIdA,
        title: kRigPlans[0].$2,
        openSpots: 4,
        accepted: 1,
        canManage: true,
      );
      rig.server.going[kBeaconIdA] = [participant(userId: 'ann', name: 'Ann')];
      rig.server.requests[kBeaconIdA] = [
        participant(
          userId: 'cy',
          name: 'Cy',
          state: pb.ParticipantState.PARTICIPANT_STATE_REQUESTED,
        ),
      ];
      await rig.pump(
        tester,
        width: width,
        location: AppRouter.planPeoplePath(kBeaconIdA),
      );
      return rig;
    }

    for (final width in const <double>[360, 700, 840, 1024, 1300]) {
      testWidgets('organiser at ${width.toInt()}: going, requests, open '
          'spots and the note', (tester) async {
        await organiser(tester, width);

        final summary = find.byKey(const ValueKey('plan-people-summary'));
        expect(summary, findsOneWidget);
        // The header names the plan.
        expect(find.text(kRigPlans[0].$2), findsOneWidget);
        expect(
          find.descendant(
            of: summary,
            matching: find.text(
              width < 600 ? '2/5 going' : '1 going · 1 request · 3 open spots',
            ),
          ),
          findsOneWidget,
        );
        expect(
          find.text(kPeopleListNote),
          width < 600 ? findsNothing : findsOneWidget,
        );
        expectNoOverflow(tester);
      });
    }

    testWidgets('the counts follow an accept', (tester) async {
      final rig = await organiser(tester, 1024);

      await tester.tap(find.textContaining('Requests'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();

      expect(rig.count('respond:accept'), 1);
      expect(find.text('2 going · 0 requests · 2 open spots'), findsOneWidget);
    });

    testWidgets('a visitor who may not list: the counts, no requests, and '
        'the page says who may see it (once)', (tester) async {
      final rig = PlansTabletRig();
      await rig.pump(
        tester,
        width: 700,
        location: AppRouter.planPeoplePath(kBeaconIdA),
      );

      expect(find.text('0 going · 3 open spots'), findsOneWidget);
      expect(find.text(kPeopleListNote), findsNothing);
      expect(
        find.text('Only people who are going can see this list.'),
        findsOneWidget,
      );
    });
  });

  group('tablet matrix cells (20 cells)', () {
    for (final brightness in Brightness.values) {
      for (final width in kTabletMatrixWidths) {
        for (final scale in kTabletTextScales) {
          testWidgets('${brightness.name} ${width.toInt()}dp x$scale', (
            tester,
          ) async {
            final rig = PlansTabletRig();
            await rig.pump(
              tester,
              width: width,
              height: kTabletHeights[width]!,
              location: AppRouter.planPath(kBeaconIdA),
              textScale: scale,
              brightness: brightness,
            );

            expect(tester.takeException(), isNull);
            expect(tester.getRect(find.byType(AppNavRail)).left, 0);
            final content = width - AppSize.railCompact;
            final page = _primary(tester);
            expect(page.left, AppSize.railCompact);
            expect(page.width, content);
            expect(find.text(kMeetingPointNote), findsOneWidget);
          });
        }
      }
    }
  });

  testWidgets('text scale 2.0, 1024 x 768: two columns and the next plans '
      'fit; cards stay 48dp targets', (tester) async {
    final rig = PlansTabletRig();
    await rig.pump(tester, height: 768, textScale: 2);

    expectNoOverflow(tester);
    expect(find.text(_next), findsOneWidget);
    for (final row in tester.widgetList(find.byType(BeaconRow))) {
      expect(
        tester.getSize(find.byWidget(row)).height,
        greaterThanOrEqualTo(AppSpacing.minTapTarget),
      );
    }
    expect(rig.count('list:'), 1);
  });
}
