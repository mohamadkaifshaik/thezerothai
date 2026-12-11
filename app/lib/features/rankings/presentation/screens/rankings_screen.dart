import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/share/share_links.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/post/menus/post_share_menu.dart';
import '../../../../core/widgets/shell/shell_bottom_inset_sliver.dart';
import '../../../../core/widgets/shell/context_pane_slots.dart';
import '../../../../core/widgets/states/app_state_view.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../../shared/widgets/primitives/feedback/app_notice_banner.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';
import '../../../../shared/widgets/user/user_list_skeleton.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/ranking_models.dart';
import '../bloc/rankings_cubit.dart';
import '../bloc/rankings_state.dart';
import '../widgets/creator_breakdown_panel.dart';
import '../widgets/rank_row_card.dart';
import '../widgets/rankings_header.dart';
import '../widgets/your_rank_bar.dart';

/// Regional Influencer Ranking System screen (District, State, Country Top 10).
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
  static const List<({String id, String name})> _featuredCities = [
    (id: 'in.hyd', name: 'Hyderabad'),
    (id: 'in.blr', name: 'Bengaluru'),
    (id: 'in.mum', name: 'Mumbai'),
    (id: 'in.del', name: 'Delhi'),
    (id: 'in.chn', name: 'Chennai'),
    (id: 'in.pun', name: 'Pune'),
    (id: 'in.kol', name: 'Kolkata'),
    (id: 'in.amd', name: 'Ahmedabad'),
  ];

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
              borderRadius: BorderRadius.circular(AppRadius.cardSmall),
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

  Future<void> _openOptInSheet(BuildContext context, ViewerRank viewer) async {
    final cubit = context.read<RankingsCubit>();
    final suggestedId = viewer.suggestedCityId;
    final suggestedName = viewer.suggestedCityName;

    await showAppSheet<void>(
      context: context,
      onTablet: AppSheetOnTablet.dialog,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        final cs = theme.colorScheme;
        return Padding(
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
                'Choose your District to appear on District, State & Country Top 10 boards. '
                'Region changes have a 30-day cooldown to keep leaderboards fair.',
                style: AppTextStyles.dzMeta(theme),
              ),
              const SizedBox(height: AppSpacing.md),
              if (suggestedId.isNotEmpty && suggestedName.isNotEmpty) ...[
                SizedBox(
                  width: double.infinity,
                  child: AppPillButton(
                    label: 'Use $suggestedName (from your area)',
                    onPressed: () async {
                      Navigator.of(sheetCtx).pop();
                      final err = await cubit.optInRegion(suggestedId);
                      if (err != null && context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(err)));
                      }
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
                  for (final city in _featuredCities)
                    ActionChip(
                      label: Text(city.name),
                      backgroundColor: cs.surfaceContainerHigh,
                      onPressed: () async {
                        Navigator.of(sheetCtx).pop();
                        final err = await cubit.optInRegion(city.id);
                        if (err != null && context.mounted) {
                          ScaffoldMessenger.of(context)
                              .showSnackBar(SnackBar(content: Text(err)));
                        }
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
                    onPressed: () async {
                      Navigator.of(sheetCtx).pop();
                      final err = await cubit.clearRegion();
                      if (err != null && context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(err)));
                      }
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
    final isPhone = width < AppBreakpoints.mobile;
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
              child: NestedScrollView(
                floatHeaderSlivers: true,
                headerSliverBuilder: (context, _) => [
                  RankingsHeader(
                    scope: state.scope,
                    category: state.category,
                    onScopeChanged: cubit.setScope,
                    onCategoryChanged: cubit.setCategory,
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
                  child: _buildBody(context, state, entries, selected?.userId),
                ),
              ),
            ),
            SafeArea(
              top: false,
              bottom: !isPhone,
              child: Padding(
                // On phone, clear the floating bottom navigation pill.
                padding: EdgeInsets.only(bottom: isPhone ? 84 : 0),
                child: YourRankBar(
                  viewer: viewer,
                  viewerName: profile.name,
                  viewerAvatarUrl: profile.avatar,
                  submittingRegion: state.submittingRegion,
                  onHostPlan: () => context.push(AppRouter.planNewPath),
                  onOptIn: () {
                    if (viewer.suggestedCityId.isNotEmpty) {
                      cubit.optInRegion(viewer.suggestedCityId);
                    } else {
                      _openOptInSheet(context, viewer);
                    }
                  },
                ),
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

  Widget _buildBody(
    BuildContext context,
    RankingsState state,
    List<LeaderboardEntry> entries,
    String? selectedUserId,
  ) {
    final theme = Theme.of(context);
    if (state.status == RankingsStatus.loading && entries.isEmpty) {
      return const SingleChildScrollView(
        physics: AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.all(AppSpacing.md),
        child: UserListSkeleton(rows: 6),
      );
    }
    if (state.status == RankingsStatus.failed &&
        entries.isEmpty &&
        state.featureOff) {
      return const SingleChildScrollView(
        physics: AlwaysScrollableScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.lg),
          child: AppStateView.featureOff(),
        ),
      );
    }
    if (state.status == RankingsStatus.failed && entries.isEmpty) {
      return SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: AppEmptyView(
            icon: Icons.error_outline_rounded,
            title: 'Unable to load rankings',
            subtitle: state.errorMessage ?? 'Please try again.',
            action: AppPillButton(
              label: 'Retry',
              compact: true,
              onPressed: () =>
                  context.read<RankingsCubit>().load(forceRefresh: true),
            ),
          ),
        ),
      );
    }
    if (entries.isEmpty) {
      return const SingleChildScrollView(
        physics: AlwaysScrollableScrollPhysics(),
        child: Padding(
          padding: EdgeInsets.all(AppSpacing.xl),
          child: AppEmptyView(
            icon: Icons.emoji_events_outlined,
            title: 'No rankings yet',
            subtitle: 'Host a local plan, share videos, or publish posts to claim the #1 spot in your region.',
          ),
        ),
      );
    }

    return CustomScrollView(
      key: PageStorageKey<String>(
        'rankings-${state.scope.name}-${state.category.name}',
      ),
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (state.status == RankingsStatus.failed && state.errorMessage != null)
          SliverToBoxAdapter(
            child: AppNoticeBanner(
              message: state.errorMessage!,
              onRetry: () =>
                  context.read<RankingsCubit>().load(forceRefresh: true),
            ),
          ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Top 10',
                    style: AppTextStyles.dzScreenTitle(theme)
                        .copyWith(fontSize: 26, fontWeight: FontWeight.w800),
                  ),
                ),
                RankingWindowDropdown(
                  window: state.window,
                  onChanged: context.read<RankingsCubit>().setWindow,
                ),
              ],
            ),
          ),
        ),
        SliverList.builder(
          itemCount: entries.length,
          itemBuilder: (context, index) {
            final entry = entries[index];
            return RankRowCard(
              key: ValueKey<String>(entry.userId),
              entry: entry,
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
