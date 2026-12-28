import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/shell/context_pane.dart';
import '../../../../shared/format/ordinal.dart';
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../domain/ranking_models.dart';
import '../bloc/rankings_cubit.dart';
import '../bloc/rankings_state.dart';
import '../region_flow.dart';
import 'points_rules.dart';

typedef _Place = ({String title, String line, bool joined});

/// The viewer's place on the board shown, and what the next step takes.
_Place _placeOf(ViewerRank viewer) {
  if (!viewer.optedIn) {
    return (
      title: 'Appear on these boards',
      line: 'Choose your city. You can leave any time.',
      joined: false,
    );
  }
  final where = viewer.regionLabel;
  if (viewer.rank <= 0) {
    return (
      title: 'No place in $where yet',
      line: viewer.totalPoints > 0
          ? 'A place needs responses from $kPeopleForPlace people.'
          : 'Each check-in at your plan is $kPlanCheckInPoints points.',
      joined: true,
    );
  }
  return (
    title: '${formatOrdinal(viewer.rank)} in $where',
    line: 'Host a plan to climb',
    joined: true,
  );
}

typedef _Self = ({String name, String handle, String avatar});

_Self _selfOf(BuildContext context) =>
    context.select<OnboardingBloc?, _Self>((bloc) {
      final p = bloc?.state.profile;
      final name = p?.displayName ?? '';
      return (
        name: name.isEmpty ? (p?.handle ?? '') : name,
        handle: p?.handle ?? '',
        avatar: p?.avatarThumbUrl ?? '',
      );
    });

/// Opens the viewer's own page; null while they have no place.
VoidCallback? _openOwn(
  BuildContext context,
  ViewerRank viewer,
  String handle,
  RankingWindow window,
) => viewer.rank <= 0 || handle.isEmpty
    ? null
    : () =>
          context.push(AppRouter.creatorRankPath(handle, window: window.name));

Widget _button(
  BuildContext context,
  RankingsState state,
  ViewerRank viewer, {
  AppButtonVariant variant = AppButtonVariant.primary,
  bool stretch = false,
}) => viewer.optedIn
    ? AppPillButton(
        label: stretch
            ? 'Host a plan, $kPlanCheckInPoints points'
            : 'Host a plan',
        compact: true,
        stretch: stretch,
        variant: variant,
        onPressed: () => context.push(AppRouter.planNewPath),
      )
    : AppPillButton(
        label: 'Choose your city',
        compact: true,
        stretch: stretch,
        variant: variant,
        busy: state.submittingRegion,
        onPressed: state.submittingRegion
            ? null
            : () => showRankingRegionSheet(context, viewer),
      );

/// The viewer's place under a board, always in view, where no side column
/// has it.
class YourPlaceBar extends StatelessWidget {
  const YourPlaceBar({super.key});

  @override
  Widget build(BuildContext context) {
    final self = _selfOf(context);
    return BlocBuilder<RankingsCubit, RankingsState>(
      builder: (context, state) {
        final viewer = state.data?.viewerRank;
        if (viewer == null) return const SizedBox.shrink();
        final place = _placeOf(viewer);
        final open = _openOwn(context, viewer, self.handle, state.window);
        final text = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              place.title,
              style: const TextStyle(
                fontFamily: AppFonts.body,
                fontSize: AppFontSize.body,
                height: 20 / 15,
                fontWeight: AppTypeTokens.weightUi,
                color: AppPalette.pearl,
              ),
            ),
            Text(
              place.line,
              style: const TextStyle(
                fontFamily: AppFonts.body,
                fontSize: AppFontSize.small,
                height: 18 / 13,
                color: AppPalette.mutedOnDark,
              ),
            ),
          ],
        );
        final button = _button(context, state, viewer);
        // At large text the button moves under the text.
        final stacked = MediaQuery.textScalerOf(context).scale(1) > 1.35;
        return DecoratedBox(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: context.appColors.hairline)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.smd,
              10,
              AppSpacing.smd,
              14,
            ),
            child: Material(
              color: Theme.of(context).brightness == Brightness.dark
                  ? Theme.of(context).colorScheme.surfaceContainerHigh
                  : AppPalette.navy,
              borderRadius: BorderRadius.circular(AppRadius.box),
              clipBehavior: Clip.antiAlias,
              child: AppInkWell(
                borderRadius: BorderRadius.circular(AppRadius.box),
                onTap: open,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.smd,
                    vertical: 10,
                  ),
                  child: Flex(
                    direction: stacked ? Axis.vertical : Axis.horizontal,
                    mainAxisSize: MainAxisSize.min,
                    spacing: 12,
                    children: [
                      if (place.joined && !stacked)
                        AppAvatar(
                          url: self.avatar,
                          name: self.name,
                          radius: 20,
                        ),
                      if (stacked) text else Expanded(child: text),
                      button,
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The same beside a board, in the shell's side column.
class YourPlaceCard extends StatelessWidget {
  const YourPlaceCard({super.key});

  @override
  Widget build(BuildContext context) {
    final self = _selfOf(context);
    final theme = Theme.of(context);
    return BlocBuilder<RankingsCubit, RankingsState>(
      builder: (context, state) {
        final viewer = state.data?.viewerRank;
        if (viewer == null) return const SizedBox.shrink();
        final place = _placeOf(viewer);
        final placed = viewer.optedIn && viewer.rank > 0;
        final note = AppTextStyles.dzMeta(theme);
        return ContextPaneCard(
          title: 'Your place',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              AppInkWell(
                onTap: _openOwn(context, viewer, self.handle, state.window),
                borderRadius: BorderRadius.circular(AppRadius.field),
                child: Row(
                  spacing: 12,
                  children: [
                    if (place.joined)
                      AppAvatar(url: self.avatar, name: self.name, radius: 22),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            placed ? formatOrdinal(viewer.rank) : place.title,
                            style: placed
                                ? AppTextStyles.dzRowTitle(theme).copyWith(
                                    fontSize: AppFontSize.heading,
                                    height: 25 / 20,
                                    fontWeight: AppTypeTokens.weightDisplay,
                                  )
                                : AppTextStyles.dzRowTitle(theme),
                          ),
                          Text(
                            placed
                                ? '${formatFullCount(viewer.totalPoints)} points'
                                : place.line,
                            style: note,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              _button(
                context,
                state,
                viewer,
                variant: AppButtonVariant.navy,
                stretch: true,
              ),
              Text(
                viewer.optedIn
                    ? 'Points come from plans, posts, videos and articles '
                          'people respond to.'
                    : 'After you choose, changing your city has a 30-day '
                          'wait.',
                style: note,
              ),
            ],
          ),
        );
      },
    );
  }
}
