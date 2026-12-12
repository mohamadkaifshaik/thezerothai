import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../shared/format/joined_date.dart';
import '../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../../shared/widgets/primitives/layout/app_card.dart';
import '../../../shared/widgets/primitives/layout/app_main_column.dart';
import '../../creator_insights/domain/creator_insights_feature_flag.dart';
import '../../creator_insights/presentation/widgets/insights_panel.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import '../../onboarding/presentation/bloc/onboarding_state.dart';

/// Creator analytics when enabled, with an account overview for accounts
/// that do not have access to Creator Insights. Nothing here promises a
/// feature that does not exist yet (owner decision Q2).
class CreatorStudioScreen extends StatelessWidget {
  const CreatorStudioScreen({super.key});

  static const title = 'Creator Studio';
  static const intro = 'Your account at a glance.';
  static const footnote = 'Counts are as of your last refresh.';

  static void _back(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouter.homePath);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Until GetMe answers, the flags are unknown: a neutral skeleton, so the
    // page does not draw the account overview and then flip to insights.
    final pending = context.select<OnboardingBloc, bool>(
      (bloc) => bloc.state.featuresPending,
    );
    if (pending) return const _PendingPage();
    if (isFeatureEnabled(context, kFeatureCreatorInsights)) {
      return const _InsightsPage();
    }
    final theme = Theme.of(context);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final side = EdgeInsets.symmetric(
      horizontal: phone
          ? AppStudioLayout.pagePaddingPhone
          : AppStudioLayout.pagePaddingWide,
    );
    return AppMainColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(
            title: title,
            verticalPadding: phone ? 14 : AppSpacing.sm,
            subtitle: phone ? null : 'Your account',
            onBack: () => _back(context),
          ),
          Expanded(
            child: SingleChildScrollView(
              // The floating bar's inset.
              padding: EdgeInsets.only(
                top: AppSpacing.md,
                bottom: AppSpacing.lg + MediaQuery.paddingOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: side,
                    child: _Headline(phone: phone),
                  ),
                  Padding(
                    padding: side.copyWith(top: AppSpacing.sm),
                    child: Text(intro, style: muted),
                  ),
                  BlocSelector<
                    OnboardingBloc,
                    OnboardingState,
                    identity.Profile?
                  >(
                    selector: (state) => state.profile,
                    builder: (context, profile) => profile == null
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: side.copyWith(
                              top: AppSpacing.md,
                              bottom: AppSpacing.md,
                            ),
                            child: _AccountStats(
                              profile: profile,
                              phone: phone,
                            ),
                          ),
                  ),
                  Padding(
                    padding: side,
                    child: Text(footnote, style: muted),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The page while the feature flags are unknown: the header and grey blocks,
/// with nothing that belongs to either the overview or the insights.
class _PendingPage extends StatelessWidget {
  const _PendingPage();

  static const skeletonKey = ValueKey('creator-studio-pending');

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return AppMainColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppBackHeader(
            title: CreatorStudioScreen.title,
            verticalPadding: phone ? 14 : AppSpacing.sm,
            onBack: () => CreatorStudioScreen._back(context),
          ),
          Padding(
            key: skeletonKey,
            padding: EdgeInsets.symmetric(
              horizontal: phone
                  ? AppStudioLayout.pagePaddingPhone
                  : AppStudioLayout.pagePaddingWide,
              vertical: AppSpacing.md,
            ),
            child: const AppSkeletonScope(
              semanticsLabel: 'Loading Creator Studio',
              child: Column(
                children: [
                  AppSkeletonBlock(height: 84, radius: AppRadius.card),
                  SizedBox(height: AppStudioLayout.statGap),
                  AppSkeletonBlock(height: 84, radius: AppRadius.card),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InsightsPage extends StatelessWidget {
  const _InsightsPage();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return InsightsScope(
      child: AppMainColumn(
        showVerticalBorders: false,
        child: ColoredBox(
          color: colors.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppFullBleed(
                interactive: true,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: Theme.of(context).brightness == Brightness.light
                            ? AppPalette.lightContainerHighest
                            : colors.outlineVariant,
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 16, 12, 17),
                    child: Row(
                      spacing: 6,
                      children: [
                        IconButton(
                          tooltip: 'Back',
                          onPressed: () => CreatorStudioScreen._back(context),
                          iconSize: 22,
                          style: IconButton.styleFrom(
                            fixedSize: const Size.square(44),
                            minimumSize: const Size.square(44),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: const Text(
                              CreatorStudioScreen.title,
                              style: TextStyle(
                                fontSize: 22,
                                letterSpacing: -0.4,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Builder(
                  builder: (context) => InsightsRefresh(
                    child: SingleChildScrollView(
                      key: const ValueKey('insights-scroll'),
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        16,
                        14,
                        16,
                        24 + MediaQuery.paddingOf(context).bottom,
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          InsightsPanel(),
                          SizedBox(height: 18),
                          InsightsUpdatedLine(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The eyebrow and the "Your reach." headline, "reach" in the accent colour.
class _Headline extends StatelessWidget {
  const _Headline({required this.phone});

  final bool phone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppTextStyles.displayAccent(
      theme,
      size: phone
          ? AppStudioLayout.headlinePhone
          : AppStudioLayout.headlineWide,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          (phone ? 'Your account' : 'Creator tools').toUpperCase(),
          style: AppTextStyles.eyebrow(theme)
              .copyWith(color: context.appColors.accentText),
        ),
        const SizedBox(height: AppSpacing.sm),
        Semantics(
          header: true,
          child: Text.rich(
            TextSpan(
              style: accent.copyWith(color: theme.colorScheme.onSurface),
              children: [
                const TextSpan(text: 'Your '),
                TextSpan(text: 'reach', style: accent),
                const TextSpan(text: '.'),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Followers, Following, Posts and Joined as a 2 x 2 grid of raised cards.
/// Counts are plain integers, exactly as the profile header prints them. The
/// Joined card is left out when `created_at` is unset (never a 1970 date).
class _AccountStats extends StatelessWidget {
  const _AccountStats({required this.profile, required this.phone});

  final identity.Profile profile;
  final bool phone;

  static String _count(Int64 n) => '$n';

  @override
  Widget build(BuildContext context) {
    final created = profile.hasCreatedAt() && profile.createdAt.seconds > 0
        ? profile.createdAt.toDateTime()
        : null;
    final cards = [
      _StatCard(
        label: 'Followers',
        value: _count(profile.followersCount),
        phone: phone,
        accent: true,
      ),
      _StatCard(
        label: 'Following',
        value: _count(profile.followingCount),
        phone: phone,
      ),
      _StatCard(
        label: 'Posts',
        value: _count(profile.postsCount),
        phone: phone,
      ),
      if (created != null)
        _StatCard(
          label: 'Joined',
          value: formatJoinedMonth(created),
          phone: phone,
        ),
    ];
    return Column(
      children: [
        for (var i = 0; i < cards.length; i += 2) ...[
          if (i > 0) const SizedBox(height: AppStudioLayout.statGap),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: cards[i]),
                const SizedBox(width: AppStudioLayout.statGap),
                Expanded(
                  child: i + 1 < cards.length ? cards[i + 1] : const SizedBox(),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.phone,
    this.accent = false,
  });

  final String label;
  final String value;
  final bool phone;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Read as one line ("Followers, 12"), not as two loose texts.
    return Semantics(
      container: true,
      label: '$label, $value',
      excludeSemantics: true,
      child: AppCard(
        padding: phone
            ? const EdgeInsets.all(AppStudioLayout.statPaddingPhone)
            : const EdgeInsets.symmetric(
                horizontal: AppStudioLayout.statPaddingHWide,
                vertical: AppStudioLayout.statPaddingVWide,
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // A long count or "September 2026" shrinks instead of wrapping.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontSize: phone
                      ? AppStudioLayout.statValuePhone
                      : AppStudioLayout.statValueWide,
                  fontWeight: AppTypeTokens.weightDisplay,
                  color: accent
                      ? context.appColors.accentText
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
