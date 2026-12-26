import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/feedback/app_skeleton.dart';

/// Placeholder rows shaped like [ListRow]s (the rounded List tile, name and
/// member count), shown while a page of Lists loads. Built on
/// [AppSkeletonScope]: a slow pulse that is static under reduced motion.
/// Announced once as [semanticsLabel].
class ListRowSkeleton extends StatelessWidget {
  const ListRowSkeleton({
    super.key,
    this.rows = 6,
    this.semanticsLabel = 'Loading lists',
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
                avatarSize: AppListsLayout.tileSize,
                leadingRadius: AppListsLayout.tileRadius,
                barWidths: [0.45, 0.25],
              ),
              const Divider(height: 1),
            ],
          ],
        ),
      ),
    );
  }
}
