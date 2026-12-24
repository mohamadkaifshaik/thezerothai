import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/cards/plan_card.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_header.dart';
import 'package:dzeroth/features/profile/presentation/widgets/profile_plans.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/app_tab_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/helpers/geometry.dart';
import '../../../../support/helpers/profile_hero_finders.dart';
import '../../../../support/rigs/profile_tablet_rig.dart';

/// The plans of a profile: their own tab, and the next one of someone else
/// above their posts, or beside them on a wide window.
void main() {
  late ProfileTabletRig rig;
  final now = DateTime.now();

  pb.BeaconView plan(int n, String title, {required int days}) => beaconView(
    id: '$n'.padLeft(19, '0'),
    title: title,
    organiserId: kRigOtherId,
    startAt: DateTime(now.year, now.month, now.day + days, 12),
    status: days < 0
        ? pb.BeaconStatus.BEACON_STATUS_ENDED
        : pb.BeaconStatus.BEACON_STATUS_OPEN,
  );

  setUp(() {
    rig = ProfileTabletRig()
      ..plansHosted = 14
      ..plans = [
        plan(1, 'Sunrise walk', days: 1),
        plan(2, 'Zoo day', days: 3),
      ]
      ..pastPlans = [plan(3, 'Book swap', days: -2)];
  });

  Future<void> open(
    WidgetTester tester, {
    double width = 390,
    String handle = kRigOtherHandle,
    double textScale = 1,
    Set<String> flags = const {...kProfileTabletFlags, 'beacons'},
  }) async {
    await rig.pump(
      tester,
      location: '/profile/$handle',
      width: width,
      height: 1600,
      flags: flags,
      textScale: textScale,
    );
    expectNoOverflow(tester);
  }

  Finder tab(String label) => find.descendant(
    of: find.byType(AppTabBar),
    matching: find.text(label),
  );

  for (final width in [390.0, 744.0, 1024.0, 1440.0]) {
    testWidgets('${width.toInt()}: Plans lists what is to come by day, then '
        'the past ones, read when it is opened', (tester) async {
      await open(tester, width: width);
      expect(rig.count('hosted:'), 1);

      await tester.tap(tab('Plans'));
      await tester.pumpAndSettle();
      expectNoOverflow(tester);
      expect(rig.calls.where((c) => c.startsWith('hosted:')), [
        'hosted:$kRigOtherId',
        'hosted:$kRigOtherId:past',
      ]);
      final sunrise = tester.getTopLeft(find.text('Sunrise walk').first).dy;
      final zoo = tester.getTopLeft(find.text('Zoo day')).dy;
      final past = tester.getTopLeft(find.text('Past plans')).dy;
      expect(find.textContaining('Tomorrow, '), findsWidgets);
      expect(sunrise < zoo && zoo < past, isTrue);
      expect(tester.getTopLeft(find.text('Book swap')).dy, greaterThan(past));
    });
  }

  for (final (width, beside) in [
    (390.0, false),
    (744.0, false),
    (1024.0, true),
    (1440.0, true),
  ]) {
    testWidgets('${width.toInt()}: their next plan is '
        '${beside ? 'beside' : 'above'} the posts, once', (tester) async {
      await open(tester, width: width);
      expect(find.text(kHostingNextTitle), findsOneWidget);
      expect(find.byType(PlanCard), findsOneWidget);
      final card = tester.getRect(find.byType(PlanCard));
      final post = tester.getRect(find.text('post posts3'));
      final header = tester.getRect(find.byType(ProfileHeader));
      if (beside) {
        expect(card.left, greaterThan(header.right));
      } else {
        expect(card.top, greaterThan(header.bottom));
        expect(card.bottom, lessThan(post.top));
      }

      await tester.tap(find.text('Sunrise walk'));
      await tester.pumpAndSettle();
      expect(rig.uri.path, '/plans/0000000000000000001');
    });
  }

  testWidgets('the count opens the tab', (tester) async {
    await open(tester);
    await tester.tap(heroStat('hosted'));
    await tester.pumpAndSettle();
    expect(find.text('Past plans'), findsOneWidget);
  });

  testWidgets('back from a plan, the plans are read again', (tester) async {
    await open(tester);
    await tester.tap(find.text('Sunrise walk'));
    await tester.pumpAndSettle();
    rig.plans = [plan(2, 'Zoo day', days: 3)];
    rig.router.pop();
    await tester.pumpAndSettle();
    expect(find.text('Sunrise walk'), findsNothing);
    expect(find.text('Zoo day'), findsOneWidget);
  });

  testWidgets('your own profile: no card above your posts; the empty tab '
      'offers New plan', (tester) async {
    await open(tester, handle: kRigOwnHandle);
    expect(find.byType(PlanCard), findsNothing);

    rig
      ..plans = const []
      ..pastPlans = const [];
    await open(tester, handle: kRigOwnHandle);
    await tester.tap(tab('Plans'));
    await tester.pumpAndSettle();
    expect(find.text("You haven't hosted a plan yet"), findsOneWidget);
    await tester.tap(find.widgetWithText(AppPillButton, 'New plan'));
    await tester.pumpAndSettle();
    expect(rig.uri.path, '/plans/new');
  });

  testWidgets('someone who hosted none: the tab says so, with no button', (
    tester,
  ) async {
    rig
      ..plans = const []
      ..pastPlans = const [];
    await open(tester);
    await tester.tap(tab('Plans'));
    await tester.pumpAndSettle();
    expect(find.text("@kaif hasn't hosted a plan yet"), findsOneWidget);
    expect(find.widgetWithText(AppPillButton, 'New plan'), findsNothing);
  });

  testWidgets('a failed read leaves the profile alone; the tab has Retry', (
    tester,
  ) async {
    rig.plansError = const NetworkException('offline');
    await open(tester);
    expect(find.byType(PlanCard), findsNothing);
    expect(find.text('post posts3'), findsOneWidget);
    await tester.tap(tab('Plans'));
    await tester.pumpAndSettle();
    rig.plansError = null;
    await tester.tap(find.widgetWithText(AppPillButton, 'Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Sunrise walk'), findsOneWidget);
    expect(find.text('Book swap'), findsOneWidget);
  });

  testWidgets('blocked, or plans off: no tab and no request', (tester) async {
    await open(tester, flags: kProfileTabletFlags);
    expect(tab('Plans'), findsNothing);
    rig.blocking = true;
    await open(tester);
    expect(tab('Plans'), findsNothing);
    expect(rig.count('hosted:'), 0);
  });

  testWidgets('large text on a narrow phone: nothing overflows', (
    tester,
  ) async {
    await open(tester, width: 320, textScale: 2);
    await tester.drag(find.byType(NestedScrollView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.tap(tab('Plans'));
    await tester.pumpAndSettle();
    expectNoOverflow(tester);
  });
}
