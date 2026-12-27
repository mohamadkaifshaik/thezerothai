import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/feedback/app_skeleton.dart';

/// Keys the tests read.
const kPlanCardSkeletonKey = ValueKey('plan-card-skeleton');
const kPlanHeroSkeletonKey = ValueKey('plan-hero-skeleton');

/// Placeholders shaped like the plan card (`PlanCard`): the drawing beside
/// three lines, then the seats and the button. Announced once as
/// [semanticsLabel].
class PlanCardListSkeleton extends StatelessWidget {
  const PlanCardListSkeleton({
    super.key,
    this.semanticsLabel = 'Loading plans',
  });

  final String semanticsLabel;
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
            for (var i = 0; i < 3; i++) ...[
              const _PlanCardSkeleton(),
              const SizedBox(height: AppSpacing.smd),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlanCardSkeleton extends StatelessWidget {
  const _PlanCardSkeleton();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      key: kPlanCardSkeletonKey,
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.light
            ? AppPalette.white
            : theme.colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: const Padding(
        padding: EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 76,
                  child: AppSkeletonBlock(height: 76, radius: AppRadius.field),
                ),
                SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _Bar(0.6, 16),
                      SizedBox(height: 6),
                      _Bar(0.8, 20),
                      SizedBox(height: 6),
                      _Bar(0.5, 14),
                    ],
                  ),
                ),
              ],
            ),
            SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                SizedBox(width: 130, child: AppSkeletonBlock(height: 22)),
                SizedBox(width: 110, child: AppSkeletonBlock(height: 36)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The plan page while it loads: the drawing, the lines under it and the
/// cards, announced once as [semanticsLabel].
class PlanDetailSkeleton extends StatelessWidget {
  const PlanDetailSkeleton({super.key, this.semanticsLabel = 'Loading plan'});

  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final block = context.appColors.hairline;
    return AppSkeletonScope(
      semanticsLabel: semanticsLabel,
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              key: kPlanHeroSkeletonKey,
              color: block,
              child: const SizedBox(height: 180),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.md,
                children: [
                  const _Bar(0.4, AppSpacing.md),
                  const _Bar(0.7, AppSpacing.xl),
                  for (final height in [104.0, 80.0, 180.0])
                    Container(
                      height: height,
                      decoration: BoxDecoration(
                        color: block,
                        borderRadius: BorderRadius.circular(AppRadius.card),
                      ),
                    ),
                ],
              ),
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
