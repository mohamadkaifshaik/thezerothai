import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

import '../primitives/feedback/app_skeleton.dart';

/// Placeholder rows shaped like user rows (avatar, name, handle), shown while
/// a people list's first page loads. Built on [AppSkeletonScope]: a slow pulse
/// that is static under reduced motion. Announced once as [semanticsLabel].
class UserListSkeleton extends StatelessWidget {
  const UserListSkeleton({
    super.key,
    this.rows = 6,
    this.semanticsLabel = 'Loading people',
  });

  final int rows;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return AppSkeletonScope(
      semanticsLabel: semanticsLabel,
      // It takes its natural height in a sliver, and clips (never overflows)
      // in a smaller window.
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          children: [
            for (var i = 0; i < rows; i++) ...[
              const AppSkeletonRow(
                avatarSize: AppSize.avatarRow,
                barWidths: [0.5, 0.3],
              ),
              const Divider(height: 1),
            ],
          ],
        ),
      ),
    );
  }
}
