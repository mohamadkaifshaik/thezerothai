import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/fixtures/beacons_fixtures.dart';
import '../../../../support/rigs/plans_tablet_rig.dart';

/// "Your next plans" stands beside other pages for hours: what the viewer
/// does on a plan's page is read again there.
void main() {
  late PlansTabletRig rig;

  Future<int> open(WidgetTester tester, pb.ViewerState viewer) async {
    rig = PlansTabletRig();
    rig.server.public[0].viewer = viewer;
    await rig.pump(tester, location: AppRouter.planPath(kBeaconIdA));
    await rig.session!.yourPlans.ensureLoaded();
    await tester.pumpAndSettle();
    return rig.count('mine');
  }

  Finder button(String label) => find.widgetWithText(AppPillButton, label);

  testWidgets('leaving a plan reads the next plans again', (tester) async {
    final before = await open(
      tester,
      pb.ViewerState(
        participantState: pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED,
        canLeave: true,
      ),
    );
    await tester.ensureVisible(button('Leave plan'));
    await tester.tap(button('Leave plan'));
    await tester.pumpAndSettle();
    await tester.tap(button('Leave'));
    await tester.pumpAndSettle();
    expect(rig.server.calls, contains('leave'));
    expect(rig.count('mine'), before + 1);
  });

  testWidgets('a write that was refused reads nothing again', (tester) async {
    final before = await open(
      tester,
      pb.ViewerState(
        participantState: pb.ParticipantState.PARTICIPANT_STATE_ACCEPTED,
        canLeave: true,
      ),
    );
    await tester.ensureVisible(button('Leave plan'));
    await tester.tap(button('Leave plan'));
    await tester.pumpAndSettle();
    rig.server.refusals.add(const NetworkException('offline'));
    await tester.tap(button('Leave'));
    await tester.pumpAndSettle();
    expect(rig.count('mine'), before);
  });
}
