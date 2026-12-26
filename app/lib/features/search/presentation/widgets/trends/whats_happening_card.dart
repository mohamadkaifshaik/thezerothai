import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/router/app_router.dart';
import '../../../../../core/feature_flags/feature_flags.dart';
import '../../../../../core/widgets/shell/context_pane.dart';
import '../../../domain/search_feature_flags.dart';
import '../../bloc/trends_cubit.dart';
import '../../bloc/trends_state.dart';
import '../../../domain/search_routes.dart';
import '../explore/explore_trends_section.dart';
import 'trend_row.dart';
import 'trends_loader.dart';
import 'trends_status_views.dart';

/// The side column's "Talked about today" card: the top [rows] trends and
/// "See all" to the whole list. Reads the
/// shared [TrendsCubit], so it never adds a call of its own.
///
/// Renders nothing unless `search` and `trends` are both on; nothing too while
/// loading, empty or unavailable. A failure with nothing to show says so once,
/// with Retry. Needs [TrendsCubit] in scope (only once the flag check passes).
class WhatsHappeningCard extends StatelessWidget {
  const WhatsHappeningCard({
    super.key,
    required this.rows,
    this.leading = false,
  });

  final int rows;

  /// Beside Explore: the rows as large as on its phone page.
  final bool leading;

  double get _gap => leading ? TrendRow.leadingGap : TrendRow.besideGap;

  @override
  Widget build(BuildContext context) {
    if (!isFeatureEnabled(context, kFeatureSearch) ||
        !isFeatureEnabled(context, kFeatureTrends)) {
      return const SizedBox.shrink();
    }
    return TrendsLoader(
      child: BlocBuilder<TrendsCubit, TrendsState>(
        builder: (context, state) {
          final trends = state.trends;
          if (trends.isEmpty) {
            if (state.status != TrendsStatus.failed) {
              return const SizedBox.shrink();
            }
            return _frame(
              context,
              TrendsErrorNotice(
                error: state.error,
                onRetry: () =>
                    context.read<TrendsCubit>().ensureLoaded(force: true),
              ),
            );
          }
          return _frame(
            context,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final trend in trends.take(rows))
                  TrendRow(
                    key: ValueKey(trend.tag),
                    trend: trend,
                    beside: !leading,
                    gap: _gap,
                    onTap: () =>
                        context.push(searchResultsLocation('#${trend.tag}')),
                  ),
              ],
            ),
            rows: _gap,
          );
        },
      ),
    );
  }

  Widget _frame(BuildContext context, Widget body, {double? rows}) =>
      ContextPaneCard(
        title: kTrendsTitle,
        rows: rows,
        actionLabel: 'See all',
        onAction: () => context.push(AppRouter.exploreTrendingPath),
        child: body,
      );
}
