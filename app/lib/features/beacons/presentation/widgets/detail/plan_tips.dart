import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';

/// The title of the plan form tips.
const kPlanTipsTitle = 'Tips for a good plan';

/// The tips of the create and edit forms (the approved designs'
/// "Tips for a good plan"). Advice only: the form's own rules (the start
/// window, the seat limits) stay with their fields.
const kPlanTips = <String>[
  "Say what you'll do, not who you want.",
  'Pick a public, named place.',
  'Keep it small: 2 to 6 people.',
];

/// The tips, one per line, each after a muted check mark (decorative).
class PlanTipsList extends StatelessWidget {
  const PlanTipsList({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
        AppSpacing.smd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final tip in kPlanTips)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.check_circle_outline,
                      size: AppIconSize.sm,
                      color: muted,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(child: Text(tip, style: theme.textTheme.bodyMedium)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
