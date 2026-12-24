import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/feature_flags/feature_flags.dart';
import '../../../../../core/network/app_exception.dart';
import '../../../../../core/router/app_router.dart';
import '../../../../../core/widgets/states/app_error_view.dart';
import '../../../../../core/widgets/scroll/scroll_prefetch_listener.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../../shared/widgets/primitives/display/app_chip.dart';
import '../../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../../beacons/data/beacons_repository.dart';
import '../../../../beacons/presentation/bloc/beacons_cubit.dart';
import '../../../../beacons/presentation/bloc/beacons_state.dart';
import '../../../../beacons/presentation/bloc/nearby_plans_cubit.dart';
import '../../../../beacons/presentation/widgets/cards/beacon_row.dart';
import '../../../../graph/data/graph_repository.dart';
import '../../../../location/domain/location_feature_flag.dart';
import '../explore/explore_nearby_section.dart';

/// The plans of [views] that say [query] in their title, details, venue or
/// area. The server has no search of plans: the lists the viewer may see are
/// read page by page and matched here.
List<pb.BeaconView> matchingPlans(Iterable<pb.BeaconView> views, String query) {
  final needle = query.toLowerCase();
  if (needle.isEmpty) return const [];
  return [
    for (final v in views)
      if ([
        v.beacon.title,
        v.beacon.details,
        v.beacon.venue,
        v.beacon.area.name,
      ].any((value) => value.toLowerCase().contains(needle)))
        v,
  ];
}

/// The Plans tab: the public plans that match, or those in the viewer's area.
class PlanSearchResults extends StatefulWidget {
  const PlanSearchResults({
    super.key,
    required this.query,
    required this.plans,
  });

  final String query;

  /// The public plans, shared with Top.
  final BeaconsCubit plans;

  @override
  State<PlanSearchResults> createState() => _PlanSearchResultsState();
}

class _PlanSearchResultsState extends State<PlanSearchResults> {
  bool nearby = false;
  @override
  Widget build(BuildContext context) {
    final location = isFeatureEnabled(context, kFeatureLocation);
    final repository = context.read<BeaconsRepository>();
    final graph = context.read<GraphRepository?>();
    final changes = graph == null ? null : relationshipChangesOf(graph);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (location)
          AppFilterPillRow(
            label: 'Filter plans',
            pills: [
              AppFilterPill(
                label: 'In your area',
                selected: nearby,
                onPressed: () => setState(() => nearby = !nearby),
              ),
            ],
          ),
        Expanded(
          child: nearby && location
              ? BlocProvider(
                  create: (_) => NearbyPlansCubit(
                    repository: repository,
                    relationshipChanges: changes,
                  )..load(),
                  child: BlocBuilder<NearbyPlansCubit, NearbyPlansState>(
                    builder: (context, state) {
                      final cubit = context.read<NearbyPlansCubit>();
                      if (state.load == NearbyLoad.noArea) {
                        return Center(
                          child: AppPillButton(
                            label: 'Choose your area',
                            variant: AppButtonVariant.text,
                            onPressed: () =>
                                ExploreNearbySection.chooseArea(context, cubit),
                          ),
                        );
                      }
                      if (state.load == NearbyLoad.disabled) {
                        return const AppEmptyView(
                          title: 'Nearby plans are unavailable',
                        );
                      }
                      return results(
                        state.items.map((e) => e.view),
                        loading: state.load == NearbyLoad.loading,
                        error: state.error,
                        hasMore: state.hasMore,
                        loadingMore: state.loadingMore,
                        more: cubit.loadMore,
                        retry: state.items.isEmpty
                            ? cubit.load
                            : cubit.loadMore,
                      );
                    },
                  ),
                )
              : BlocBuilder<BeaconsCubit, BeaconsState>(
                  bloc: widget.plans,
                  builder: (context, state) => results(
                    state.views,
                    loading: state.status == BeaconsLoad.loading,
                    error: state.error,
                    hasMore: state.hasMore,
                    loadingMore: state.loadingMore,
                    more: widget.plans.loadMore,
                    retry: state.views.isEmpty
                        ? widget.plans.load
                        : widget.plans.loadMore,
                  ),
                ),
        ),
      ],
    );
  }

  Widget results(
    Iterable<pb.BeaconView> views, {
    required bool loading,
    required AppException? error,
    required bool hasMore,
    required bool loadingMore,
    required VoidCallback more,
    required VoidCallback retry,
  }) {
    if (loading) return const AppLoadingView(label: 'Loading plans');
    final matches = matchingPlans(views, widget.query);
    return ScrollPrefetchListener(
      enabled: hasMore && !loadingMore && error == null,
      onPrefetch: more,
      child: ListView.builder(
        // The cards bring their side margin.
        padding: const EdgeInsets.symmetric(vertical: 10),
        itemCount: matches.length + 1,
        itemBuilder: (context, index) {
          if (index < matches.length) {
            final view = matches[index];
            return BeaconRow(
              view: view,
              onTap: () =>
                  context.push(AppRouter.planPath(view.beacon.beaconId)),
            );
          }
          if (error != null) return AppErrorView(error: error, onRetry: retry);
          if (hasMore) {
            return AppPillButton(
              label: loadingMore ? 'Loading' : 'Search more plans',
              variant: AppButtonVariant.text,
              onPressed: loadingMore ? null : more,
            );
          }
          return matches.isEmpty
              ? const AppEmptyView(title: 'No matching plans')
              : const SizedBox.shrink();
        },
      ),
    );
  }
}
