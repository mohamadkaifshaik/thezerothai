import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/router/app_router.dart';
import '../../../../beacons/presentation/bloc/beacons_cubit.dart';
import '../../../../beacons/presentation/bloc/beacons_state.dart';
import '../../../../beacons/presentation/widgets/cards/beacon_row.dart';
import '../explore/explore_phone_type.dart';
import 'plan_search_results.dart' show matchingPlans;

/// Plans Top shows, at most.
const kSearchTopPlans = 2;

/// Top's first section: the soonest plans that match, and the way to them
/// all. Nothing while they load, when none match or when the call failed: the
/// rest is never held up, and the Plans tab says why.
class SearchTopPlans extends StatelessWidget {
  const SearchTopPlans({
    super.key,
    required this.plans,
    required this.query,
    required this.onSeeAll,
  });

  final BeaconsCubit plans;
  final String query;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<BeaconsCubit, BeaconsState>(
      bloc: plans,
      builder: (context, state) {
        final matches = matchingPlans(state.views, query);
        if (matches.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ExplorePhoneHeading('Plans', onSeeAll: onSeeAll),
            for (final view in matches.take(kSearchTopPlans))
              BeaconRow(
                key: ValueKey(view.beacon.beaconId),
                view: view,
                onTap: () =>
                    context.push(AppRouter.planPath(view.beacon.beaconId)),
              ),
          ],
        );
      },
    );
  }
}
