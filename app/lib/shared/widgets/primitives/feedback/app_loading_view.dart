import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import 'app_skeleton.dart';

/// A page or pane whose first content is loading: grey rows where the content
/// will be, announced once as [label] ("Loading cases").
///
/// Posts and people have their own shapes (`PostListSkeleton`,
/// `UserListSkeleton`). It takes its natural height in a scroll view and is
/// clipped, never overflows, in a smaller box.
class AppLoadingView extends StatelessWidget {
  const AppLoadingView({
    super.key,
    required this.label,
    this.rows = 6,
    this.leading = true,
  });

  final String label;
  final int rows;

  /// Whether a row starts with a tile or an icon.
  final bool leading;

  @override
  Widget build(BuildContext context) {
    return AppSkeletonScope(
      semanticsLabel: label,
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          children: [
            for (var i = 0; i < rows; i++)
              if (leading)
                const AppSkeletonRow(
                  avatarSize: AppSize.avatarMd,
                  leadingRadius: AppRadius.thumb,
                  barWidths: [0.6, 0.35],
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  child: AppSkeletonBlock(
                    height: AppSpacing.md,
                    width: double.infinity,
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
