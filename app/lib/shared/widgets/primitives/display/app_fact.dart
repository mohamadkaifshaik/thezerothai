import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/theme/app_theme.dart';
import 'app_tile_icon.dart';

/// One fact: its picture, a [title] and what it means; a line over every one
/// but the [first].
class AppFact extends StatelessWidget {
  const AppFact(
    this.icon, {
    super.key,
    this.title,
    required this.body,
    this.first = false,
  });

  final DzIconData icon;
  final String? title;
  final String body;
  final bool first;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: first
            ? null
            : Border(top: BorderSide(color: context.appColors.hairline)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 14,
          children: [
            AppTileIcon(icon: icon, size: 40),
            Expanded(
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (title case final title?)
                      Text(
                        title,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: AppTypeTokens.weightLabel,
                        ),
                      ),
                    Text(
                      body,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
