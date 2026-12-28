import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_sheet.dart';

/// Points one person's check-in at your plan is worth, as the server scores.
const kPlanCheckInPoints = 25;

/// How many different people must respond before someone gets a place, as the
/// server ranks.
const kPeopleForPlace = 10;

const _worth = [
  ('Checks in at your plan', kPlanCheckInPoints),
  ('Watches, shares or comments on your video', 8),
  ('Reads, saves or reposts your article', 6),
  ('Saves your post', 4),
  ('Comments on your post', 3),
  ('Likes, reposts or shares your post', 2),
];

const _limits = [
  'Posting earns nothing by itself, and neither do your own likes.',
  'One person can give you up to 40 points in any 7 days, and up to 20 a day '
      'outside plans.',
  'Your best 3 posts, videos or articles count each day.',
  'A place needs responses from at least $kPeopleForPlace different people.',
  'Accounts less than 7 days old do not count.',
];

/// Opens what earns points and what limits them.
class PointsRulesButton extends StatelessWidget {
  const PointsRulesButton({super.key});

  @override
  Widget build(BuildContext context) => AppPillButton(
    label: 'How points work',
    compact: true,
    variant: AppButtonVariant.text,
    onPressed: () => showPointsRules(context),
  );
}

Future<void> showPointsRules(BuildContext context) => showAppSheet<void>(
  context: context,
  onTablet: AppSheetOnTablet.dialog,
  semanticLabel: 'How points work',
  builder: (context) {
    final theme = Theme.of(context);
    final body = AppTextStyles.dzSubtitle(theme);
    Widget heading(String text) => Semantics(
      header: true,
      child: Text(text, style: AppTextStyles.dzRowTitle(theme)),
    );
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.lg,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          Semantics(
            header: true,
            child: Text(
              'How points work',
              style: AppTextStyles.dzHeading(theme),
            ),
          ),
          Text(
            'You earn points when other people respond to you.',
            style: body,
          ),
          const SizedBox(height: AppSpacing.xs),
          heading('When someone'),
          for (final (what, points) in _worth)
            MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: AppSpacing.md,
                children: [
                  Expanded(child: Text(what, style: body)),
                  Text(
                    '$points',
                    semanticsLabel: '$points points',
                    style: AppTextStyles.dzRowTitle(theme),
                  ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.xs),
          heading('What keeps it fair'),
          for (final limit in _limits) Text(limit, style: body),
        ],
      ),
    );
  },
);
