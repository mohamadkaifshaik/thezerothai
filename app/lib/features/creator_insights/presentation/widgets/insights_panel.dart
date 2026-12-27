import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/app_error_view.dart';
import '../../../../gen/dzeroth/identity/v1/identity.pb.dart' as pb;
import '../../../../shared/format/error_message_mapper.dart';
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/buttons/app_focus_edge.dart';
import '../../../../shared/widgets/primitives/display/app_menu_pill.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/inputs/app_segmented_choice.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../data/creator_insights_repository.dart';
import '../../domain/creator_insights_feature_flag.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../bloc/creator_insights_cubit.dart';
import '../bloc/creator_insights_state.dart';
import 'insights_chart.dart';
import 'insights_metric_tile.dart';
import 'top_posts_card.dart';

/// The Insights group. Needs an [InsightsScope] above it, which owns the
/// cubit.
class InsightsPanel extends StatelessWidget {
  const InsightsPanel({super.key, this.account, this.onAllPosts});

  static const emptyTitle = 'Not enough data yet';
  static const emptySubtitle =
      'Views, likes and new followers show up here as they come in.';
  static const chartTitle = 'Views per day';

  /// From this width the four numbers sit in one row and the top posts are a
  /// table.
  static const wideFrom = AppBreakpoints.mobile;

  /// From this width the account stands beside the chart.
  static const besideFrom = 840.0;

  /// Beside the chart, or under the panel where that is all there is room for;
  /// left out on a phone.
  final Widget? account;

  /// Opens the account's own posts.
  final VoidCallback? onAllPosts;

  /// The snackbar of a refresh that failed while numbers stay on screen.
  static String refreshFailedMessage(AppException error) =>
      cachedFeedNoticeMessage(
        error,
        noun: 'insights',
        featureDisabledMessage: 'Insights are not available right now.',
      );

  @override
  Widget build(BuildContext context) =>
      _RefreshErrorSnackBar(child: _PanelBody(this));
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
    showAppSnack(context, InsightsPanel.refreshFailedMessage(error));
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

/// The period, in the page's header: a switch, or a pill that opens the
/// choices where a switch has no room.
class InsightsWindowPicker extends StatelessWidget {
  const InsightsWindowPicker({super.key, required this.pill});

  final bool pill;

  static String _label(int days) => '$days days';

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CreatorInsightsCubit>();
    final selected = context.select(
      (CreatorInsightsCubit c) => c.state.windowDays,
    );
    if (pill) {
      // It leaves room for the page's title beside it at the largest text.
      return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.6,
        child: AppMenuPill<int>(
          key: const ValueKey('insights-window'),
          label: _label(selected),
          spoken: 'Time range: ${_label(selected)}',
          items: (_) => [
            for (final days in kInsightsWindows)
              PopupMenuItem(
                value: days,
                child: AppFocusEdge(
                  outset: AppFocusEdge.aroundText,
                  child: Text(_label(days)),
                ),
              ),
          ],
          onSelected: cubit.selectWindow,
        ),
      );
    }
    return SizedBox(
      width: 260,
      child: AppSegmentedChoice<int>(
        key: const ValueKey('insights-window'),
        label: 'Time range',
        choices: [for (final days in kInsightsWindows) (days, _label(days))],
        selected: selected,
        onChanged: cubit.selectWindow,
      ),
    );
  }
}

class _PanelBody extends StatelessWidget {
  const _PanelBody(this.panel);

  final InsightsPanel panel;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CreatorInsightsCubit>();
    return BlocBuilder<CreatorInsightsCubit, CreatorInsightsState>(
      builder: (context, state) => switch (state) {
        CreatorInsightsLoading() => const _Loading(),
        CreatorInsightsEmpty() => _WithAccount(
          account: panel.account,
          child: const AppEmptyView(
            icon: DzIcons.studio,
            title: InsightsPanel.emptyTitle,
            subtitle: InsightsPanel.emptySubtitle,
          ),
        ),
        CreatorInsightsError(:final error) => AppErrorView(
          error: error,
          onRetry: cubit.retry,
        ),
        CreatorInsightsReady(:final data) => _Ready(data: data, panel: panel),
      },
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
          AppSkeletonBlock(height: 98, radius: AppRadius.card),
          SizedBox(height: AppStudioLayout.gap),
          AppSkeletonBlock(height: 260, radius: AppRadius.card),
          SizedBox(height: AppStudioLayout.gap),
          AppSkeletonBlock(height: 200, radius: AppRadius.card),
        ],
      ),
    );
  }
}

/// [child] with the [account] beside it, under it, or not at all (a phone).
class _WithAccount extends StatelessWidget {
  const _WithAccount({required this.account, required this.child});

  final Widget? account;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final account = this.account;
      if (account == null || box.maxWidth < InsightsPanel.wideFrom - 48) {
        return child;
      }
      if (box.maxWidth < InsightsPanel.besideFrom) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppStudioLayout.gap,
          children: [child, account],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppStudioLayout.gap,
        children: [
          Expanded(flex: 68, child: child),
          Expanded(flex: 32, child: account),
        ],
      );
    },
  );
}

class _Ready extends StatelessWidget {
  const _Ready({required this.data, required this.panel});

  final pb.GetCreatorInsightsResponse data;
  final InsightsPanel panel;

  @override
  Widget build(BuildContext context) {
    final now = data.current;
    final before = data.previous;
    final tiles = [
      InsightsMetricTile(
        key: const ValueKey('insight-views'),
        label: 'Views',
        value: formatCompactCount(now.impressions.toInt()),
        change: data.hasImpressionsChangePct()
            ? MetricChange.percent(data.impressionsChangePct)
            : null,
      ),
      InsightsMetricTile(
        key: const ValueKey('insight-likes'),
        label: 'Likes and replies',
        value: formatCompactCount(now.engagements.toInt()),
        change: data.hasEngagementsChangePct()
            ? MetricChange.percent(data.engagementsChangePct)
            : null,
      ),
      InsightsMetricTile(
        key: const ValueKey('insight-followers'),
        label: 'New followers',
        value: formatCompactCount(now.followersGained.toInt()),
        change: MetricChange.count(
          (now.followersGained - before.followersGained).toInt(),
        ),
      ),
      InsightsMetricTile(
        key: const ValueKey('insight-unfollows'),
        label: 'Unfollows',
        value: formatCompactCount(now.followersLost.toInt()),
        change: MetricChange.count(
          (now.followersLost - before.followersLost).toInt(),
        ),
        goodUp: false,
      ),
    ];
    final wide = MediaQuery.sizeOf(context).width >= InsightsPanel.wideFrom;
    final columns = wide && MediaQuery.textScalerOf(context).scale(1) < 1.5
        ? 4
        : 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppStudioLayout.gap,
      children: [
        Column(
          spacing: AppStudioLayout.statGap,
          children: [
            for (var i = 0; i < tiles.length; i += columns)
              IntrinsicHeight(
                child: Row(
                  spacing: AppStudioLayout.statGap,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final tile in tiles.skip(i).take(columns))
                      Expanded(child: tile),
                  ],
                ),
              ),
          ],
        ),
        if (data.days.isNotEmpty)
          _WithAccount(
            account: panel.account,
            child: _Chart(days: data.days, wide: wide),
          ),
        if (data.topPosts.isNotEmpty)
          TopPostsCard(
            posts: data.topPosts,
            table: columns == 4,
            onAll: panel.onAllPosts,
          ),
      ],
    );
  }
}

class _Chart extends StatelessWidget {
  const _Chart({required this.days, required this.wide});

  final List<pb.CreatorInsightsDay> days;
  final bool wide;

  @override
  Widget build(BuildContext context) => AppSurface(
    padding: EdgeInsets.all(wide ? 18 : AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        Semantics(
          header: true,
          child: Text(
            InsightsPanel.chartTitle,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        InsightsChart(
          key: const ValueKey('insights-chart'),
          dates: [for (final day in days) DateTime.tryParse(day.date)],
          values: [for (final day in days) day.impressions.toInt()],
          height: wide ? 230 : 170,
        ),
      ],
    ),
  );
}
