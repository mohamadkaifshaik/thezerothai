import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/router/app_router.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../../../beacons/presentation/beacons_error_messages.dart';
import '../../../../beacons/presentation/bloc/nearby_plans_cubit.dart';
import '../../../../beacons/presentation/widgets/cards/small_plan_card.dart';
import '../../../../beacons/presentation/widgets/shared/refresh_on_resume.dart';
import 'explore_nearby_section.dart';
import 'explore_phone_type.dart';

/// Plans For you shows, at most.
const kExploreForYouPlans = 8;

/// "Plans near AREA".
String explorePlansTitle(String? area) =>
    area == null ? 'Plans near you' : 'Plans near $area';

/// The first section of For you: the next plans near the viewer in a row that
/// scrolls sideways, as a sliver. "See all" opens Plans. Without an area it
/// asks for one; a failure offers another try.
class ExplorePlansSection extends StatelessWidget {
  const ExplorePlansSection({super.key, required this.cubit});

  final NearbyPlansCubit cubit;

  @override
  Widget build(BuildContext context) {
    return RefreshOnResume(
      onRefresh: () {
        if (!cubit.isClosed) unawaited(cubit.load());
      },
      child: BlocBuilder<NearbyPlansCubit, NearbyPlansState>(
        bloc: cubit,
        builder: (context, state) {
          if (state.load == NearbyLoad.disabled) {
            return const SliverToBoxAdapter(child: SizedBox.shrink());
          }
          return SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ExplorePhoneHeading(
                  explorePlansTitle(state.area?.name),
                  onSeeAll: state.load == NearbyLoad.ready
                      ? () => context.push(AppRouter.plansPath)
                      : null,
                ),
                const SizedBox(height: 6),
                _body(context, state),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _body(BuildContext context, NearbyPlansState state) {
    switch (state.load) {
      case NearbyLoad.loading:
      case NearbyLoad.disabled:
        return const _Loading();
      case NearbyLoad.noArea:
        return _Note(
          kNearbyPromptBody,
          action: kNearbyChooseArea,
          onAction: () =>
              unawaited(ExploreNearbySection.chooseArea(context, cubit)),
        );
      case NearbyLoad.error:
        return _Note(
          beaconsErrorMessage(state.error!),
          action: 'Try again',
          onAction: () => unawaited(cubit.load()),
        );
      case NearbyLoad.ready:
        break;
    }
    if (state.items.isEmpty) {
      return _Note(nearbyEmptyTitle(state.area?.name ?? 'you'));
    }
    return SingleChildScrollView(
      key: const PageStorageKey('explore-plans'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      // Every card is as tall as the one with the longest title.
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            for (final item in state.items.take(kExploreForYouPlans))
              SmallPlanCard(
                key: ValueKey(item.view.beacon.beaconId),
                view: item.view,
                onTap: () =>
                    context.push(AppRouter.planPath(item.view.beacon.beaconId)),
              ),
          ],
        ),
      ),
    );
  }
}

/// One line in place of the plans, with what helps.
class _Note extends StatelessWidget {
  const _Note(this.text, {this.action, this.onAction});

  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (action case final label?) ...[
            const SizedBox(height: AppSpacing.sm),
            AppPillButton(
              label: label,
              variant: AppButtonVariant.outline,
              onPressed: onAction,
            ),
          ],
        ],
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => AppSkeletonScope(
    semanticsLabel: 'Loading plans',
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      child: Row(
        spacing: 12,
        children: [
          for (var i = 0; i < 3; i++)
            const SizedBox(
              width: SmallPlanCard.defaultWidth,
              height: 170,
              child: AppSkeletonBlock(radius: AppRadius.card),
            ),
        ],
      ),
    ),
  );
}
