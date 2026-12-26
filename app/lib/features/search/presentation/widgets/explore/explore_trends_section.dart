import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/feature_flags/feature_flags.dart';
import '../../../../../core/router/app_router.dart';
import '../../../../../core/theme/app_theme.dart';
import '../../../data/search_repository.dart' show Trend;
import '../../../domain/search_feature_flags.dart';
import '../../../domain/search_routes.dart';
import '../../bloc/trends_cubit.dart';
import '../../bloc/trends_state.dart';
import 'explore_phone_type.dart';
import '../trends/trend_row.dart';
import '../trends/trends_loader.dart';
import '../trends/trends_status_views.dart';

/// Rows the Trending page lists, at most: the one `GetTrends` asks for 30.
const kExploreTrendsMaxRows = kTrendsFetchLimit;

/// What the trends are called, on the page and in every card that opens it.
const kTrendsTitle = 'Talked about today';

/// Rows of the preview on For you.
const kExploreForYouTrendRows = 3;

/// For you's preview: the top [kExploreForYouTrendRows] hashtags under
/// [kTrendsTitle], whose "See all" pushes the whole list
/// ([AppRouter.exploreTrendingPath]) when that page is open to the caller
/// (`search` and `trends`, the route's own gate). Mount with
/// `trends` enabled and a [TrendsCubit] in scope.
class ExploreTrendsSection extends StatelessWidget {
  const ExploreTrendsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final trendingPageOpen =
        isFeatureEnabled(context, kFeatureSearch) &&
        isFeatureEnabled(context, kFeatureTrends);
    return TrendsLoader(
      child: BlocBuilder<TrendsCubit, TrendsState>(
        builder: (context, state) {
          final trends = state.trends;
          Widget? body;
          switch (state.status) {
            case TrendsStatus.unavailable:
              return const SliverToBoxAdapter(child: SizedBox.shrink());
            case TrendsStatus.initial:
            case TrendsStatus.loading:
              if (trends.isEmpty) body = const TrendsSkeleton(rows: 3);
            case TrendsStatus.failed:
              if (trends.isEmpty) {
                body = TrendsErrorNotice(
                  error: state.error,
                  onRetry: () =>
                      context.read<TrendsCubit>().ensureLoaded(force: true),
                );
              }
            case TrendsStatus.ready:
              // With a Latest row to show, an empty Popular list is not an empty state.
              if (trends.isEmpty && state.latest == null) {
                final theme = Theme.of(context);
                final colors = theme.colorScheme;
                body = Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.xs,
                    AppSpacing.md,
                    AppSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      DzIcon(
                        DzIcons.studio,
                        size: AppIconSize.md,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          'Nothing is trending yet',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              }
          }
          final shown = trends.take(kExploreForYouTrendRows).toList();
          final latest = state.latest;
          final showSeeAll =
              trendingPageOpen && (trends.isNotEmpty || latest != null);
          return SliverMainAxisGroup(
            slivers: [
              SliverToBoxAdapter(
                child: ExplorePhoneHeading(
                  kTrendsTitle,
                  onSeeAll: showSeeAll
                      ? () => context.push(AppRouter.exploreTrendingPath)
                      : null,
                ),
              ),
              SliverToBoxAdapter(child: ExploreTrendsNote(state: state)),
              if (body != null)
                SliverToBoxAdapter(child: body)
              else
                SliverList.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) =>
                      exploreTrendRow(context, shown[i]),
                ),
              if (body == null && latest != null && shown.isEmpty)
                SliverToBoxAdapter(child: exploreTrendRow(context, latest)),
            ],
          );
        },
      ),
    );
  }
}

/// A trend's row on Explore, with its change and faces. The results are
/// pushed, so Back returns to the page the row was on.
Widget exploreTrendRow(BuildContext context, Trend trend) => TrendRow(
  key: ValueKey(trend.tag),
  trend: trend,
  detailed: true,
  onTap: () => context.push(searchResultsLocation('#${trend.tag}')),
);

/// The honest one-liner under the Trending title: "Couldn't refresh" while a
/// failed call keeps the last list on screen, or "more than a day old" when the
/// daily sweep missed a run. Nothing otherwise.
class ExploreTrendsNote extends StatelessWidget {
  const ExploreTrendsNote({super.key, required this.state, this.now});

  final TrendsState state;
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    if (state.trends.isEmpty) return const SizedBox.shrink();
    final note = state.status == TrendsStatus.failed
        ? "Couldn't refresh. Showing the last list."
        : trendsAreStale(state.computedAt, (now ?? DateTime.now)())
        ? 'This list is more than a day old.'
        : null;
    if (note == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        0,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      child: Text(
        note,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
