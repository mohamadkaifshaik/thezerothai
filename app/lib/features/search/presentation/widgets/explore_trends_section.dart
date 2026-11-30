import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/app_empty_view.dart';
import '../../data/search_repository.dart' show Trend;
import '../../domain/search_routes.dart';
import '../bloc/trends_cubit.dart';
import '../bloc/trends_state.dart';
import 'explore_section_header.dart';
import 'explore_phone_type.dart';
import 'trend_row.dart';
import 'trends_loader.dart';
import 'trends_status_views.dart';

/// Rows the Trending page lists, at most: the one `GetTrends` asks for 30.
const kExploreTrendsMaxRows = kTrendsFetchLimit;

/// Rows of the "Popular" list on Explore: the top five.
const kExplorePopularRows = 5;

/// Ranked hashtags on Explore, including the compact phone For you preview.
/// Mount with `trends` enabled and a [TrendsCubit] in scope.
class ExploreTrendsSection extends StatelessWidget {
  const ExploreTrendsSection({
    super.key,
    this.showTitle = true,
    this.forYou = false,
  });

  /// False under a "Trending" tab (the tab names it; no second heading).
  final bool showTitle;
  final bool forYou;

  @override
  Widget build(BuildContext context) {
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
                body = const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.xl),
                  child: AppEmptyView(
                    icon: Icons.trending_up,
                    title: 'Nothing is trending yet',
                    subtitle:
                        'Popular hashtags show up here once enough '
                        'people use them.',
                  ),
                );
              }
          }
          final shown = trends.take(forYou ? 4 : kExplorePopularRows).toList();
          final latest = state.latest;
          return SliverMainAxisGroup(
            slivers: [
              if (forYou)
                const SliverToBoxAdapter(child: ExplorePhoneHeading('Trending'))
              else
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(
                      top: AppExplorePeopleLayout.sectionGap,
                    ),
                    child: ExploreSectionHeader(
                      title: 'Popular',
                      showTitle: showTitle,
                      onSeeAll: () =>
                          context.push(AppRouter.exploreTrendingPath),
                    ),
                  ),
                ),
              SliverToBoxAdapter(child: ExploreTrendsNote(state: state)),
              if (body != null)
                SliverToBoxAdapter(child: body)
              else
                SliverList.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) => forYou
                      ? _ForYouTrendRow(trend: shown[i])
                      : exploreTrendRow(
                          context,
                          shown[i],
                          last: i == shown.length - 1,
                        ),
                ),
              if (body == null && latest != null && (!forYou || shown.isEmpty))
                SliverToBoxAdapter(
                  child: exploreLatestRow(
                    context,
                    latest,
                    kicker: shown.isEmpty ? 'Just posted' : 'Latest',
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _ForYouTrendRow extends StatelessWidget {
  const _ForYouTrendRow({required this.trend});

  final Trend trend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final count = trend.postCount.toInt();
    final posts = count == 1
        ? '1 post'
        : '${NumberFormat.decimalPattern().format(count)} posts';
    final tag = '#${trend.tag}';
    void open() => _openTag(context, trend.tag, inExplore: false);
    return Semantics(
      button: true,
      label: 'Trending number ${trend.rank}, $tag, $posts',
      onTap: open,
      excludeSemantics: true,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '${trend.rank}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: explorePhoneText(
                    15,
                    18,
                    weight: FontWeight.w800,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tag,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: explorePhoneText(
                        16,
                        19,
                        weight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                    Text(
                      posts,
                      style: explorePhoneText(
                        13,
                        17,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              DzIcon(
                DzIcons.chevronRight,
                size: 18,
                strokeWidth: 2.2,
                color: theme.brightness == Brightness.light
                    ? AppPalette.welcomePlanSlate
                    : colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One ranked trend row that opens the tag's results (Explore's section and
/// the Trending page share it).
///
/// With [inExplore] (the Trending tab has Posts or Media sections) the row
/// opens the hashtag in that tab (`/explore?tag=`) instead of the results.
Widget exploreTrendRow(
  BuildContext context,
  Trend trend, {
  bool last = false,
  bool inExplore = false,
}) => TrendRow(
  key: ValueKey(trend.tag),
  trend: trend,
  ranked: true,
  last: last,
  onTap: () => _openTag(context, trend.tag, inExplore: inExplore),
);

void _openTag(BuildContext context, String tag, {required bool inExplore}) =>
    inExplore
    ? context.go(
        exploreTagLocation(tag),
        extra: DateTime.now().microsecondsSinceEpoch,
      )
    : context.push(searchResultsLocation('#$tag'));

/// The newest hashtag row ("Latest", or "Just posted" when Popular is empty). It opens the tag's
/// results like any other row.
Widget exploreLatestRow(
  BuildContext context,
  Trend latest, {
  required String kicker,
  bool inExplore = false,
}) => TrendRow(
  key: ValueKey('latest-${latest.tag}'),
  trend: latest,
  ranked: true,
  last: true,
  kicker: kicker,
  onTap: () => _openTag(context, latest.tag, inExplore: inExplore),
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
