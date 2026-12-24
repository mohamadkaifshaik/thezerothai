import 'package:material_ui/material_ui.dart';

import '../../../../gen/dzeroth/beacons/v1/beacons.pbenum.dart';
import '../../../beacons/presentation/widgets/cards/plan_line.dart';
import '../../../beacons/presentation/widgets/cards/plan_seats.dart';
import '../../../beacons/presentation/widgets/cards/plan_view_builder.dart';

/// Under a group's name: when and where its plan is, and the seats, one tap
/// from the plan. Nothing once the plan is over.
class GroupPlanStrip extends StatelessWidget {
  const GroupPlanStrip({super.key, required this.beaconId});

  final String beaconId;

  @override
  Widget build(BuildContext context) => PlanViewBuilder(
    beaconId: beaconId,
    builder: (context, plan, {required loading}) {
      if (plan == null ||
          plan.beacon.status == BeaconStatus.BEACON_STATUS_ENDED) {
        return const SizedBox.shrink();
      }
      final cancelled =
          plan.beacon.status == BeaconStatus.BEACON_STATUS_CANCELLED;
      return DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
        child: PlanLine(
          view: plan,
          note: cancelled || plan.beacon.venue.isEmpty
              ? null
              : plan.beacon.venue,
          trailing: cancelled ? null : PlanSeats(view: plan, size: 22),
          onTap: () => openPlan(context, beaconId),
        ),
      );
    },
  );
}
