import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../buttons/app_pill_button.dart';

/// The heading of a section: an optional [eyebrow] kicker (uppercased, accent
/// colour, never the only carrier of meaning), a [title] (Inter, announced
/// as a header), an optional [subtitle] and an optional text action ([actionLabel] + [onAction], given
/// together or not at all). Purely presentational.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.actionLabel,
    this.onAction,
  }) : assert((actionLabel == null) == (onAction == null));

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      // The action's own tap target is the height of the row.
      padding: EdgeInsets.symmetric(
        vertical: onAction == null ? AppSpacing.xs : 0,
        horizontal: AppSpacing.md,
      ),
      child: Row(
        children: [
          // The action takes at most a quarter of the row, so a long label
          // wraps inside its button instead of overflowing at large text.
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow != null) ...[
                  Text(
                    eyebrow!.toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.eyebrow(theme)
                        .copyWith(color: context.appColors.accentText),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                ],
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    subtitle!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (onAction != null) ...[
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: AppPillButton(
                  label: actionLabel!,
                  compact: true,
                  variant: AppButtonVariant.text,
                  onPressed: onAction,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
