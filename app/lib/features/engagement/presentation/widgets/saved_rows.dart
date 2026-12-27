import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/format/relative_time.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/feedback/app_empty_view.dart';

/// A search of Saved that finds nothing in what the viewer keeps.
class SavedNoMatches extends StatelessWidget {
  const SavedNoMatches({super.key});

  @override
  Widget build(BuildContext context) => const AppEmptyView(
    icon: DzIcons.search,
    title: 'No matches',
    subtitle: 'Try a name, or a word from the post.',
  );
}

/// Above a post of History: when it was opened, and the way to take it out.
class OpenedPostLine extends StatelessWidget {
  const OpenedPostLine({
    super.key,
    required this.openedAt,
    required this.onRemove,
  });

  final DateTime openedAt;
  final VoidCallback onRemove;

  /// "Opened today", "Opened 3d ago", "Opened Dec 4".
  static String text(DateTime openedAt, DateTime now) {
    final opened = openedAt.toLocal();
    if (DateUtils.isSameDay(opened, now)) return 'Opened today';
    final ago = formatRelativeTime(opened, now);
    return now.difference(opened).inDays < 7
        ? 'Opened $ago ago'
        : 'Opened $ago';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(
        start: AppSpacing.md,
        end: AppSpacing.xs,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text(openedAt, DateTime.now()),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          AppIconButton(
            icon: DzIcons.close,
            tooltip: 'Remove from history',
            onPressed: onRemove,
          ),
        ],
      ),
    );
  }
}
