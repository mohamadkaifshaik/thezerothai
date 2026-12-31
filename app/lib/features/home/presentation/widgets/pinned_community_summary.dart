import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart'
    show Community, CommunityStatus;
import '../../../../shared/format/view_count.dart';
import '../../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../communities/data/communities_repository.dart';
import '../../../communities/domain/community_role.dart';
import '../../../communities/presentation/bloc/community_detail_cubit.dart';
import '../../../communities/presentation/bloc/community_detail_state.dart';
import '../../../communities/presentation/communities_error_messages.dart';
import '../../../communities/presentation/widgets/community_header.dart';
import '../../../communities/presentation/widgets/community_join_control.dart';
import '../../../communities/domain/community_look.dart';
import '../../../lists/data/home_tabs_repository.dart';

/// The compact membership card for a Community pinned to Home.
class PinnedCommunitySummary extends StatelessWidget {
  const PinnedCommunitySummary({
    super.key,
    required this.communityId,
    required this.communities,
    required this.tabs,
  });

  final String communityId;
  final CommunitiesRepository communities;
  final HomeTabsRepository tabs;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => CommunityDetailCubit(
      communityId: communityId,
      communities: communities,
      tabs: tabs,
    )..load(),
    child: BlocBuilder<CommunityDetailCubit, CommunityDetailState>(
      builder: (context, state) {
        final community = state.community;
        if (community == null ||
            state.status == CommunityDetailStatus.unavailable) {
          return const SizedBox.shrink();
        }
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final light = theme.brightness == Brightness.light;
        final count = community.memberCount.toInt();
        final members = count < 1000
            ? communityMembersText(community)
            : '${formatCompactCount(count)} members';
        final join = CommunityHeader.joinStateOf(state);
        final open =
            community.status != CommunityStatus.COMMUNITY_STATUS_ARCHIVED;
        return Container(
          margin: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.smd,
            AppSpacing.md,
            0,
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: AppSpacing.smd,
          ),
          decoration: BoxDecoration(
            color: light ? AppPalette.white : colors.surfaceContainer,
            border: Border.all(
              color: light
                  ? AppPalette.lightContainerHighest
                  : colors.outlineVariant,
            ),
            borderRadius: BorderRadius.circular(AppRadius.card),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: context.appColors.tealTint,
                  borderRadius: BorderRadius.circular(AppRadius.thumb),
                ),
                child: ExcludeSemantics(
                  child: Text(
                    community.name.characters.take(1).toString(),
                    style: AppTextStyles.dzMonogram(theme).copyWith(
                      fontSize: AppFontSize.subheading,
                      fontStyle: FontStyle.normal,
                      color: context.appColors.accentText,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.smd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      community.name,
                      style: AppTextStyles.dzRowTitle(theme),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(members, style: AppTextStyles.dzMeta(theme)),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.smd),
              CommunityJoinControl(
                state: join,
                name: community.name,
                busy: state.joinBusy,
                compact: true,
                onJoin: open ? () => _join(context) : null,
                onLeave: community.role.isOwner
                    ? null
                    : () => _leave(context, community),
              ),
            ],
          ),
        );
      },
    ),
  );

  Future<void> _join(BuildContext context) =>
      _report(context, context.read<CommunityDetailCubit>().join());

  Future<void> _leave(BuildContext context, Community community) async {
    final detail = context.read<CommunityDetailCubit>();
    final confirmed = await confirmLeaveCommunity(
      context,
      name: community.name,
      withdraw: community.role == CommunityRole.requested,
    );
    if (!confirmed || !context.mounted) return;
    await _report(context, detail.leave());
  }

  Future<void> _report(
    BuildContext context,
    Future<AppException?> change,
  ) async {
    final error = await change;
    if (error != null && context.mounted) {
      showAppSnack(context, communitiesErrorMessage(error));
    }
  }
}
