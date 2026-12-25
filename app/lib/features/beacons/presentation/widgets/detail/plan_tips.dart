import 'package:material_ui/material_ui.dart';

import '../../../../../core/icons/dz_icons.dart';
import '../../../../../core/icons/dz_icon.dart';
import '../../../../../core/theme/app_theme.dart';

/// The title of the plan form tips.
const kPlanTipsTitle = 'Tips for a good plan';

/// The tips of the create and edit forms (the approved designs'
/// "Tips for a good plan"). Advice only: the form's own rules (the start
/// window, the seat limits) stay with their fields.
const kPlanTips = <String>[
  'Pick a public, named place.',
  'Keep it small: 2 to 6 people.',
  "Say what you'll do, not who you want.",
];

/// The tips, one per line, each after a check mark (decorative).
class PlanTipsList extends StatelessWidget {
  const PlanTipsList({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.sm,
    children: [
      for (final tip in kPlanTips)
        Row(
          spacing: 10,
          children: [
            DzIcon(
              DzIcons.check,
              size: 18,
              color: context.appColors.accentText,
            ),
            Expanded(
              child: Text(tip, style: AppTextStyles.dzBody(Theme.of(context))),
            ),
          ],
        ),
    ],
  );
}
