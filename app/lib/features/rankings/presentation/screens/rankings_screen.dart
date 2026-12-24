import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/share/share_links.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/app_top_bar.dart';
import '../../../../core/widgets/shell/context_pane_slots.dart';
import '../../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../../core/widgets/states/app_state_view.dart';
import '../../../../shared/format/calendar_day.dart';
import '../../../../shared/widgets/post/menus/post_share_menu.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/buttons/app_round_action.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../../shared/widgets/user/user_list_skeleton.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/featured_cities.dart';
import '../../domain/ranking_models.dart';
import '../bloc/rankings_cubit.dart';
import '../bloc/rankings_state.dart';
import '../region_flow.dart';
import '../widgets/podium.dart';
import '../widgets/rank_row.dart';
import '../widgets/rankings_header.dart';
import '../widgets/your_place.dart';

/// The boards: who leads a city, a state, India or the world this week or
/// month. The first three on a podium, the rest in rows, and the viewer's own
/// place always in view: under the board, or in the side column where there
/// is one. A tap on someone opens what earned their place.
class RankingsScreen extends StatefulWidget {
  const RankingsScreen({super.key, this.link});

  /// The board a shared link names: the page opens on it and is called after
  /// it.
  final RankingsBoardLink? link;

  @override
  State<RankingsScreen> createState() => _RankingsScreenState();
}

class _RankingsScreenState extends State<RankingsScreen> {
  @override
  void initState() {
    super.initState();
    final cubit = context.read<RankingsCubit>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.link case final link?) {
        unawaited(cubit.open(link));
      } else if (cubit.state.status == RankingsStatus.initial) {
        unawaited(cubit.load());
      }
    });
  }

  void _back() => context.canPop()
      ? context.pop()
      : context.go(
          widget.link == null ? AppRouter.homePath : AppRouter.rankingsPath,
        );

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<RankingsCubit>();
    final ownHandle = context.select<OnboardingBloc?, String>(
      (bloc) => bloc?.state.profile?.handle ?? '',
    );
    // The shell's side column has the viewer's place where there is one.
    final placeBeside = shellSideColumnBeside(context);
    return Scaffold(
      body: AppMainColumn(
        child: Column(
          children: [
            Expanded(
              // The bar below takes the shell's bottom inset.
              child: MediaQuery.removePadding(
                context: context,
                removeBottom: !placeBeside,
                child: BlocBuilder<RankingsCubit, RankingsState>(
                  builder: (context, state) => RefreshIndicator(
                    onRefresh: () => cubit.load(forceRefresh: true),
                    child: CustomScrollView(
                      key: PageStorageKey(
                        'rankings-${state.scope.name}-${state.category.name}',
                      ),
                      physics: const AlwaysScrollableScrollPhysics(),
                      slivers: [
                        _header(context, state),
                        ..._board(context, state, ownHandle),
                        const ShellBottomInsetSliver(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (!placeBeside) const SafeArea(top: false, child: YourPlaceBar()),
          ],
        ),
      ),
    );
  }

  /// The place whose board is shown.
  static String _region(RankingsState state) => [
    state.data?.regionLabel ?? '',
    state.browseLabel,
    state.scope.label,
  ].firstWhere((l) => l.isNotEmpty);

  Widget _regionPill(BuildContext context, RankingsState state) {
    final viewer = state.data?.viewerRank ?? const ViewerRank();
    return RankingRegionPill(
      label: _region(state),
      selectedCode: state.browseGeoCode,
      regions: browsableRegions(state.scope),
      onChanged: (code, name) =>
          context.read<RankingsCubit>().browseRegion(code, label: name),
      ownCityLabel: viewer.optedIn ? 'Your ranking city' : 'Choose your city',
      onOwnCity: () => showRankingRegionSheet(context, viewer),
    );
  }

  Widget _header(BuildContext context, RankingsState state) {
    final data = state.data;
    final links = ShareLinksScope.maybeOf(context);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return AppTopBar.sliver(
      style: AppTopBarStyle.primary,
      title: widget.link == null ? 'Rankings' : _region(state),
      divider: false,
      onBack: phone || widget.link != null ? _back : null,
      actions: [
        if (!phone)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: _regionPill(context, state),
          ),
        if (links != null && data != null && data.geoCode.isNotEmpty)
          Builder(
            builder: (anchor) => AppRoundAction(
              icon: DzIcons.share,
              tooltip: 'Share this board',
              onPressed: () => showPostShareMenu(
                anchor,
                url: links.rankingsBoardUrl(
                  scope: state.scope.name,
                  geoCode: data.geoCode,
                  window: state.window.name,
                  category: state.category.name,
                ),
                nativeShare: links.nativeShare,
                anchor: targetRectOf(anchor),
                title: 'Share rankings',
              ),
            ),
          ),
      ],
    );
  }

  List<Widget> _board(
    BuildContext context,
    RankingsState state,
    String ownHandle,
  ) {
    final cubit = context.read<RankingsCubit>();
    final entries = state.data?.entries ?? const <LeaderboardEntry>[];
    Widget one(Widget child) => SliverToBoxAdapter(child: child);
    void open(LeaderboardEntry entry) => context.push(
      AppRouter.creatorRankPath(entry.handle, window: state.window.name),
    );
    final podium = Podium.fits(context, entries);
    final rows = podium ? entries.skip(3).toList() : entries;
    return [
      if (state.status == RankingsStatus.failed &&
          state.errorMessage != null &&
          entries.isNotEmpty)
        one(
          AppNoticeBanner(
            message: 'Showing saved rankings. ${state.errorMessage!}',
            onRetry: () => cubit.load(forceRefresh: true),
          ),
        ),
      if (!(state.featureOff && entries.isEmpty))
        one(
          RankingsFilters(
            scope: state.scope,
            window: state.window,
            category: state.category,
            region: MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
                ? _regionPill(context, state)
                : null,
            onScope: cubit.setScope,
            onWindow: cubit.setWindow,
            onCategory: cubit.setCategory,
          ),
        ),
      if (entries.isEmpty &&
          (state.status == RankingsStatus.loading ||
              state.status == RankingsStatus.initial))
        one(
          const Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: UserListSkeleton(),
          ),
        )
      else if (entries.isEmpty)
        one(
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: _empty(context, state),
          ),
        )
      else ...[
        if (podium) one(Podium(entries: entries, onTap: open)),
        SliverList.builder(
          itemCount: rows.length,
          itemBuilder: (context, i) => RankRow(
            key: ValueKey(rows[i].userId),
            entry: rows[i],
            tied: isTiedIn(entries, rows[i]),
            marked: ownHandle.isNotEmpty && rows[i].handle == ownHandle,
            onTap: () => open(rows[i]),
          ),
        ),
        one(_updated(context, state)),
      ],
    ];
  }

  /// When the board was made, under it.
  Widget _updated(BuildContext context, RankingsState state) {
    final data = state.data!;
    final text = state.refreshing
        ? 'Refreshing…'
        : data.isStale
        ? 'Waiting for the next ranking update'
        : 'Updated ${formatTodayOrDay(data.updatedAt, DateTime.now()).replaceFirst('Today', 'today')}. '
              'Up and down is since the update before.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: AppTextStyles.dzMeta(Theme.of(context)),
        ),
      ),
    );
  }

  /// The body when the board has no rows: why, and the one action that helps.
  Widget _empty(BuildContext context, RankingsState state) {
    final cubit = context.read<RankingsCubit>();
    final data = state.data;
    final viewer = data?.viewerRank ?? const ViewerRank();
    final region = (data?.regionLabel.isNotEmpty ?? false)
        ? data!.regionLabel
        : state.browseLabel;
    final wider = switch (state.scope) {
      RankingScope.city => RankingScope.state,
      RankingScope.state => RankingScope.country,
      RankingScope.country => RankingScope.global,
      RankingScope.global => null,
    };
    final widerAction = wider == null
        ? null
        : AppPillButton(
            label: 'See the ${wider.label} board',
            compact: true,
            onPressed: () => cubit.setScope(wider),
          );

    if (state.status == RankingsStatus.failed && state.featureOff) {
      return const AppStateView.featureOff();
    }
    if (state.status == RankingsStatus.failed) {
      return AppEmptyView(
        icon: Icons.error_outline_rounded,
        title: 'Unable to load rankings',
        subtitle: state.errorMessage ?? 'Please try again.',
        action: AppPillButton(
          label: 'Retry',
          compact: true,
          onPressed: () => cubit.load(forceRefresh: true),
        ),
      );
    }
    if (data != null && data.isSparse) {
      final need = data.minCreators;
      final have = data.scoredCreators;
      return AppEmptyView(
        icon: Icons.groups_outlined,
        title: 'Not enough creators yet',
        subtitle:
            'This board appears once $need creators'
            '${region.isEmpty ? '' : ' in $region'} have points. '
            '${have == 0 ? 'None' : '$have'} so far.',
        action: widerAction,
      );
    }
    if (data != null &&
        data.geoCode.isEmpty &&
        state.scope != RankingScope.country &&
        state.scope != RankingScope.global) {
      return AppEmptyView(
        icon: Icons.place_outlined,
        title: viewer.optedIn
            ? 'No ${state.scope.label.toLowerCase()} board'
            : 'Pick a city to see its board',
        subtitle: 'Choose a region above, or see who leads across the country.',
        action: AppPillButton(
          label: 'See the India board',
          compact: true,
          onPressed: () => cubit.setScope(RankingScope.country),
        ),
      );
    }
    return AppEmptyView(
      icon: Icons.emoji_events_outlined,
      title: 'No rankings yet',
      subtitle:
          'Host a local plan, share videos, or publish posts to be the '
          'first${region.isEmpty ? '' : ' in $region'}.',
      action: widerAction,
    );
  }
}
