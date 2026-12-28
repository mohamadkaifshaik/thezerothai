import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/network/app_exception.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/share/share_links.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/error_message_mapper.dart';
import '../../../../shared/format/ordinal.dart';
import '../../../../shared/format/scheduled_time.dart';
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/post/menus/post_share_menu.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';
import '../../../../shared/widgets/primitives/inputs/app_segmented_choice.dart';
import '../../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../../../shared/widgets/user/user_list_skeleton.dart';
import '../../../beacons/presentation/widgets/cards/beacon_row.dart';
import '../../../beacons/presentation/widgets/cards/plan_card_frame.dart';
import '../../../beacons/presentation/widgets/cards/plan_view_builder.dart';
import '../../../onboarding/data/identity_repository.dart';
import '../../data/rankings_repository.dart';
import '../../domain/ranking_models.dart';
import '../bloc/creator_rank_cubit.dart';
import '../bloc/rankings_cubit.dart';
import '../widgets/place_history.dart';
import '../widgets/rankings_header.dart' show rankingWindowLabel;
import '../widgets/points_rules.dart';
import '../widgets/score_parts.dart';

/// One person's place in their city: where they stand, what earned it, the
/// weeks before (the month) and the plan of theirs to join.
class CreatorRankScreen extends StatelessWidget {
  const CreatorRankScreen({
    super.key,
    required this.handle,
    this.window = RankingWindow.week,
  });

  final String handle;
  final RankingWindow window;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => CreatorRankCubit(
        repository: context.read<RankingsRepository>(),
        window: window,
        userId: () async {
          // The board it was opened from knows them already.
          for (final e
              in context.read<RankingsCubit>().state.data?.entries ??
                  const <LeaderboardEntry>[]) {
            if (e.handle == handle) return e.userId;
          }
          final profile = await context.read<IdentityRepository>().getProfile(
            handle: handle,
          );
          return profile.userId;
        },
      )..load(),
      child: Scaffold(
        body: SafeArea(
          bottom: false,
          child: AppMainColumn(
            child: Column(
              children: [
                AppBackHeader(
                  title: 'Creator rank',
                  onBack: () => context.canPop()
                      ? context.pop()
                      : context.go(AppRouter.rankingsPath),
                ),
                Expanded(
                  child: BlocBuilder<CreatorRankCubit, CreatorRankState>(
                    builder: _body,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(BuildContext context, CreatorRankState state) {
    final cubit = context.read<CreatorRankCubit>();
    final rank = state.rank;
    return ListView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width < AppBreakpoints.mobile
                  ? double.infinity
                  : 260,
            ),
            child: AppSegmentedChoice<RankingWindow>(
              label: 'Period',
              choices: [
                for (final w in RankingWindow.values)
                  (w, rankingWindowLabel(w)),
              ],
              selected: state.window,
              onChanged: cubit.show,
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (rank != null)
          ..._place(context, rank, state.window)
        else if (state.error case final error?)
          _failed(context, error)
        else
          const UserListSkeleton(rows: 4, semanticsLabel: 'Loading the place'),
      ],
    );
  }

  Widget _failed(BuildContext context, AppException error) =>
      error is NotFoundException
      ? AppEmptyView(
          icon: DzIcons.trophy,
          title: "@$handle isn't on the rankings",
          subtitle: 'Only people who chose a city appear there.',
          action: AppPillButton(
            label: 'See the rankings',
            compact: true,
            onPressed: () => context.go(AppRouter.rankingsPath),
          ),
        )
      : AppEmptyView(
          icon: DzIcons.warning,
          title: commonActionErrorMessage(
            error,
            fallback: 'Unable to load this place right now.',
          ),
          action: AppPillButton(
            label: 'Retry',
            compact: true,
            onPressed: () => context.read<CreatorRankCubit>().load(),
          ),
        );

  List<Widget> _place(
    BuildContext context,
    CreatorRank rank,
    RankingWindow window,
  ) {
    final theme = Theme.of(context);
    Widget heading(String text) => Semantics(
      header: true,
      child: Text(text, style: AppTextStyles.dzHeadingS(theme)),
    );
    Widget box(List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppSurface(
        radius: AppRadius.box,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
    final points = rank.breakdown.totalPoints;
    return [
      box([
        _who(context, rank, window),
        const SizedBox(height: AppSpacing.md),
        _actions(context, rank, window),
      ]),
      if (rank.weeks.length > 1)
        box([
          heading('Last ${_words(rank.weeks.length)} weeks'),
          Text(
            'Place in ${rank.regionLabel}, 1st is best',
            style: AppTextStyles.dzMeta(theme),
          ),
          const SizedBox(height: AppSpacing.sm),
          PlaceHistory(weeks: rank.weeks),
        ]),
      box([
        heading(
          points == 0
              ? 'No points ${rankingWindowLabel(window).toLowerCase()} yet'
              : 'What earned ${formatFullCount(points)} points',
        ),
        const SizedBox(height: AppSpacing.smd),
        ScoreParts(breakdown: rank.breakdown),
        const SizedBox(height: AppSpacing.xs),
        const Align(
          alignment: AlignmentDirectional.centerStart,
          child: PointsRulesButton(),
        ),
      ]),
      if (rank.activePlan case final plan?) ...[
        heading('Join in'),
        const SizedBox(height: 10),
        _plan(context, plan),
      ],
    ];
  }

  static String _words(int n) => switch (n) {
    2 => 'two',
    3 => 'three',
    4 => 'four',
    5 => 'five',
    6 => 'six',
    _ => '$n',
  };

  Widget _who(BuildContext context, CreatorRank rank, RankingWindow window) {
    final theme = Theme.of(context);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.35;
    final place = Column(
      crossAxisAlignment: stacked
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        Text(
          formatOrdinal(rank.rank),
          style: TextStyle(
            fontFamily: AppFonts.heading,
            fontSize: phone ? 34 : 42,
            height: 1.1,
            letterSpacing: -1,
            fontWeight: AppTypeTokens.weightDisplay,
            color: context.appColors.accentText,
          ),
        ),
        Text(
          rankingWindowLabel(window).toLowerCase(),
          style: AppTextStyles.dzMeta(theme),
        ),
      ],
    );
    final who = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          rank.displayName,
          style: AppTextStyles.dzHeading(theme).copyWith(
            fontSize: phone ? 22 : 26,
            height: phone ? 27 / 22 : 31 / 26,
          ),
        ),
        Text(
          [
            '@${rank.handle}',
            if (rank.regionLabel.isNotEmpty) rank.regionLabel,
          ].join(', '),
          style: AppTextStyles.dzMeta(theme),
        ),
        if (rank.rank == 0)
          Text(
            'No place ${rankingWindowLabel(window).toLowerCase()} yet',
            style: AppTextStyles.dzMeta(theme),
          ),
      ],
    );
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AppAvatar(
                url: rank.avatarUrl,
                name: rank.displayName,
                radius: phone ? 32 : 40,
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: who),
              if (rank.rank > 0 && !stacked) ...[
                const SizedBox(width: AppSpacing.smd),
                place,
              ],
            ],
          ),
          if (rank.rank > 0 && stacked) place,
        ],
      ),
    );
  }

  Widget _actions(
    BuildContext context,
    CreatorRank rank,
    RankingWindow window,
  ) {
    final links = ShareLinksScope.maybeOf(context);
    return Row(
      spacing: 10,
      children: [
        Expanded(
          child: AppPillButton(
            label: 'View profile',
            stretch: true,
            variant: AppButtonVariant.outline,
            onPressed: () => context.push(AppRouter.profilePath(rank.handle)),
          ),
        ),
        if (links != null)
          Expanded(
            child: Builder(
              builder: (anchor) => AppPillButton(
                label: 'Share rank',
                icon: DzIcons.share,
                stretch: true,
                variant: AppButtonVariant.navy,
                onPressed: () => showPostShareMenu(
                  anchor,
                  url: links.creatorRankUrl(rank.handle, window: window.name),
                  nativeShare: links.nativeShare,
                  anchor: targetRectOf(anchor),
                  title: 'Share creator rank',
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// The plan as every list shows it, once it is read; its name and when
  /// until then, and for a viewer who may not see more.
  Widget _plan(BuildContext context, ActivePlanPreview plan) {
    final theme = Theme.of(context);
    void open() => openPlan(context, plan.beaconId);
    return PlanViewBuilder(
      beaconId: plan.beaconId,
      builder: (context, view, {required loading}) => view != null
          ? BeaconRow(view: view, margin: EdgeInsets.zero, onTap: open)
          : MergeSemantics(
              child: PlanCardFrame(
                onTap: open,
                child: Padding(
                  padding: PlanCardFrame.padding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        formatScheduledTime(plan.startAt),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: context.appColors.accentText,
                          fontWeight: AppTypeTokens.weightUi,
                        ),
                      ),
                      Text(plan.title, style: AppTextStyles.dzCardTitle(theme)),
                      if (plan.venue.isNotEmpty)
                        Text(plan.venue, style: AppTextStyles.dzMeta(theme)),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
