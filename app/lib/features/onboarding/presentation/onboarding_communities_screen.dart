import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/communities/v1/communities.pb.dart' as communities_pb;
import '../../../gen/dzeroth/graph/v1/graph.pb.dart' as graph_pb;
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_avatar.dart';
import '../../communities/data/communities_repository.dart';
import '../../communities/domain/communities_feature_flag.dart';
import '../../graph/data/graph_repository.dart';
import '../../graph/presentation/bloc/suggestions_cubit.dart';
import '../../graph/presentation/bloc/suggestions_state.dart';
import '../../graph/presentation/graph_feature_flags.dart';
import '../../lists/data/home_tabs_repository.dart';
import '../../lists/domain/home_tab_entry.dart';
import '../../lists/domain/lists_feature_flag.dart';
import '../domain/onboarding_steps.dart';
import 'bloc/onboarding_bloc.dart';
import 'bloc/onboarding_event.dart';

/// Maximum number of communities auto-pinned as Home tabs at the end of
/// onboarding so the tab bar starts lively without crowding.
const int kMaxOnboardingPinnedCommunities = 3;

/// Optional final sign-up step ("Make Home yours"): lets new users pick public
/// communities (auto-pinned as Home tabs) and optional people to follow so they
/// never land on an empty feed. Always skippable.
class OnboardingCommunitiesScreen extends StatefulWidget {
  const OnboardingCommunitiesScreen({super.key, Uuid? uuid})
    : _uuid = uuid ?? const Uuid();

  final Uuid _uuid;

  @override
  State<OnboardingCommunitiesScreen> createState() =>
      _OnboardingCommunitiesScreenState();
}

class _OnboardingCommunitiesScreenState
    extends State<OnboardingCommunitiesScreen> {
  final Set<String> _selectedCommunityIds = <String>{};
  final Set<String> _selectedUserIds = <String>{};

  List<communities_pb.Community> _communities = const [];
  bool _loading = true;
  bool _saving = false;
  AppException? _loadError;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  CommunitiesRepository? _readCommunitiesRepo() {
    try {
      return context.read<CommunitiesRepository>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  GraphRepository? _readGraphRepo() {
    try {
      return context.read<GraphRepository>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  HomeTabsRepository? _readHomeTabsRepo() {
    try {
      return context.read<HomeTabsRepository>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  SuggestionsCubit? _readSuggestionsCubit() {
    try {
      return context.read<SuggestionsCubit>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _load() async {
    final bloc = context.read<OnboardingBloc?>();
    final enabled = bloc?.state.enabledFeatures ?? const <String>{};
    if (!enabled.contains(kFeatureCommunities)) {
      scheduleMicrotask(_finishAndGoHome);
      return;
    }

    final uid = bloc?.state.profile?.userId;
    final suggestionsCubit = _readSuggestionsCubit();
    if (uid != null &&
        uid.isNotEmpty &&
        suggestionsCubit != null &&
        isFollowSuggestionsEnabled(context)) {
      unawaited(suggestionsCubit.ensureLoaded(uid));
    }

    final repo = _readCommunitiesRepo();
    if (repo == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }

    if (mounted) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final page = await repo.listCommunities(pageSize: 12);
      if (!mounted) return;
      final publicOnly = [
        for (final c in page.communities)
          if (c.visibility !=
              communities_pb.CommunityVisibility.COMMUNITY_VISIBILITY_PRIVATE)
            c,
      ];
      setState(() {
        _communities = publicOnly;
        _loading = false;
      });
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e;
        _loading = false;
      });
    }
  }

  void _toggleCommunity(String communityId) {
    if (_saving) return;
    setState(() {
      if (!_selectedCommunityIds.remove(communityId)) {
        _selectedCommunityIds.add(communityId);
      }
    });
  }

  void _toggleUser(String userId) {
    if (_saving) return;
    setState(() {
      if (!_selectedUserIds.remove(userId)) {
        _selectedUserIds.add(userId);
      }
    });
  }

  Future<void> _finishAndGoHome() async {
    final bloc = context.read<OnboardingBloc?>();
    if (bloc != null) {
      final pending = bloc.state.communitiesStepPending;
      bloc.add(const OnboardingCommunitiesStepFinished());
      if (pending) {
        await bloc.stream
            .firstWhere((s) => !s.communitiesStepPending)
            .timeout(const Duration(seconds: 2), onTimeout: () => bloc.state);
      }
    }
    if (mounted) context.go(AppRouter.homePath);
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (_selectedCommunityIds.isEmpty && _selectedUserIds.isEmpty) {
      await _finishAndGoHome();
      return;
    }

    setState(() => _saving = true);
    try {
      final communitiesRepo = _readCommunitiesRepo();
      final graphRepo = _readGraphRepo();
      final homeTabsRepo = _readHomeTabsRepo();
      final bloc = context.read<OnboardingBloc?>();
      final listsEnabled = featureEnabledSnapshot(context, kFeatureLists);

      final joined = <communities_pb.Community>[];
      if (communitiesRepo != null) {
        final byId = {for (final c in _communities) c.communityId: c};
        for (final id in _selectedCommunityIds) {
          try {
            final community = await communitiesRepo.joinCommunity(
              idempotencyKey: widget._uuid.v4(),
              communityId: id,
            );
            joined.add(community);
          } on AppException {
            // Keep going so one transient failure never traps sign-up.
            final fallback = byId[id];
            if (fallback != null) joined.add(fallback);
          }
        }
      }

      if (graphRepo != null && _selectedUserIds.isNotEmpty) {
        var followedCount = 0;
        for (final uid in _selectedUserIds) {
          try {
            await graphRepo.follow(
              userId: uid,
              idempotencyKey: widget._uuid.v4(),
            );
            followedCount++;
          } on AppException {
            // Best-effort during onboarding.
          }
        }
        if (followedCount > 0 && bloc != null) {
          bloc.add(OnboardingFollowingCountAdjusted(followedCount));
        }
      }

      if (listsEnabled && homeTabsRepo != null && joined.isNotEmpty) {
        final existing = homeTabsRepo.tabs;
        final next = <HomeTabEntry>[...existing];
        var pinnedNow = 0;
        for (final c in joined) {
          if (pinnedNow >= kMaxOnboardingPinnedCommunities) break;
          if (next.length >= kMaxPinnedHomeTabs) break;
          final already = next.any(
            (t) => t.kind == HomeTabKind.community && t.id == c.communityId,
          );
          if (already) continue;
          homeTabsRepo.noteCommunityInfo(c);
          next.add(
            HomeTabEntry(
              kind: HomeTabKind.community,
              id: c.communityId,
              title: c.name,
            ),
          );
          pinnedNow++;
        }
        if (next.length > existing.length) {
          try {
            await homeTabsRepo.setTabs(next);
            homeTabsRepo.selectFirstPinnedNext();
          } on AppException {
            // Communities are already joined; Home still works without pinning.
          }
        }
      }

      if (!mounted) return;
      await _finishAndGoHome();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final appColors = theme.extension<AppColors>() ?? AppColors.light;
    final bloc = context.read<OnboardingBloc?>();
    final step = onboardingStepPosition(
      OnboardingStep.communities,
      enabledFeatures: bloc?.state.enabledFeatures,
    );
    final suggestionsCubit = _readSuggestionsCubit();
    final showPeople =
        suggestionsCubit != null && isFollowSuggestionsEnabled(context);

    final selectedTotal =
        _selectedCommunityIds.length + _selectedUserIds.length;
    final primaryLabel = selectedTotal == 0
        ? 'Continue to Home'
        : 'Join $selectedTotal & continue';

    return Scaffold(
      backgroundColor: colors.surface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          label: 'Step ${step.position} of ${step.total}',
                          child: Row(
                            spacing: 6,
                            children: [
                              for (var i = 0; i < step.total; i++)
                                Expanded(
                                  child: Container(
                                    height: 5,
                                    decoration: BoxDecoration(
                                      color: i < step.position
                                          ? AppPalette.teal
                                          : colors.outlineVariant,
                                      borderRadius: BorderRadius.circular(AppRadius.pill),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ExcludeSemantics(
                        child: Text(
                          '${step.position} of ${step.total}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      TextButton(
                        onPressed: _saving ? null : _finishAndGoHome,
                        child: const Text('Skip'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    children: [
                      Text(
                        'MAKE HOME YOURS',
                        style: AppTextStyles.dzEyebrow(theme),
                      ),
                      const SizedBox(height: 8),
                      Text.rich(
                        TextSpan(
                          style: AppTextStyles.dzHeadlineL(theme),
                          children: [
                            const TextSpan(text: 'Pick spaces you want in '),
                            TextSpan(
                              text: 'your feed',
                              style: AppTextStyles.dzHeadlineL(
                                theme,
                              ).copyWith(color: appColors.accentText),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'No black-box algorithm. Communities you pick are pinned as tabs on Home so you start with real conversations.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (_loadError != null)
                        _LoadErrorCard(
                          onRetry: () => unawaited(_load()),
                        )
                      else if (_communities.isNotEmpty) ...[
                        Text(
                          'COMMUNITIES',
                          style: AppTextStyles.dzSectionCaps(theme),
                        ),
                        const SizedBox(height: 10),
                        for (final community in _communities) ...[
                          _CommunityPickTile(
                            community: community,
                            selected: _selectedCommunityIds.contains(
                              community.communityId,
                            ),
                            onTap: () => _toggleCommunity(community.communityId),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ] else ...[
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainer,
                            borderRadius: BorderRadius.circular(AppRadius.card),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                          child: Text(
                            'Communities will show up here as soon as they open. You can explore and pin tabs anytime from Home.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                      if (showPeople)
                        BlocBuilder<SuggestionsCubit, SuggestionsState>(
                          builder: (context, suggestionsState) {
                            if (suggestionsState.items.isEmpty) {
                              return const SizedBox.shrink();
                            }
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(height: 16),
                                Text(
                                  'PEOPLE TO FOLLOW',
                                  style: AppTextStyles.dzSectionCaps(theme),
                                ),
                                const SizedBox(height: 10),
                                for (final item
                                    in suggestionsState.items.take(5)) ...[
                                  _PersonPickTile(
                                    item: item,
                                    selected: _selectedUserIds.contains(
                                      item.user.userId,
                                    ),
                                    onTap: () => _toggleUser(item.user.userId),
                                  ),
                                  const SizedBox(height: 8),
                                ],
                              ],
                            );
                          },
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    border: Border(top: BorderSide(color: appColors.hairline)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppPillButton(
                        label: primaryLabel,
                        size: AppButtonSize.large,
                        busy: _saving,
                        onPressed: _saving ? null : () => unawaited(_submit()),
                      ),
                      if (_selectedCommunityIds.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Up to $kMaxOnboardingPinnedCommunities communities will be pinned to your Home tabs.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CommunityPickTile extends StatelessWidget {
  const _CommunityPickTile({
    required this.community,
    required this.selected,
    required this.onTap,
  });

  final communities_pb.Community community;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final appColors = theme.extension<AppColors>() ?? AppColors.light;
    final count = community.memberCount.toInt();
    final membersLabel = count == 1 ? '1 member' : '$count members';

    return Semantics(
      button: true,
      selected: selected,
      label: '${community.name}, $membersLabel',
      child: Material(
        color: selected
            ? colors.primaryContainer.withValues(alpha: 0.45)
            : colors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                color: selected
                    ? appColors.selectedIndicator
                    : colors.outlineVariant,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppAvatar(
                  url: community.avatarThumbUrl.isNotEmpty
                      ? community.avatarThumbUrl
                      : community.avatarUrl,
                  name: community.name,
                  radius: 22,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        community.name,
                        style: AppTextStyles.dzRowTitleS(theme),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (community.description.trim().isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          community.description.trim(),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        membersLabel,
                        style: AppTextStyles.dzFootnote(theme),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 28,
                  height: 28,
                  margin: const EdgeInsets.only(top: 6),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected
                        ? appColors.selectedIndicator
                        : Colors.transparent,
                    border: Border.all(
                      color: selected
                          ? appColors.selectedIndicator
                          : colors.outline,
                      width: 2,
                    ),
                  ),
                  child: selected
                      ? Icon(Icons.check, size: 16, color: colors.onPrimary)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PersonPickTile extends StatelessWidget {
  const _PersonPickTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  final graph_pb.UserListItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final appColors = theme.extension<AppColors>() ?? AppColors.light;
    final user = item.user;
    final name = user.displayName.trim().isNotEmpty
        ? user.displayName.trim()
        : '@${user.handle}';

    return Semantics(
      button: true,
      selected: selected,
      label: '$name, @${user.handle}',
      child: Material(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.card),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.card),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(
                color: selected
                    ? appColors.selectedIndicator
                    : colors.outlineVariant,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                AppAvatar(
                  url: user.avatarUrl,
                  name: name,
                  radius: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: AppTextStyles.dzRowTitleS(theme),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '@${user.handle}',
                        style: AppTextStyles.dzSubtitle(theme),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? appColors.selectedIndicator
                        : colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    selected ? 'Following' : 'Follow',
                    style: AppTextStyles.dzButtonS(theme).copyWith(
                      color: selected ? colors.onPrimary : colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadErrorCard extends StatelessWidget {
  const _LoadErrorCard({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Could not load communities right now. You can retry or skip to Home.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
