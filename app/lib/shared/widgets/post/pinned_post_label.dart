import 'package:material_ui/material_ui.dart';

import '../../../core/icons/dz_icons.dart';
import '../../../core/icons/dz_icon.dart';
import '../../../core/theme/app_theme.dart';

/// "Pinned" with a muted pin icon, aligned with the avatar column of the card
/// below (the same geometry as the "X reposted" line).
class PinnedPostLabel extends StatelessWidget {
  const PinnedPostLabel({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      container: true,
      label: 'Pinned post',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: AppSpacing.md,
          end: AppSpacing.md,
          top: AppSpacing.sm,
        ),
        child: Row(
          children: [
            SizedBox(
              width: AppSpacing.minTapTarget,
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: DzIcon(DzIcons.pin, size: AppIconSize.sm, color: muted),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Text(
                'Pinned',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: muted,
                  fontWeight: AppTypeTokens.weightUi,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
