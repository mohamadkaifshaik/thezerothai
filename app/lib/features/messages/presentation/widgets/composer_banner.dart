import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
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
      padding: const EdgeInsetsDirectional.only(start: 12, end: 4, top: 4),
      child: Row(
        children: [
          Container(width: 3, height: 36, color: color),
          const SizedBox(width: 8),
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
                    fontWeight: FontWeight.w700,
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
