import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart'
    show CommunityStatus;
import '../../../../shared/widgets/primitives/overlays/app_alert_confirm.dart';
import '../../../communities/data/communities_repository.dart';
import '../../../communities/domain/community_role.dart';
import '../../../communities/presentation/bloc/community_detail_cubit.dart';
import '../../../communities/presentation/bloc/community_detail_state.dart';
import '../../../communities/presentation/communities_error_messages.dart';
import '../../../communities/presentation/widgets/community_header.dart';
import '../../../communities/presentation/widgets/community_join_control.dart';
import '../../../communities/presentation/widgets/community_row.dart';
import '../../../lists/data/home_tabs_repository.dart';
import '../../../../core/widgets/states/app_tap_area.dart';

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
            ? communityMemberCountLabel(community)
            : '${NumberFormat.compact(locale: Localizations.localeOf(context).toString()).format(count)} members';
        final join = CommunityHeader.joinStateOf(state);
        final joined = join == CommunityJoinState.joined;
        final canChange = joined
            ? !community.role.isOwner
            : community.status != CommunityStatus.COMMUNITY_STATUS_ARCHIVED;
        return Container(
          margin: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.smd,
            AppSpacing.md,
            0,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: light ? AppPalette.white : colors.surfaceContainer,
            border: Border.all(
              color: light
                  ? AppPalette.lightContainerHighest
                  : colors.outlineVariant,
            ),
            borderRadius: BorderRadius.circular(AppRadius.cardSmall),
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: light
                      ? AppPalette.communityIconTileLight
                      : colors.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: ExcludeSemantics(
                  child: Text(
                    community.name.characters.take(1).toString(),
                    style: AppTextStyles.dzMonogram(theme).copyWith(
                      fontSize: 18,
                      fontStyle: FontStyle.normal,
                      color: light ? colors.primary : colors.onPrimaryContainer,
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
              if (join == CommunityJoinState.banned)
                CommunityJoinControl(
                  state: join,
                  name: community.name,
                  compact: true,
                )
              else
                Semantics(
                  label: joined
                      ? 'Joined ${community.name}'
                      : 'Join ${community.name}',
                  button: true,
                  enabled: canChange && !state.joinBusy,
                  onTap: canChange && !state.joinBusy
                      ? () => _changeMembership(context, community.name, joined)
                      : null,
                  excludeSemantics: true,
                  child: AppTapArea(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 36),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: const StadiumBorder(),
                        side: BorderSide(
                          color: joined
                              ? (light
                                    ? AppPalette.mutedOnDark
                                    : colors.outline)
                              : colors.onSurface,
                        ),
                        backgroundColor: joined ? null : colors.onSurface,
                        disabledBackgroundColor: joined
                            ? null
                            : colors.onSurface,
                        foregroundColor: joined
                            ? colors.onSurface
                            : colors.surface,
                        disabledForegroundColor: joined
                            ? colors.onSurface
                            : colors.surface,
                        textStyle: AppTextStyles.dzButtonS(theme),
                      ),
                      onPressed: canChange && !state.joinBusy
                          ? () => _changeMembership(
                              context,
                              community.name,
                              joined,
                            )
                          : null,
                      child: Text(joined ? 'Joined' : 'Join'),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
  );

  Future<void> _changeMembership(
    BuildContext context,
    String name,
    bool joined,
  ) async {
    final detail = context.read<CommunityDetailCubit>();
    if (joined) {
      final confirmed = await showAppAlertConfirm(
        context,
        title: 'Leave $name?',
        message: 'Its posts will stop showing up in your Communities.',
        confirmLabel: 'Leave',
      );
      if (!confirmed || !context.mounted) return;
    }
    final error = joined ? await detail.leave() : await detail.join();
    if (error != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(communitiesErrorMessage(error))));
    }
  }
}
