import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';

/// Placeholder bubbles while a thread loads for the first time.
class ThreadSkeleton extends StatelessWidget {
  const ThreadSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    Widget bar(double fraction, {required bool own}) => Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: FractionallySizedBox(
        alignment: own
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        widthFactor: fraction,
        child: const AppSkeletonBlock(
          height: AppSpacing.xl + AppSpacing.xs,
          radius: AppRadius.field,
        ),
      ),
    );
    return AppSkeletonScope(
      semanticsLabel: 'Loading messages',
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          bar(0.5, own: false),
          bar(0.65, own: true),
          bar(0.4, own: false),
          bar(0.55, own: true),
          const SizedBox(height: AppSpacing.md),
        ],
      ),
    );
  }
}
