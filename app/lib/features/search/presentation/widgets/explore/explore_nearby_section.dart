import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../core/router/app_router.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../../../core/widgets/states/app_tap_area.dart';
import '../../../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../../../shared/format/calendar_day.dart';
import '../../../../../shared/format/scheduled_time.dart';
import '../../../../../shared/widgets/primitives/layout/app_card.dart';
import '../../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../beacons/presentation/widgets/shared/refresh_on_resume.dart';
import '../../../../beacons/presentation/beacons_error_messages.dart';
import '../../../../beacons/presentation/bloc/nearby_plans_cubit.dart';
import '../../../../beacons/presentation/widgets/cards/beacon_row.dart';
import '../../../../beacons/presentation/widgets/form/plan_form_fields.dart';
import '../../../../beacons/presentation/widgets/shared/plan_skeletons.dart';
import 'explore_phone_type.dart';

const kNearbyPromptTitle = 'See plans near you';
const kNearbyPromptBody =
    'Choose an area to see public plans in it and around it.';
const kNearbyChooseArea = 'Choose an area';
const kNearbyChangeArea = 'Change area';
const kNearbyScopeArea = 'Your area';

String _previewTime(pb.Beacon beacon) {
  final start = beacon.startAt.toDateTime().toLocal();
  final now = DateTime.now();
  final weekFromToday = DateTime(now.year, now.month, now.day + 7);
  final day = DateUtils.isSameDay(start, now)
      ? 'Today'
      : start.isAfter(now) && start.isBefore(weekFromToday)
      ? DateFormat.E().format(start)
      : formatWeekday(start);
  return '$day · ${formatScheduledClock(start)}';
}

String _spotsLeft(pb.Beacon beacon) {
  final spots = (beacon.openSpots - beacon.acceptedCount).clamp(
    0,
    beacon.openSpots,
  );
  return spots == 1 ? '1 spot left' : '$spots spots left';
}

/// "All of CITY".
String nearbyScopeCity(String city) => 'All of $city';

/// "No plans near AREA yet".
String nearbyEmptyTitle(String area) => 'No plans near $area yet';

/// The count line of the header: "14 plans" (exact, up to one page),
/// "About 120 plans" (an aggregate above that), "A few plans" (fewer than the
/// server's K-anonymity minimum) or null (none). The server's rule: an exact
/// count fits in the first page's probe, anything above it is an aggregate
/// capped at 1000.
String? nearbyCountText(pb.NearbyCount? count) {
  if (count == null) return null;
  if (count.few) return 'A few plans';
  final n = count.plans;
  if (n <= 0) return null;
  if (n == 1) return '1 plan';
  if (n <= NearbyPlansCubit.pageSize) return '$n plans';
  return n >= 1000 ? 'About 1000+ plans' : 'About $n plans';
}

/// The Nearby tab of Explore, as a sliver. [cubit] is made by the screen and
/// lives with it. Mount it only with `location` and `beacons` on.
class ExploreNearbySection extends StatelessWidget {
  const ExploreNearbySection({
    super.key,
    required this.cubit,
    this.preview = false,
  });

  final bool preview;
  final NearbyPlansCubit cubit;

  /// Opens Settings > Location and reloads Nearby on return.
  static Future<void> chooseArea(
    BuildContext context,
    NearbyPlansCubit cubit,
  ) async {
    await context.push(AppRouter.locationSettingsPath);
    if (!cubit.isClosed) unawaited(cubit.load());
  }

  @override
  Widget build(BuildContext context) {
    return RefreshOnResume(
      onRefresh: () {
        if (!cubit.isClosed) unawaited(cubit.load());
      },
      child: _sliver(context),
    );
  }

  Widget _sliver(BuildContext context) {
    return BlocBuilder<NearbyPlansCubit, NearbyPlansState>(
      bloc: cubit,
      builder: (context, state) {
        switch (state.load) {
          case NearbyLoad.loading:
            return const SliverToBoxAdapter(child: PlanCardListSkeleton());
          case NearbyLoad.disabled:
            // The screen hides the tab; nothing to draw meanwhile.
            return const SliverToBoxAdapter(child: SizedBox.shrink());
          case NearbyLoad.noArea:
            return SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: AppEmptyView(
                  icon: Icons.place_outlined,
                  title: kNearbyPromptTitle,
                  subtitle: kNearbyPromptBody,
                  action: FilledButton(
                    onPressed: () => unawaited(chooseArea(context, cubit)),
                    child: const Text(kNearbyChooseArea),
                  ),
                ),
              ),
            );
          case NearbyLoad.error:
            return SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: AppEmptyView(
                  icon: Icons.error_outline,
                  title: beaconsErrorMessage(state.error!),
                  action: TextButton(
                    onPressed: () => unawaited(cubit.load()),
                    child: const Text('Try again'),
                  ),
                ),
              ),
            );
          case NearbyLoad.ready:
            return _ready(context, state);
        }
      },
    );
  }

  Widget _ready(BuildContext context, NearbyPlansState state) {
    final area = state.area;
    if (preview) return SliverToBoxAdapter(child: _NearbyPreview(state: state));
    final empty = state.items.isEmpty && !state.hasMore;
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: _Header(cubit: cubit, state: state),
        ),
        if (empty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
              child: AppEmptyView(
                icon: Icons.event_outlined,
                title: nearbyEmptyTitle(area?.name ?? 'you'),
                // Nearby lists open and full public plans: a full plan cannot
                // be joined, so the copy promises public plans only.
                subtitle: 'Public plans in and around your area show up here.',
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: state.items.length + (state.hasMore ? 1 : 0),
            itemBuilder: (context, i) {
              if (i == state.items.length) return _LoadMore(cubit: cubit);
              final item = state.items[i];
              final id = item.view.beacon.beaconId;
              return BeaconRow(
                key: ValueKey(id),
                view: item.view,
                proximity: item.proximity,
                onTap: () => context.push(AppRouter.planPath(id)),
              );
            },
          ),
      ],
    );
  }
}

class _NearbyPreview extends StatelessWidget {
  const _NearbyPreview({required this.state});

  final NearbyPlansState state;

  @override
  Widget build(BuildContext context) {
    final count = nearbyCountText(state.count) ?? 'Plans';
    final area = state.area;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: ColoredBox(
          color: AppPalette.navy,
          child: CustomPaint(
            painter: const _NearbyRings(),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppTapAreaHost(
                    child: OverflowBar(
                      alignment: MainAxisAlignment.spaceBetween,
                      overflowAlignment: OverflowBarAlignment.start,
                      spacing: 8,
                      overflowSpacing: 8,
                      children: [
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'HAPPENING NEARBY',
                              style: explorePhoneText(
                                12,
                                15,
                                weight: FontWeight.w700,
                                color: AppPalette.mutedOnDark,
                              ).copyWith(letterSpacing: 1.5),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              area == null ? count : '$count in ${area.name}',
                              style: explorePhoneText(
                                18,
                                21,
                                weight: FontWeight.w800,
                                color: AppPalette.white,
                              ),
                            ),
                          ],
                        ),
                        AppTapArea(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              backgroundColor: AppPalette.tealElectric,
                              foregroundColor: AppPalette.navy,
                              textStyle: explorePhoneText(
                                14,
                                18,
                                weight: FontWeight.w700,
                              ),
                            ),
                            onPressed: () => context.push(AppRouter.plansPath),
                            child: const Text('See plans'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (state.items.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final (index, item)
                              in state.items.take(2).indexed) ...[
                            if (index > 0) const SizedBox(width: 8),
                            _NearbyPreviewPlan(beacon: item.view.beacon),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NearbyPreviewPlan extends StatelessWidget {
  const _NearbyPreviewPlan({required this.beacon});

  final pb.Beacon beacon;

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(AppRadius.field);
    return Material(
      color: AppPalette.welcomePlanSlate,
      borderRadius: shape,
      child: InkWell(
        borderRadius: shape,
        onTap: () => context.push(AppRouter.planPath(beacon.beaconId)),
        child: SizedBox(
          width: 214,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _previewTime(beacon),
                  style: explorePhoneText(
                    12,
                    15,
                    color: AppPalette.welcomePlanMeta,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  beacon.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: explorePhoneText(
                    14,
                    17,
                    weight: FontWeight.w700,
                    color: AppPalette.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _spotsLeft(beacon),
                  style: explorePhoneText(
                    12,
                    15,
                    weight: FontWeight.w700,
                    color: AppPalette.tealElectric,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NearbyRings extends CustomPainter {
  const _NearbyRings();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width - 40, 40);
    final stroke = Paint()..style = PaintingStyle.stroke;
    for (final (radius, opacity) in [(40.0, 0.3), (70.0, 0.18), (98.0, 0.1)]) {
      stroke.color = AppPalette.tealElectric.withValues(alpha: opacity);
      canvas.drawCircle(center, radius, stroke);
    }
  }

  @override
  bool shouldRepaint(_NearbyRings oldDelegate) => false;
}

/// The "Happening nearby" card: the area, the count line, the scope switch
/// (neighbourhoods only) and "Change area".
class _Header extends StatelessWidget {
  const _Header({required this.cubit, required this.state});

  final NearbyPlansCubit cubit;
  final NearbyPlansState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final area = state.area;
    final count = nearbyCountText(state.count);
    final gutter = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
        ? AppPlansLayout.phoneGutter
        : AppPlansLayout.wideGutter;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        gutter,
        AppSpacing.sm,
        gutter,
        AppSpacing.sm,
      ),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                area == null ? 'In your area' : 'In your area · ${area.name}',
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (count != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                count,
                key: const ValueKey('nearby-count'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (state.canSwitchScope) ...[
              const SizedBox(height: AppSpacing.smd),
              PlanChoiceChips<pb.NearbyScope>(
                values: const [
                  pb.NearbyScope.NEARBY_SCOPE_AREA,
                  pb.NearbyScope.NEARBY_SCOPE_CITY,
                ],
                selected: state.scope,
                label: (s) => s == pb.NearbyScope.NEARBY_SCOPE_CITY
                    ? nearbyScopeCity(area!.cityName)
                    : kNearbyScopeArea,
                enabled: true,
                onSelected: (s) => unawaited(cubit.setScope(s)),
              ),
            ],
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                onPressed: () =>
                    unawaited(ExploreNearbySection.chooseArea(context, cubit)),
                child: const Text(kNearbyChangeArea),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadMore extends StatelessWidget {
  const _LoadMore({required this.cubit});

  final NearbyPlansCubit cubit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocBuilder<NearbyPlansCubit, NearbyPlansState>(
      bloc: cubit,
      buildWhen: (a, b) => a.loadingMore != b.loadingMore || a.error != b.error,
      builder: (context, state) => Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          children: [
            if (state.error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: Text(
                  beaconsErrorMessage(state.error!),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            if (state.loadingMore)
              Semantics(
                label: 'Loading more plans',
                child: const SizedBox(
                  width: AppIconSize.lg,
                  height: AppIconSize.lg,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              )
            else
              TextButton(
                onPressed: () => unawaited(cubit.loadMore()),
                child: const Text('Load more'),
              ),
          ],
        ),
      ),
    );
  }
}
