import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as pb;
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../data/creator_insights_repository.dart';
import '../../domain/creator_insights_feature_flag.dart';
import '../bloc/creator_insights_cubit.dart';
import '../bloc/creator_insights_state.dart';
import 'insights_metric_tile.dart';

class InsightsPanel extends StatelessWidget {
  const InsightsPanel({super.key});

  static const title = 'Insights';
  static const emptyTitle = 'Not enough data yet';

  /// Top posts are ranked by lifetime views, not views in the selected window
  /// (`CreatorTopPost.view_count`), so the heading says so.
  static const topPostsTitle = 'TOP POSTS · ALL TIME';

  static const emptySubtitle =
      'Impressions, engagements and new followers show up here as they come '
      'in.';

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => CreatorInsightsCubit(
        repository: context.read<CreatorInsightsRepository>(),
      )..load(),
      child: const _PanelBody(),
    );
  }
}

class _PanelBody extends StatelessWidget {
  const _PanelBody();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CreatorInsightsCubit>();
    return BlocBuilder<CreatorInsightsCubit, CreatorInsightsState>(
      builder: (context, state) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _WindowSelector(
            selected: state.windowDays,
            onSelected: cubit.selectWindow,
          ),
          const SizedBox(height: 14),
          switch (state) {
            CreatorInsightsLoading() => const _Loading(),
            CreatorInsightsEmpty() => const AppEmptyView(
              icon: Icons.insights_outlined,
              title: InsightsPanel.emptyTitle,
              subtitle: InsightsPanel.emptySubtitle,
            ),
            CreatorInsightsError(:final error) => AppErrorView(
              error: error,
              onRetry: cubit.load,
            ),
            CreatorInsightsReady(:final data) => _Ready(data: data),
          },
        ],
      ),
    );
  }
}

class _WindowSelector extends StatelessWidget {
  const _WindowSelector({required this.selected, required this.onSelected});

  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      container: true,
      label: 'Time range',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.brightness == Brightness.light
              ? AppPalette.segmentedTrackLight
              : colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            key: const ValueKey('insights-window'),
            spacing: 6,
            children: [
              for (final days in [...kInsightsWindows, 90])
                Expanded(
                  child: Semantics(
                    selected: days == selected,
                    child: TextButton(
                      onPressed: kInsightsWindows.contains(days)
                          ? () => onSelected(days)
                          : null,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, 38),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
                        disabledForegroundColor: colors.onSurfaceVariant,
                        foregroundColor: days == selected
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                        backgroundColor: days == selected
                            ? colors.surfaceContainerLowest
                            : null,
                        elevation: days == selected ? 2 : 0,
                        shadowColor: AppShadows.navy12,
                        textStyle: theme.textTheme.bodyMedium?.copyWith(
                          letterSpacing: 0,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: days == 90
                          ? const Tooltip(
                              message: '90-day insights are unavailable',
                              child: Text(
                                '90 days',
                                textAlign: TextAlign.center,
                              ),
                            )
                          : Text('$days days', textAlign: TextAlign.center),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) {
    return const AppSkeletonScope(
      semanticsLabel: 'Loading insights',
      child: Column(
        children: [
          AppSkeletonBlock(height: 84, radius: AppRadius.card),
          SizedBox(height: AppStudioLayout.statGap),
          AppSkeletonBlock(height: 84, radius: AppRadius.card),
          SizedBox(height: AppStudioLayout.statGap),
          AppSkeletonBlock(height: 84, radius: AppRadius.card),
        ],
      ),
    );
  }
}

class _Ready extends StatelessWidget {
  const _Ready({required this.data});

  final pb.GetCreatorInsightsResponse data;

  @override
  Widget build(BuildContext context) {
    final followerChange =
        data.current.followersGained - data.previous.followersGained;
    final tiles = [
      InsightsMetricTile(
        key: const ValueKey('insight-impressions'),
        label: 'Impressions',
        value: formatCompactCount(data.current.impressions.toInt()),
        change: data.hasImpressionsChangePct()
            ? formatChangePct(data.impressionsChangePct)
            : null,
        decreased: data.impressionsChangePct < 0,
        highlighted: true,
      ),
      InsightsMetricTile(
        key: const ValueKey('insight-engagements'),
        label: 'Engagements',
        value: formatCompactCount(data.current.engagements.toInt()),
        change: data.hasEngagementsChangePct()
            ? formatChangePct(data.engagementsChangePct)
            : null,
        decreased: data.engagementsChangePct < 0,
      ),
      const InsightsMetricTile(
        label: 'Profile visits',
        value: '—',
        unavailable: true,
      ),
      InsightsMetricTile(
        key: const ValueKey('insight-followers'),
        label: 'New followers',
        value: formatCompactCount(data.current.followersGained.toInt()),
        change: followerChange == 0
            ? null
            : followerChange > 0
            ? '+$followerChange'
            : '$followerChange',
        decreased: followerChange < 0,
      ),
    ];
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < tiles.length; index += 2) ...[
          if (index > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              spacing: 10,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[index]),
                Expanded(child: tiles[index + 1]),
              ],
            ),
          ),
        ],
        if (data.days.isNotEmpty) ...[
          const SizedBox(height: 14),
          _DailyImpressions(
            days: data.days.reversed.take(7).toList().reversed.toList(),
          ),
        ],
        if (data.topPosts.isNotEmpty) ...[
          const SizedBox(height: 18),
          Semantics(
            header: true,
            child: Text(
              InsightsPanel.topPostsTitle,
              style: TextStyle(
                fontSize: 13,
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final (index, post) in data.topPosts.indexed) ...[
            if (index > 0) const SizedBox(height: 8),
            _TopPostRow(post: post, rank: index + 1),
          ],
        ],
      ],
    );
  }
}

class _DailyImpressions extends StatelessWidget {
  const _DailyImpressions({required this.days});

  final List<pb.CreatorInsightsDay> days;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final locale = Localizations.localeOf(context).toString();
    final dateFormat = DateFormat.E(locale);
    final values = days.map((day) => day.impressions.toInt()).toList();
    final peak = values.fold<int>(1, (max, value) => value > max ? value : max);
    return _OutlinedCard(
      radius: 20,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: const Text(
                      'Impressions',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                Text(
                  'Daily',
                  style: TextStyle(
                    fontSize: 12,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 110),
              child: Row(
                spacing: 6,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final (index, day) in days.indexed)
                    Expanded(
                      child: _dayBar(
                        context,
                        date: DateTime.tryParse(day.date),
                        dateFormat: dateFormat,
                        value: values[index],
                        peak: peak,
                        color: index == days.length - 1
                            ? AppPalette.teal
                            : (theme.brightness == Brightness.light
                                  ? AppPalette.avatarTintSlate
                                  : colors.outlineVariant),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayBar(
    BuildContext context, {
    required DateTime? date,
    required DateFormat dateFormat,
    required int value,
    required int peak,
    required Color color,
  }) {
    final day = date == null ? '' : dateFormat.format(date);
    return Semantics(
      container: true,
      label: '$day, ${viewsSemanticsLabel(value)}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(6),
                bottom: Radius.circular(2),
              ),
            ),
            child: SizedBox(height: 2.0 + 90.0 * (value / peak).clamp(0, 1)),
          ),
          const SizedBox(height: 4),
          Text(
            day.characters.firstOrNull ?? '',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _TopPostRow extends StatelessWidget {
  const _TopPostRow({required this.post, required this.rank});

  final pb.CreatorTopPost post;
  final int rank;

  @override
  Widget build(BuildContext context) {
    final views = post.viewCount.toInt();
    return _OutlinedCard(
      radius: 18,
      child: InkWell(
        key: ValueKey('insight-top-${post.postId}'),
        onTap: () => context.push(AppRouter.postPath(post.postId)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            spacing: 12,
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '$rank',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: context.appColors.accentText,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  post.text.isEmpty ? 'Media post' : post.text,
                  style: const TextStyle(fontSize: 14),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                formatCompactCount(views),
                semanticsLabel: viewsSemanticsLabel(views),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OutlinedCard extends StatelessWidget {
  const _OutlinedCard({required this.radius, required this.child});

  final double radius;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(
          color: theme.brightness == Brightness.light
              ? AppPalette.lightContainerHighest
              : colors.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
