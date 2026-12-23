import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/share/share_links.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/calendar_day.dart';
import '../../../../shared/widgets/post/menus/post_share_menu.dart';
import '../../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../../core/widgets/shell/context_pane_slots.dart';
import '../../../../core/widgets/states/app_state_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/user/user_list_skeleton.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/featured_cities.dart';
import '../../domain/ranking_models.dart';
import '../bloc/rankings_cubit.dart';
import '../bloc/rankings_state.dart';
import '../rankings_error_messages.dart';
import '../widgets/creator_breakdown_panel.dart';
import '../widgets/rank_row_card.dart';
import '../widgets/rankings_header.dart';
import '../widgets/your_rank_bar.dart';

/// Regional Influencer Ranking System screen (City, State, Country Top 10).
///
/// Responsive behavior:
/// - **Phone (`<600dp`)**: single column + sticky Your Rank bar + modal bottom
///   sheet for Creator Score Breakdown.
/// - **Tablet (`600-1199dp`)**: centered `AppMainColumn` + sticky Your Rank bar
///   + centered dialog via `showAppSheet`.
/// - **Desktop (`>=1200dp`)**: two-column split (via `ContextPaneLease` inside
///   `MainShell` or inline right panel when standalone) with persistent
///   `CreatorBreakdownPanel`.
class RankingsScreen extends StatefulWidget {
  const RankingsScreen({super.key});

  @override
  State<RankingsScreen> createState() => _RankingsScreenState();
}

class _RankingsScreenState extends State<RankingsScreen> {
  final ContextPaneLease _paneLease = ContextPaneLease();

  @override
  void initState() {
    super.initState();
    final cubit = context.read<RankingsCubit>();
    if (cubit.state.status == RankingsStatus.initial) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (cubit.state.status == RankingsStatus.initial) {
          cubit.load();
        }
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final cubit = context.read<RankingsCubit>();
    _paneLease.attach(
      context,
      AppRouter.rankingsPath,
      (paneCtx) => BlocBuilder<RankingsCubit, RankingsState>(
        bloc: cubit,
        builder: (ctx, state) {
          final selected = state.selectedEntry;
          if (selected == null) return const SizedBox.shrink();
          return Container(
            decoration: BoxDecoration(
              color: Theme.of(ctx).colorScheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: ctx.appColors.hairline),
            ),
            child: CreatorBreakdownPanel(
              entry: selected,
              regionLabel: state.data?.regionLabel ?? state.scope.label,
              windowLabel: state.window == RankingWindow.week
                  ? 'This Week'
                  : 'This Month',
              windowSlug: state.window.name,
            ),
          );
        },
      ),
    );
  }

  @override
  void dispose() {
    _paneLease.dispose();
    super.dispose();
  }

  Future<void> _onSelectCreator(
    BuildContext context,
    LeaderboardEntry entry,
    RankingsState state,
  ) async {
    context.read<RankingsCubit>().selectCreator(entry.userId);
    final isDesktop =
        MediaQuery.sizeOf(context).width >= AppBreakpoints.desktop;
    if (isDesktop) return;

    await showAppSheet<void>(
      context: context,
      onTablet: AppSheetOnTablet.dialog,
      builder: (sheetCtx) => CreatorBreakdownPanel(
        entry: entry,
        regionLabel: state.data?.regionLabel ?? state.scope.label,
        windowLabel: state.window == RankingWindow.week
            ? 'This Week'
            : 'This Month',
        windowSlug: state.window.name,
        inSheet: true,
      ),
    );
  }

  /// Asks before any join, city change or leave, so the user sees what
  /// becomes public and how the cooldown works. Then runs the write and
  /// shows any error as a snack bar.
  Future<void> _changeRegion(
    BuildContext context,
    ViewerRank viewer, {
    String? cityId,
    String cityName = '',
  }) async {
    final cubit = context.read<RankingsCubit>();
    final now = DateTime.now();
    final leaving = cityId == null;
    final sameCity = !leaving && viewer.geoCode == cityId;
    if (viewer.optedIn && sameCity) return;
    final moving = !leaving && viewer.geoCode.isNotEmpty && !sameCity;
    if (moving && !viewer.canChangeCity(now)) {
      showAppSnack(context, cooldownMessage(viewer.geoCooldownUntil));
      return;
    }
    final inGrace =
        viewer.graceUntil != null && viewer.graceUntil!.isAfter(now);
    final String title;
    final String message;
    final String confirm;
    if (leaving) {
      title = 'Leave public rankings?';
      message =
          "You'll be removed from every board right away. You can rejoin "
          '${viewer.regionLabel.isEmpty ? 'the same city' : viewer.regionLabel} '
          'at any time${viewer.geoCooldownUntil != null && viewer.geoCooldownUntil!.isAfter(now) ? '. ${cooldownMessage(viewer.geoCooldownUntil)}' : '.'}';
      confirm = 'Leave';
    } else if (viewer.optedIn) {
      title = 'Move to $cityName?';
      message =
          'Points you earned in ${viewer.regionLabel} stay there. '
          'You start on the $cityName boards from today. '
          '${inGrace ? 'This is your free correction. ' : ''}'
          'After this, you can change your city again in 30 days.';
      confirm = 'Move';
    } else {
      title = 'Show you on public rankings?';
      message =
          'Your name, photo, handle and points will appear on the '
          '$cityName, state and India Top 10 boards. Only your city is shown, '
          'never your exact location. You can fix a wrong city once in the '
          'next 24 hours. After that, a change waits 30 days, even if you '
          'leave and rejoin.';
      confirm = 'Join rankings';
    }
    final ok = await showAppAlertConfirm(
      context,
      title: title,
      message: message,
      confirmLabel: confirm,
      destructive: leaving,
    );
    if (!ok || !context.mounted) return;
    final err = leaving
        ? await cubit.clearRegion()
        : await cubit.optInRegion(cityId);
    if (err != null && context.mounted) {
      showAppSnack(context, err);
    }
  }

  /// The cooldown sentence in the region sheet: the date when a change is
  /// blocked, the free correction while it lasts, else the rule.
  String _cooldownLine(ViewerRank viewer) {
    final now = DateTime.now();
    if (viewer.graceUntil != null && viewer.graceUntil!.isAfter(now)) {
      return 'You can still fix your city once today. After that, changes wait 30 days.';
    }
    if (viewer.geoCooldownUntil != null &&
        viewer.geoCooldownUntil!.isAfter(now)) {
      return cooldownMessage(viewer.geoCooldownUntil);
    }
    return 'Region changes have a 30-day cooldown to keep leaderboards fair.';
  }

  Future<void> _openOptInSheet(BuildContext context, ViewerRank viewer) async {
    final suggestedId = viewer.suggestedCityId;
    final suggestedName = viewer.suggestedCityName;

    await showAppSheet<void>(
      context: context,
      onTablet: AppSheetOnTablet.dialog,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        final cs = theme.colorScheme;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                viewer.optedIn
                    ? 'Your Ranking Region'
                    : 'Join Regional Rankings',
                style: AppTextStyles.dzHeading(theme),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Choose your city to appear on City, State & Country Top 10 boards. '
                '${_cooldownLine(viewer)}',
                style: AppTextStyles.dzMeta(theme),
              ),
              const SizedBox(height: AppSpacing.md),
              if (suggestedId.isNotEmpty && suggestedName.isNotEmpty) ...[
                SizedBox(
                  width: double.infinity,
                  child: AppPillButton(
                    label: 'Use $suggestedName (from your area)',
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      _changeRegion(
                        context,
                        viewer,
                        cityId: suggestedId,
                        cityName: suggestedName,
                      );
                    },
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'OR CHOOSE ANOTHER CITY',
                  style: AppTextStyles.dzSectionCaps(theme),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final city in kFeaturedRankingCities)
                    ActionChip(
                      label: Text(city.name),
                      backgroundColor: cs.surfaceContainerHigh,
                      onPressed: () {
                        Navigator.of(sheetCtx).pop();
                        _changeRegion(
                          context,
                          viewer,
                          cityId: city.id,
                          cityName: city.name,
                        );
                      },
                    ),
                ],
              ),
              if (viewer.optedIn) ...[
                const SizedBox(height: AppSpacing.md),
                SizedBox(
                  width: double.infinity,
                  child: AppPillButton(
                    label: 'Leave Public Rankings',
                    variant: AppButtonVariant.danger,
                    onPressed: () {
                      Navigator.of(sheetCtx).pop();
                      _changeRegion(context, viewer);
                    },
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= AppBreakpoints.desktop;
    final hasShellSlots = ContextPaneSlots.maybeOf(context) != null;

    final profile = context
        .select<OnboardingBloc?, ({String name, String avatar})>((bloc) {
          final p = bloc?.state.profile;
          final dn = p?.displayName ?? '';
          return (
            name: dn.isEmpty ? (p?.handle ?? '') : dn,
            avatar: p?.avatarThumbUrl ?? '',
          );
        });

    return BlocBuilder<RankingsCubit, RankingsState>(
      builder: (context, state) {
        final cubit = context.read<RankingsCubit>();
        final data = state.data;
        final entries = data?.entries ?? const <LeaderboardEntry>[];
        final viewer = data?.viewerRank ?? const ViewerRank();
        final regionLabel = data?.regionLabel ?? state.scope.label;
        final selected = state.selectedEntry;

        final shareLinks = ShareLinksScope.maybeOf(context);
        final canShareBoard =
            shareLinks != null && data != null && data.geoCode.isNotEmpty;

        final mainColumn = Column(
          children: [
            Expanded(
              // The rank bar below takes the shell's bottom inset (the
              // floating navigation bar on phones), so the list must not
              // add it again.
              child: MediaQuery.removePadding(
                context: context,
                removeBottom: true,
                child: NestedScrollView(
                  floatHeaderSlivers: true,
                  headerSliverBuilder: (context, _) => [
                    RankingsHeader(
                      scope: state.scope,
                      category: state.category,
                      onScopeChanged: cubit.setScope,
                      onCategoryChanged: cubit.setCategory,
                      onBack:
                          MediaQuery.sizeOf(context).width <
                              AppBreakpoints.mobile
                          ? () => context.canPop()
                                ? context.pop()
                                : context.go(AppRouter.homePath)
                          : null,
                      onFilter: () => _openOptInSheet(context, viewer),
                      onShare: canShareBoard
                          ? (anchorCtx) {
                              final url = shareLinks.rankingsBoardUrl(
                                scope: state.scope.name,
                                geoCode: data.geoCode,
                                window: state.window.name,
                                category: state.category.name,
                              );
                              unawaited(
                                showPostShareMenu(
                                  anchorCtx,
                                  url: url,
                                  nativeShare: shareLinks.nativeShare,
                                  anchor: targetRectOf(anchorCtx),
                                  title: 'Share rankings',
                                ),
                              );
                            }
                          : null,
                    ),
                  ],
                  body: RefreshIndicator(
                    onRefresh: () => cubit.load(forceRefresh: true),
                    child: _buildBody(
                      context,
                      state,
                      entries,
                      selected?.userId,
                    ),
                  ),
                ),
              ),
            ),
            // The shell reports the floating navigation bar as bottom
            // padding, so this clears it on phones and the home indicator
            // elsewhere, with no hard-coded height.
            SafeArea(
              top: false,
              child: YourRankBar(
                viewer: viewer,
                viewerName: profile.name,
                viewerAvatarUrl: profile.avatar,
                submittingRegion: state.submittingRegion,
                onHostPlan: () => context.push(AppRouter.planNewPath),
                onOptIn: () {
                  if (viewer.suggestedCityId.isNotEmpty) {
                    _changeRegion(
                      context,
                      viewer,
                      cityId: viewer.suggestedCityId,
                      cityName: viewer.suggestedCityName,
                    );
                  } else {
                    _openOptInSheet(context, viewer);
                  }
                },
              ),
            ),
          ],
        );

        Widget content;
        if (isDesktop && !hasShellSlots) {
          // Standalone desktop layout: two-column split with persistent panel.
          content = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: mainColumn),
              Container(
                width: AppSize.sideColumn,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerLowest,
                  border: Border(
                    left: BorderSide(
                      color: context.appColors.hairline,
                      width: 1,
                    ),
                  ),
                ),
                child: selected != null
                    ? SingleChildScrollView(
                        primary: false,
                        child: CreatorBreakdownPanel(
                          entry: selected,
                          regionLabel: regionLabel,
                          windowLabel: state.window == RankingWindow.week
                              ? 'This Week'
                              : 'This Month',
                          windowSlug: state.window.name,
                        ),
                      )
                    : const Center(
                        child: AppEmptyView(
                          icon: Icons.emoji_events_outlined,
                          title: 'Creator Breakdown',
                          subtitle:
                              'Select a creator to inspect their score split.',
                        ),
                      ),
              ),
            ],
          );
        } else {
          content = AppMainColumn(child: mainColumn);
        }

        return Scaffold(body: content);
      },
    );
  }

  /// The Top 10 heading: the title, when the board was last refreshed, the
  /// region switcher (City and State tiers) and the Week / Month pill. Shown
  /// in every state but the first load, so the period and region can always
  /// be changed, also from an empty or sparse board.
  Widget _heading(BuildContext context, RankingsState state) {
    final theme = Theme.of(context);
    final cubit = context.read<RankingsCubit>();
    final data = state.data;
    final regions = browsableRegions(state.scope);
    final ownLabel = state.scope == RankingScope.state
        ? 'Your state'
        : 'Your city';
    final shownLabel = state.browseLabel.isNotEmpty
        ? state.browseLabel
        : ((data?.regionLabel.isNotEmpty ?? false)
              ? data!.regionLabel
              : ownLabel);
    final String caption;
    if (state.refreshing) {
      caption = 'Refreshing…';
    } else if (data != null && data.entries.isNotEmpty) {
      caption = data.isStale
          ? 'Waiting for the next ranking update'
          : 'Updated ${formatTodayOrDay(data.updatedAt, DateTime.now()).replaceFirst('Today', 'today')}';
    } else {
      caption = '';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Top 10',
            style: AppTextStyles.dzScreenTitle(theme)
                .copyWith(fontSize: 26, fontWeight: FontWeight.w800),
          ),
          if (caption.isNotEmpty)
            Semantics(
              liveRegion: true,
              child: Text(caption, style: AppTextStyles.dzMeta(theme)),
            ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              if (regions.isNotEmpty)
                RankingRegionSwitcher(
                  label: shownLabel,
                  ownLabel: ownLabel,
                  selectedCode: state.browseGeoCode,
                  regions: regions,
                  onChanged: (code, name) =>
                      cubit.browseRegion(code, label: name),
                ),
              RankingWindowDropdown(
                window: state.window,
                onChanged: cubit.setWindow,
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The body when the board has no rows: why, and the one action that helps.
  Widget _emptyState(BuildContext context, RankingsState state) {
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
    Widget? widerAction(String prefix) => wider == null
        ? null
        : AppPillButton(
            label:
                '$prefix ${wider == RankingScope.country ? 'India' : wider.label} board',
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
        action: widerAction('See the'),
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
          'Host a local plan, share videos, or publish posts to claim the #1 '
          'spot${region.isEmpty ? '' : ' in $region'}.',
      action: widerAction('See the'),
    );
  }

  Widget _buildBody(
    BuildContext context,
    RankingsState state,
    List<LeaderboardEntry> entries,
    String? selectedUserId,
  ) {
    final firstLoad =
        state.status == RankingsStatus.loading ||
        state.status == RankingsStatus.initial;
    return CustomScrollView(
      key: PageStorageKey<String>(
        'rankings-${state.scope.name}-${state.category.name}',
      ),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (state.status == RankingsStatus.failed &&
            state.errorMessage != null &&
            entries.isNotEmpty)
          SliverToBoxAdapter(
            child: AppNoticeBanner(
              message: 'Showing saved rankings. ${state.errorMessage!}',
              onRetry: () =>
                  context.read<RankingsCubit>().load(forceRefresh: true),
            ),
          ),
        if (!(state.featureOff && entries.isEmpty))
          SliverToBoxAdapter(child: _heading(context, state)),
        if (entries.isEmpty && firstLoad)
          const SliverPadding(
            padding: EdgeInsets.all(AppSpacing.md),
            sliver: SliverToBoxAdapter(child: UserListSkeleton(rows: 6)),
          )
        else if (entries.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: _emptyState(context, state),
            ),
          )
        else
          SliverList.builder(
            itemCount: entries.length,
            itemBuilder: (context, index) {
              final entry = entries[index];
              return RankRowCard(
                key: ValueKey<String>(entry.userId),
                entry: entry,
                tied: isTiedIn(entries, entry),
                selected: entry.userId == selectedUserId,
                onTap: () => _onSelectCreator(context, entry, state),
              );
            },
          ),
        const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.lg)),
        const ShellBottomInsetSliver(),
      ],
    );
  }
}
