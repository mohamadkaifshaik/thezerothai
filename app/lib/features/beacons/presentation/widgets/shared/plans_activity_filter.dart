import 'package:material_ui/material_ui.dart';

import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../domain/beacon_labels.dart';

/// The key of the Plans list's activity chip row.
const kPlansActivityFilterKey = ValueKey('plans-activity-filter');

/// The spoken name of the chip row.
const kPlansActivityFilterLabel = 'Filter plans by activity';

/// The chips of the row, in the designs' order: "All" (UNSPECIFIED: no
/// filter), then each activity a plan can have, "Others" last. "Others"
/// asks the server for `other` only: a plan with no activity (an older one)
/// is not in it.
const kPlanActivityFilters = <pb.BeaconActivity>[
  pb.BeaconActivity.BEACON_ACTIVITY_UNSPECIFIED,
  pb.BeaconActivity.BEACON_ACTIVITY_COFFEE,
  pb.BeaconActivity.BEACON_ACTIVITY_MEAL,
  pb.BeaconActivity.BEACON_ACTIVITY_STUDY,
  pb.BeaconActivity.BEACON_ACTIVITY_SPORTS,
  pb.BeaconActivity.BEACON_ACTIVITY_WALK,
  pb.BeaconActivity.BEACON_ACTIVITY_SHOPPING,
  pb.BeaconActivity.BEACON_ACTIVITY_OTHER,
];

/// A chip's label: "All", "Others" (the plans of no listed activity), or the
/// activity's own label.
String planActivityFilterLabel(pb.BeaconActivity a) => switch (a) {
  pb.BeaconActivity.BEACON_ACTIVITY_UNSPECIFIED => 'All',
  pb.BeaconActivity.BEACON_ACTIVITY_OTHER => 'Others',
  _ => activityLabel(a),
};

/// F29: the Plans list's activity chips (the designs' `.pill` chips). Each
/// chip is the shared [AppFilterPill] in an [AppFilterPillRow].
class PlansActivityFilter extends StatelessWidget {
  const PlansActivityFilter({
    super.key,
    required this.selected,
    required this.onSelected,
    this.phone = false,
  });

  final pb.BeaconActivity selected;
  final ValueChanged<pb.BeaconActivity> onSelected;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    return AppFilterPillRow(
      groupKey: kPlansActivityFilterKey,
      label: kPlansActivityFilterLabel,
      pills: [
        for (final a in kPlanActivityFilters)
          AppFilterPill(
            label: planActivityFilterLabel(a),
            selected: a == selected,
            onPressed: () => onSelected(a),
          ),
      ],
    );
  }
}
