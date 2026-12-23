import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/beacons/presentation/widgets/detail/plan_overview.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/rigs/plans_tablet_rig.dart';
import '../../../../support/helpers/geometry.dart';

/// The plan page: one reading column, at most 680 and centred in its pane,
/// with the next step under it; from 760 on, the step's card beside it.
void main() {
  final facts = find.byKey(const ValueKey('plan-facts'));
  final step = find.byKey(const ValueKey('plan-next-step'));
  Future<void> done(WidgetTester tester) => tester.pumpWidget(const SizedBox());

  for (final (width, rtl, beside) in [
    (600.0, false, false),
    (839.0, false, false),
    (840.0, false, true),
    (1024.0, false, true),
    (1199.0, false, true),
    (1199.0, true, true),
  ]) {
    testWidgets('${width.toInt()}${rtl ? ' RTL' : ''}: '
        '${beside ? 'the card beside' : 'one column, centred'}', (
      tester,
    ) async {
      final rig = PlansTabletRig();
      rig.server.public.first.viewer = pb.ViewerState(canRequest: true);
      await rig.pump(
        tester,
        location: AppRouter.planPath(kBeaconIdA),
        width: width,
        textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      );
      final pane = Rect.fromLTWH(
        rtl ? 0 : AppSize.railCompact,
        0,
        width - AppSize.railCompact,
        900,
      );
      final plan = tester.getRect(facts);
      if (beside) {
        final both = plan.expandToInclude(tester.getRect(step));
        expect(both.left, pane.left + 20);
        expect(both.right, pane.right - 20);
        expect(tester.getSize(step).width, 340);
      } else {
        expect(
          plan.width + 40,
          pane.width < AppSize.readableMax ? pane.width : AppSize.readableMax,
        );
        expect(plan.center.dx, moreOrLessEquals(pane.center.dx));
        expect(tester.getSize(step).width, pane.width);
      }
      expectNoOverflow(tester);
      await done(tester);
    });
  }

  testWidgets('text scale 2.0 at 839: nothing overflows', (tester) async {
    final rig = PlansTabletRig();
    await rig.pump(
      tester,
      location: AppRouter.planPath(kBeaconIdA),
      width: 839,
      textScale: 2,
    );
    expectNoOverflow(tester);
    expect(tester.getSize(facts).width, AppSize.readableMax - 40);
    await done(tester);
  });

  testWidgets('1440: the pages\' wide column', (tester) async {
    final rig = PlansTabletRig();
    await rig.pump(
      tester,
      location: AppRouter.planPath(kBeaconIdA),
      width: 1440,
    );
    expect(tester.getSize(find.byType(PlanCover)).width, AppSize.widePage);
    await done(tester);
  });
}
