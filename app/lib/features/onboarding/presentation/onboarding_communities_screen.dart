import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../shared/widgets/primitives/feedback/app_snack.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../core/icons/dz_icons.dart';
import '../../../shared/widgets/primitives/buttons/app_ink_well.dart';
import '../../../shared/widgets/primitives/buttons/app_text_action.dart';
import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/communities/v1/communities.pb.dart'
    as communities_pb;
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../shared/widgets/primitives/feedback/app_loading_view.dart';
import '../../../shared/widgets/primitives/layout/app_surface.dart';
import '../../communities/data/communities_repository.dart';
import '../../communities/domain/communities_feature_flag.dart';
import '../../communities/domain/community_look.dart';
import '../../lists/data/home_tabs_repository.dart';
import '../../lists/domain/home_tab_entry.dart';
import '../../lists/domain/lists_feature_flag.dart';
import '../domain/onboarding_steps.dart';
import 'bloc/onboarding_bloc.dart';
import 'bloc/onboarding_event.dart';
import 'widgets/step_page.dart';

/// Maximum number of communities auto-pinned as Home tabs at the end of
/// onboarding so the tab bar starts lively without crowding.
const int kMaxOnboardingPinnedCommunities = 3;

/// Optional final sign-up step ("Make Home yours"): lets new users pick public
/// communities, which become Home tabs, so they never land on an empty feed.
/// People to follow come on Home itself. Always skippable.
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

  HomeTabsRepository? _readHomeTabsRepo() {
    try {
      return context.read<HomeTabsRepository>();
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
    if (_selectedCommunityIds.isEmpty) {
      await _finishAndGoHome();
      return;
    }

    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final communitiesRepo = _readCommunitiesRepo();
      final homeTabsRepo = _readHomeTabsRepo();
      final listsEnabled = featureEnabledSnapshot(context, kFeatureLists);

      final joined = <communities_pb.Community>[];
      final missed = <String>[];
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
            missed.add(byId[id]?.name ?? '');
          }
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
      if (missed.isNotEmpty && messenger.mounted) {
        final what = missed.length == 1 && missed.single.isNotEmpty
            ? missed.single
            : '${missed.length} communities';
        messenger.showAppSnack(
          "Couldn't join $what. You can join from Communities.",
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final phone = width < AppBreakpoints.mobile;
    final picked = _selectedCommunityIds.length;
    return StepPage(
      step: OnboardingStep.communities,
      enabledFeatures: context.read<OnboardingBloc?>()?.state.enabledFeatures,
      title: 'Make Home yours',
      message:
          'Pick as many communities as you like. The first '
          '$kMaxOnboardingPinnedCommunities become tabs on Home.',
      width: 840,
      topAction: AppTextAction(
        label: 'Skip',
        onPressed: _saving ? null : _finishAndGoHome,
      ),
      action: AppPillButton(
        label: picked == 0 ? 'Go to Home' : 'Join $picked and go to Home',
        size: AppButtonSize.large,
        busy: _saving,
        onPressed: _saving ? null : () => unawaited(_submit()),
      ),
      body: switch (_loadError) {
        _ when _loading => const AppLoadingView(
          label: 'Loading communities',
          rows: 4,
        ),
        _? => _Note(
          'Could not load communities right now. You can retry or skip to '
          'Home.',
          onRetry: () => unawaited(_load()),
        ),
        _ when _communities.isEmpty => const _Note(
          'Communities will show up here as soon as they open. You can explore '
          'and pin tabs anytime from Home.',
        ),
        // Names stay whole: large text gets the whole width.
        _ when phone && MediaQuery.textScalerOf(context).scale(1) > 1.3 =>
          _grid(1),
        _ => _grid(phone ? 2 : 3),
      },
    );
  }

  /// Rows of [columns] cards, each as tall as its tallest.
  Widget _grid(int columns) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      for (var i = 0; i < _communities.length; i += columns)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              for (var j = i; j < i + columns; j++)
                Expanded(
                  child: j >= _communities.length
                      ? const SizedBox.shrink()
                      : _CommunityCard(
                          community: _communities[j],
                          selected: _selectedCommunityIds.contains(
                            _communities[j].communityId,
                          ),
                          onTap: () =>
                              _toggleCommunity(_communities[j].communityId),
                        ),
                ),
            ],
          ),
        ),
    ],
  );
}

/// A community to pick: its photo or drawing, its name and how many are in it.
class _CommunityCard extends StatelessWidget {
  const _CommunityCard({
    required this.community,
    required this.selected,
    required this.onTap,
  });

  final communities_pb.Community community;
  final bool selected;
  final VoidCallback onTap;

  static const double _cover = 72;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = context.appColors.accentText;
    final members = communityMembersText(community);
    return Semantics(
      button: true,
      selected: selected,
      label: '${community.name}, $members',
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: colors.surfaceContainer,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.card),
          side: BorderSide(
            color: selected ? accent : context.appColors.controlBorder,
            width: selected ? 2 : 1,
          ),
        ),
        child: AppInkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: onTap,
          focusOutset: AppFocusEdge.insideBorder,
          child: Stack(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: _cover,
                    child: AppScene(communityScene(community)),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.smd,
                      10,
                      AppSpacing.smd,
                      AppSpacing.smd,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(community.name, style: theme.textTheme.titleSmall),
                        Text(
                          members,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              PositionedDirectional(
                top: 8,
                end: 8,
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    // On a drawing, so the same in both themes.
                    color: selected ? AppPalette.tealText : AppPalette.white,
                    border: selected
                        ? null
                        : Border.all(
                            color: AppPalette.uiBorderOnLight,
                            width: 2,
                          ),
                  ),
                  child: selected
                      ? const DzIcon(
                          DzIcons.check,
                          size: 17,
                          strokeWidth: 2.8,
                          color: AppPalette.white,
                        )
                      : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Nothing to pick, and why.
class _Note extends StatelessWidget {
  const _Note(this.text, {this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => AppSurface(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: Theme.of(context).textTheme.bodyMedium),
        if (onRetry != null)
          AppPillButton(
            label: 'Retry',
            variant: AppButtonVariant.text,
            onPressed: onRetry,
          ),
      ],
    ),
  );
}
