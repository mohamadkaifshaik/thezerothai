import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/feature_flags/feature_flags.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../shared/widgets/primitives/feedback/app_skeleton.dart';
import '../../../shared/widgets/primitives/layout/app_back_header.dart';
import '../../creator_insights/domain/creator_insights_feature_flag.dart';
import '../../creator_insights/presentation/widgets/insights_panel.dart';
import '../../onboarding/presentation/bloc/onboarding_bloc.dart';
import 'account_card.dart';

/// Creator Studio: how the account did in the last days, in plain words. An
/// account without Creator Insights sees its four counts. Nothing here
/// promises a feature that does not exist yet (owner decision Q2).
class CreatorStudioScreen extends StatelessWidget {
  const CreatorStudioScreen({super.key});

  static const title = 'Creator Studio';

  /// Back is a phone's; on wider windows the page is a place of the rail.
  static Widget _header(
    BuildContext context, {
    List<Widget> actions = const [],
  }) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return AppBackHeader(
      title: title,
      // Two at the largest text, where the choice of days needs its room.
      titleMaxLines: 2,
      showBack: phone,
      onBack: () =>
          context.canPop() ? context.pop() : context.go(AppRouter.homePath),
      actions: actions,
    );
  }

  /// Of the page's cards: the same on all three of its looks, so nothing jumps
  /// when the feature flags resolve.
  static EdgeInsets _padding(BuildContext context, {double bottom = 0}) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return EdgeInsets.fromLTRB(
      phone
          ? AppStudioLayout.pagePaddingPhone
          : AppStudioLayout.pagePaddingWide,
      phone ? 14 : 18,
      phone
          ? AppStudioLayout.pagePaddingPhone
          : AppStudioLayout.pagePaddingWide,
      AppSpacing.lg + bottom,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Until GetMe answers, the flags are unknown: a neutral skeleton, so the
    // page does not draw the counts and then flip to insights.
    final pending = context.select<OnboardingBloc, bool>(
      (bloc) => bloc.state.featuresPending,
    );
    if (pending) return const _PendingPage();
    if (isFeatureEnabled(context, kFeatureCreatorInsights)) {
      return const _InsightsPage();
    }
    final profile = context.select((OnboardingBloc bloc) => bloc.state.profile);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context),
        Expanded(
          child: SingleChildScrollView(
            padding: _padding(
              context,
              bottom: MediaQuery.paddingOf(context).bottom,
            ),
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSize.sheetDialog,
                ),
                child: profile == null ? null : AccountCard(profile),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The page while the feature flags are unknown: the header and grey blocks,
/// with nothing that belongs to either the counts or the insights.
class _PendingPage extends StatelessWidget {
  const _PendingPage();

  static const skeletonKey = ValueKey('creator-studio-pending');

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CreatorStudioScreen._header(context),
      Padding(
        key: skeletonKey,
        padding: CreatorStudioScreen._padding(context),
        child: const AppSkeletonScope(
          semanticsLabel: 'Loading Creator Studio',
          child: Column(
            children: [
              AppSkeletonBlock(height: 98, radius: AppRadius.card),
              SizedBox(height: AppStudioLayout.gap),
              AppSkeletonBlock(height: 98, radius: AppRadius.card),
            ],
          ),
        ),
      ),
    ],
  );
}

class _InsightsPage extends StatelessWidget {
  const _InsightsPage();

  @override
  Widget build(BuildContext context) {
    final profile = context.select((OnboardingBloc bloc) => bloc.state.profile);
    final handle = profile?.handle ?? '';
    final pill =
        MediaQuery.sizeOf(context).width < AppBreakpoints.mobile ||
        MediaQuery.textScalerOf(context).scale(1) >= 1.3;
    return InsightsScope(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CreatorStudioScreen._header(
            context,
            actions: [InsightsWindowPicker(pill: pill)],
          ),
          Expanded(
            child: InsightsRefresh(
              child: SingleChildScrollView(
                key: const ValueKey('insights-scroll'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: CreatorStudioScreen._padding(
                  context,
                  bottom: MediaQuery.paddingOf(context).bottom,
                ),
                child: InsightsPanel(
                  account: profile == null ? null : AccountCard(profile),
                  onAllPosts: handle.isEmpty
                      ? null
                      : () => context.push(AppRouter.profilePath(handle)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
