import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../domain/community_look.dart';
import 'community_avatar.dart';

/// The viewer's communities as cards in a row that scrolls sideways, each with
/// what is new in it.
class MyCommunitiesRow extends StatelessWidget {
  const MyCommunitiesRow({
    super.key,
    required this.communities,
    required this.onOpen,
  });

  final List<pb.Community> communities;
  final ValueChanged<pb.Community> onOpen;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.smd,
        children: [
          for (final community in communities)
            _Card(
              key: ValueKey('mine-${community.communityId}'),
              community: community,
              onTap: () => onOpen(community),
            ),
        ],
      ),
    ),
  );
}

class _Card extends StatelessWidget {
  const _Card({super.key, required this.community, required this.onTap});

  final pb.Community community;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final news = communityNews(community);
    final line = news ?? communityMembersText(community);
    return SizedBox(
      // Wider at large text, so that a long word stays whole.
      width:
          AppCommunitiesLayout.cardWidth *
          (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(1, 1.6),
      child: Semantics(
        button: true,
        label: '${community.name}, $line',
        excludeSemantics: true,
        onTap: onTap,
        child: AppSurface(
          padding: EdgeInsets.zero,
          radius: AppRadius.box,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.box - 1),
            child: Material(
              type: MaterialType.transparency,
              child: AppInkWell(
                onTap: onTap,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: AppCommunitiesLayout.cardPicture,
                      child: CommunityPicture(
                        url: community.avatarUrl,
                        scene: communityScene(community),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.smd,
                        9,
                        AppSpacing.smd,
                        AppSpacing.smd,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            community.name,
                            style: AppTextStyles.dzRowTitleS(theme),
                          ),
                          Text(
                            line,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: news == null
                                  ? theme.colorScheme.onSurfaceVariant
                                  : context.appColors.accentText,
                              fontWeight: news == null
                                  ? null
                                  : AppTypeTokens.weightLabel,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
