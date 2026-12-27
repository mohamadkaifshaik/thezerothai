import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';

/// Above the field of a composer: what is being replied to or edited, with a
/// button to leave it. For a one-to-one chat and a group alike.
class ComposerBanner extends StatelessWidget {
  const ComposerBanner({
    super.key,
    required this.title,
    required this.text,
    required this.color,
    required this.onClose,
  });

  final String title;
  final String text;
  final Color color;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: AppSpacing.smd,
        end: AppSpacing.xs,
        top: AppSpacing.xs,
      ),
      child: Row(
        children: [
          Container(width: 3, height: 36, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: color,
                    fontWeight: AppTypeTokens.weightUi,
                  ),
                ),
                Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          AppIconButton(
            icon: DzIcons.close,
            tooltip: 'Cancel',
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}
