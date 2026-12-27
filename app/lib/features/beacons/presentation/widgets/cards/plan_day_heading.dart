import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';

/// "Today, Dec 23" over the cards of that day.
class PlanDayHeading extends StatelessWidget {
  const PlanDayHeading(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        2,
      ),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: AppTypeTokens.weightUi,
          ),
        ),
      ),
    );
  }
}
