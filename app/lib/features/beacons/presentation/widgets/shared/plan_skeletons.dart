import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/feedback/app_skeleton.dart';

/// Keys the tests read.
const kPlanCardSkeletonKey = ValueKey('plan-card-skeleton');
const kPlanHeroSkeletonKey = ValueKey('plan-hero-skeleton');

/// Placeholders shaped like the plan card ([BeaconRow]): a card at the card
/// radius with an eyebrow, a title and two lines. Announced once as
/// [semanticsLabel].
class PlanCardListSkeleton extends StatelessWidget {
  const PlanCardListSkeleton({
    super.key,
    this.cards = 3,
    this.semanticsLabel = 'Loading plans',
    this.phone = false,
  });

  final int cards;
  final String semanticsLabel;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    return AppSkeletonScope(
      semanticsLabel: semanticsLabel,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        child: Column(
          children: [
            for (var i = 0; i < cards; i++) ...[
              _PlanCardSkeleton(phone: phone),
              SizedBox(height: phone ? 12 : AppSpacing.sm),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlanCardSkeleton extends StatelessWidget {
  const _PlanCardSkeleton({required this.phone});

  final bool phone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lightPhone = phone && theme.brightness == Brightness.light;
    return DecoratedBox(
      key: kPlanCardSkeletonKey,
      decoration: BoxDecoration(
        color: lightPhone ? AppPalette.white : theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(phone ? 20 : AppRadius.card),
        border: Border.all(
          color: lightPhone
              ? AppPalette.lightContainerHighest
              : context.appColors.hairline,
        ),
      ),
      child: phone
          ? const Padding(
              padding: EdgeInsets.all(15),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 48, child: AppSkeletonBlock(height: 48)),
                      SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _Bar(0.4, 18),
                            SizedBox(height: 6),
                            _Bar(0.8, 19),
                            SizedBox(height: 4),
                            _Bar(0.6, 16),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      SizedBox(width: 72, child: AppSkeletonBlock(height: 16)),
                      SizedBox(width: 68, child: AppSkeletonBlock(height: 38)),
                    ],
                  ),
                ],
              ),
            )
          : const Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Bar(0.35, AppSpacing.sm + AppSpacing.xs),
                  SizedBox(height: AppSpacing.sm),
                  _Bar(0.7, AppSpacing.lg),
                  SizedBox(height: AppSpacing.sm),
                  _Bar(0.5, AppSpacing.md),
                  SizedBox(height: AppSpacing.xs),
                  _Bar(0.4, AppSpacing.md),
                ],
              ),
            ),
    );
  }
}

/// PlanDetail's loading state: a navy-card-shaped hero block (eyebrow, title,
/// fact lines) and the organiser row, announced once as [semanticsLabel].
class PlanDetailSkeleton extends StatelessWidget {
  const PlanDetailSkeleton({super.key, this.semanticsLabel = 'Loading plan'});

  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return AppSkeletonScope(
      semanticsLabel: semanticsLabel,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DecoratedBox(
              key: kPlanHeroSkeletonKey,
              decoration: BoxDecoration(
                color: context.appColors.hairline,
                borderRadius: BorderRadius.circular(AppRadius.card),
              ),
              child: const Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Bar(0.3, AppSpacing.sm + AppSpacing.xs),
                    SizedBox(height: AppSpacing.md),
                    _Bar(0.8, AppSpacing.xl),
                    SizedBox(height: AppSpacing.md),
                    _Bar(0.6, AppSpacing.md),
                    SizedBox(height: AppSpacing.sm),
                    _Bar(0.5, AppSpacing.md),
                    SizedBox(height: AppSpacing.sm),
                    _Bar(0.4, AppSpacing.md),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const AppSkeletonRow(
              avatarSize: AppSpacing.xl + AppSpacing.sm,
              barWidths: [0.4, 0.25],
            ),
          ],
        ),
      ),
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar(this.fraction, this.height);

  final double fraction;
  final double height;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    widthFactor: fraction,
    alignment: AlignmentDirectional.centerStart,
    child: AppSkeletonBlock(height: height),
  );
}
