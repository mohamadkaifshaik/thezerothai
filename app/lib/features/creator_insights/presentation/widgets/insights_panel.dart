import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as pb;
import '../../../../shared/format/error_message_mapper.dart';
import '../../../../shared/format/scheduled_time.dart';
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../data/creator_insights_repository.dart';
import '../../domain/creator_insights_feature_flag.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../bloc/creator_insights_cubit.dart';
import '../bloc/creator_insights_state.dart';
import 'insights_metric_tile.dart';

/// The Insights group. Needs an [InsightsScope] above it, which owns the
/// cubit.
class InsightsPanel extends StatelessWidget {
  const InsightsPanel({super.key});

  static const title = 'Insights';
  static const emptyTitle = 'Not enough data yet';
  static const unfollowsLabel = 'Unfollows';

  /// Top posts are ranked by lifetime views, not views in the selected window
  /// (`CreatorTopPost.view_count`), so the heading says so.
  static const topPostsTitle = 'TOP POSTS · ALL TIME';

  static const emptySubtitle =
      'Impressions, engagements and new followers show up here as they come '
      'in.';

  /// What a screen reader says for the daily chart, in one stop: "Daily
  /// impressions over 28 days: 1.2K views. Most on Tuesday 10, 140 views.
  /// Today, 35 views." [dates] and [values] are oldest first, today last.
  static String chartSemanticsLabel(
    List<DateTime?> dates,
    List<int> values,
    DateFormat weekday,
  ) {
    if (values.isEmpty) return 'Daily impressions: no days';
    var total = 0;
    var peak = 0;
    for (final (index, value) in values.indexed) {
      total += value;
      if (value > values[peak]) peak = index;
    }
    final parts = [
      'Daily impressions over ${values.length} '
          '${values.length == 1 ? 'day' : 'days'}: ${viewsSemanticsLabel(total)}.',
    ];
    final peakDate = dates[peak];
    if (values[peak] > 0 && peakDate != null) {
      parts.add(
        'Most on ${weekday.format(peakDate)} ${peakDate.day}, '
        '${viewsSemanticsLabel(values[peak])}.',
      );
    }
    parts.add('Today, ${viewsSemanticsLabel(values.last)}.');
    return parts.join(' ');
  }

  /// The drawn height of a window button (iOS's 44 pt minimum target).
  static const windowButtonHeight = 44.0;

  /// From this width the four tiles sit in one row.
  static const wideGridFrom = AppBreakpoints.mobile;

  /// "Updated 6:21 PM · Pull down to refresh".
  static String updatedLine(DateTime at) =>
      'Updated ${formatScheduledClock(at)} · Pull down to refresh';

  /// The snackbar of a refresh that failed while numbers stay on screen.
  static String refreshFailedMessage(AppException error) =>
      cachedFeedNoticeMessage(
        error,
        noun: 'insights',
        featureDisabledMessage: 'Insights are not available right now.',
      );

  @override
  Widget build(BuildContext context) =>
      const _RefreshErrorSnackBar(child: _PanelBody());
}

/// Shows [InsightsPanel.refreshFailedMessage] for each failed quiet refresh
/// of the [CreatorInsightsCubit] above it; the numbers stay as they were.
class _RefreshErrorSnackBar extends StatefulWidget {
  const _RefreshErrorSnackBar({required this.child});

  final Widget child;

  @override
  State<_RefreshErrorSnackBar> createState() => _RefreshErrorSnackBarState();
}

class _RefreshErrorSnackBarState extends State<_RefreshErrorSnackBar> {
  CreatorInsightsCubit? _cubit;
  StreamSubscription<AppException>? _subscription;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cubit = context.read<CreatorInsightsCubit>();
    if (identical(cubit, _cubit)) return;
    _cubit = cubit;
    _subscription?.cancel();
    _subscription = cubit.refreshErrors.listen(_show);
  }

  void _show(AppException error) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(InsightsPanel.refreshFailedMessage(error))),
      );
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Owns the [CreatorInsightsCubit] of the signed-in account: keyed by uid, so
/// another account never sees this one's numbers or cache. Until the profile
/// (and so the uid) is known the cubit stays in its loading state and sends
/// nothing, so an open makes one call, under the real uid. Reloads when the
/// app comes back after [kInsightsCacheTtl].
class InsightsScope extends StatelessWidget {
  const InsightsScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final uid = context.select<OnboardingBloc, String?>(
      (bloc) => bloc.state.profile?.userId,
    );
    return BlocProvider(
      key: ValueKey('insights-scope-$uid'),
      create: (context) {
        final cubit = CreatorInsightsCubit(
          repository: context.read<CreatorInsightsRepository>(),
        );
        if (uid != null) cubit.load();
        return cubit;
      },
      child: _ReloadOnResume(active: uid != null, child: child),
    );
  }
}

class _ReloadOnResume extends StatefulWidget {
  const _ReloadOnResume({required this.active, required this.child});

  /// False while the uid is unknown: nothing is fetched until it is.
  final bool active;
  final Widget child;

  @override
  State<_ReloadOnResume> createState() => _ReloadOnResumeState();
}

class _ReloadOnResumeState extends State<_ReloadOnResume> {
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: _resumed);
  }

  void _resumed() {
    if (!mounted || !widget.active) return;
    context.read<CreatorInsightsCubit>().refreshIfStale();
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Pull to refresh for the insights under [InsightsScope]: a quiet reload of
/// the selected window. Kept here so the Creator Studio shell reads no bloc
/// itself (shells_zero_rpc_test).
class InsightsRefresh extends StatelessWidget {
  const InsightsRefresh({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: () => context.read<CreatorInsightsCubit>().refresh(),
    child: child,
  );
}

/// The freshness line under the panel: when the numbers on screen were
/// fetched. Nothing until the first answer, and nothing under the error view.
class InsightsUpdatedLine extends StatelessWidget {
  const InsightsUpdatedLine({super.key});

  @override
  Widget build(BuildContext context) {
    final at = context.select<CreatorInsightsCubit, DateTime?>(
      (cubit) => switch (cubit.state) {
        CreatorInsightsReady(:final fetchedAt) => fetchedAt,
        CreatorInsightsError() => null,
        _ => cubit.fetchedAt(cubit.windowDays),
      },
    );
    if (at == null) return const SizedBox.shrink();
    return Text(
      InsightsPanel.updatedLine(at),
      style: TextStyle(
        fontSize: AppFontSize.caption,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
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
              onRetry: cubit.retry,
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
          borderRadius: BorderRadius.circular(AppRadius.panel),
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Row(
            key: const ValueKey('insights-window'),
            spacing: 6,
            children: [
              for (final days in kInsightsWindows)
                Expanded(
                  child: Semantics(
                    selected: days == selected,
                    child: TextButton(
                      onPressed: () => onSelected(days),
                      style: TextButton.styleFrom(
                        // 44 px drawn; the padded tap target makes it 48 on
                        // touch platforms (Android's minimum).
                        minimumSize: const Size(
                          0,
                          InsightsPanel.windowButtonHeight,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        tapTargetSize: MaterialTapTargetSize.padded,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                        ),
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
                          fontSize: AppFontSize.label,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      child: Text('$days days', textAlign: TextAlign.center),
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
    final unfollowChange =
        data.current.followersLost - data.previous.followersLost;
    String? signed(num n) => n == 0 ? null : (n > 0 ? '+$n' : '$n');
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
      InsightsMetricTile(
        key: const ValueKey('insight-followers'),
        label: 'New followers',
        value: formatCompactCount(data.current.followersGained.toInt()),
        change: signed(followerChange.toInt()),
        decreased: followerChange < 0,
      ),
      InsightsMetricTile(
        key: const ValueKey('insight-unfollows'),
        label: InsightsPanel.unfollowsLabel,
        value: formatCompactCount(data.current.followersLost.toInt()),
        change: signed(unfollowChange.toInt()),
        // More unfollows than before is the bad direction.
        decreased: unfollowChange > 0,
      ),
    ];
    final colors = Theme.of(context).colorScheme;
    final columns =
        MediaQuery.sizeOf(context).width >= InsightsPanel.wideGridFrom ? 4 : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var index = 0; index < tiles.length; index += columns) ...[
          if (index > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              spacing: 10,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final tile in tiles.skip(index).take(columns))
                  Expanded(child: tile),
              ],
            ),
          ),
        ],
        if (data.days.isNotEmpty) ...[
          const SizedBox(height: 14),
          _DailyImpressions(days: data.days),
        ],
        if (data.topPosts.isNotEmpty) ...[
          const SizedBox(height: 18),
          Semantics(
            header: true,
            child: Text(
              InsightsPanel.topPostsTitle,
              style: TextStyle(
                fontSize: AppFontSize.small,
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
    final dayOfMonth = DateFormat.d(locale);
    // A week gets a labelled bar a day; a longer window gets thinner bars and
    // a date under every 7th one, counted back from today.
    final weekly = days.length > 7;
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
                        fontSize: AppFontSize.body,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                Text(
                  'Daily',
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // One screen-reader stop for the whole chart (28 bars would be 28
            // stops): the total, the busiest day and today.
            Semantics(
              key: const ValueKey('insights-chart'),
              container: true,
              label: InsightsPanel.chartSemanticsLabel(
                days.map((day) => DateTime.tryParse(day.date)).toList(),
                values,
                DateFormat.EEEE(locale),
              ),
              excludeSemantics: true,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 110),
                child: Row(
                  spacing: weekly ? 2 : 6,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final (index, day) in days.indexed)
                      Expanded(
                        key: ValueKey('insight-bar-$index'),
                        child: _dayBar(
                          context,
                          date: DateTime.tryParse(day.date),
                          dateFormat: dateFormat,
                          tick: weekly
                              ? ((days.length - 1 - index) % 7 == 0
                                    ? dayOfMonth
                                    : null)
                              : null,
                          weekly: weekly,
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
    required DateFormat? tick,
    required bool weekly,
    required int value,
    required int peak,
    required Color color,
  }) {
    final day = date == null ? '' : dateFormat.format(date);
    // Two letters, so Tue/Thu and Sat/Sun differ; a date tick on long windows.
    final label = date == null
        ? ''
        : weekly
        ? (tick == null ? '' : tick.format(date))
        : day.characters.take(2).toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(weekly ? 3 : 6),
              bottom: const Radius.circular(2),
            ),
          ),
          child: SizedBox(height: 2.0 + 90.0 * (value / peak).clamp(0, 1)),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.visible,
          style: TextStyle(
            fontSize: AppFontSize.badge,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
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
                    fontSize: AppFontSize.row,
                    fontWeight: FontWeight.w800,
                    color: context.appColors.accentText,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  post.text.isEmpty ? 'Media post' : post.text,
                  style: const TextStyle(fontSize: AppFontSize.label),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                formatCompactCount(views),
                semanticsLabel: viewsSemanticsLabel(views),
                style: const TextStyle(
                  fontSize: AppFontSize.small,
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
