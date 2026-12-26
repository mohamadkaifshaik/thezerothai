import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../shared/format/calendar_day.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import 'bloc/trends_cubit.dart';
import 'bloc/trends_state.dart';
import 'widgets/explore/explore_trends_section.dart';
import 'widgets/trends/just_posted.dart';
import 'widgets/trends/trends_loader.dart';
import 'widgets/trends/trends_status_views.dart';

/// `/explore/trending`: the whole list (up to [kExploreTrendsMaxRows]) behind
/// every "Talked about today", with when it was made, and under it the newest
/// post with a hashtag. Reads the shared [TrendsCubit]; the post is one call.
/// Loading, failed (with Retry) and empty states. A row pushes the hashtag's search results, so Back
/// returns here. The route needs `search` and `trends`.
class ExploreTrendingScreen extends StatelessWidget {
  const ExploreTrendingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: AppMainColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              BlocSelector<TrendsCubit, TrendsState, DateTime?>(
                selector: (state) => state.computedAt,
                builder: (context, at) => AppBackHeader(
                  title: kTrendsTitle,
                  subtitle: at == null ? null : _updated(at, DateTime.now()),
                  onBack: () => context.canPop()
                      ? context.pop()
                      : context.go(AppRouter.explorePath),
                ),
              ),
              Expanded(
                child: TrendsLoader(
                  child: BlocBuilder<TrendsCubit, TrendsState>(builder: _body),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// "Updated 9:00 AM", "Updated yesterday, 9:00 AM", "Updated Dec 4".
  static String _updated(DateTime time, DateTime now) {
    final at = time.toLocal();
    final today = now.toLocal();
    final days = DateTime.utc(
      today.year,
      today.month,
      today.day,
    ).difference(DateTime.utc(at.year, at.month, at.day)).inDays;
    final clock = DateFormat.jm().format(at);
    return switch (days) {
      0 => 'Updated $clock',
      1 => 'Updated yesterday, $clock',
      _ => 'Updated ${formatDayNear(at, now)}',
    };
  }

  Widget _body(BuildContext context, TrendsState state) {
    // Pull to refresh asks the shared cubit again, past its 5 minute reuse window.
    Future<void> refresh() =>
        context.read<TrendsCubit>().ensureLoaded(force: true);
    final trends = state.trends.take(kExploreTrendsMaxRows).toList();
    final latest = state.latest;
    final empty = trends.isEmpty && latest == null;
    if (empty) {
      switch (state.status) {
        case TrendsStatus.initial:
        case TrendsStatus.loading:
          return const SingleChildScrollView(
            primary: false,
            child: TrendsSkeleton(rows: 8),
          );
        case TrendsStatus.failed:
          return RefreshIndicator(
            onRefresh: refresh,
            child: SingleChildScrollView(
              primary: false,
              physics: const AlwaysScrollableScrollPhysics(),
              child: TrendsErrorNotice(
                error: state.error,
                onRetry: () =>
                    context.read<TrendsCubit>().ensureLoaded(force: true),
              ),
            ),
          );
        case TrendsStatus.unavailable:
        case TrendsStatus.ready:
          break;
      }
    }
    return RefreshIndicator(
      onRefresh: refresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (empty)
            const SliverToBoxAdapter(
              child: AppEmptyView(
                icon: DzIcons.studio,
                title: 'Nothing is trending yet',
                subtitle:
                    'Hashtags show up here as people use them. '
                    'The newest one is always shown.',
              ),
            )
          else ...[
            // How old the list is stands in the header.
            SliverPadding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              sliver: SliverToBoxAdapter(
                child: state.status == TrendsStatus.failed
                    ? ExploreTrendsNote(state: state)
                    : null,
              ),
            ),
            SliverList.builder(
              itemCount: trends.length,
              itemBuilder: (context, i) => exploreTrendRow(context, trends[i]),
            ),
            if (latest != null)
              SliverToBoxAdapter(
                child: JustPosted(key: ValueKey(latest.tag), latest: latest),
              ),
          ],
          const ShellBottomInsetSliver(),
        ],
      ),
    );
  }
}
