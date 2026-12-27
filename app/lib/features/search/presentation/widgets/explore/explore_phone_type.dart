import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/buttons/app_text_action.dart';

/// A section heading of For you. With [onSeeAll] it carries a
/// "See all" link on the right (a 48 dp target, spoken as "See all" plus the
/// lower-cased title); the title stays where it is without one.
class ExplorePhoneHeading extends StatelessWidget {
  const ExplorePhoneHeading(
    this.title, {
    super.key,
    this.onSeeAll,
    this.seeAllLabel = 'See all',
  });

  final String title;
  final VoidCallback? onSeeAll;
  final String seeAllLabel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.md,
      14,
      AppSpacing.md,
      AppSpacing.xs,
    ),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 32),
      child: Row(
        spacing: AppSpacing.smd,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: AppTextStyles.dzHeadingS(Theme.of(context)),
              ),
            ),
          ),
          if (onSeeAll case final onSeeAll?)
            AppTextAction(
              key: ValueKey('explore-see-all-${title.toLowerCase()}'),
              label: seeAllLabel,
              semanticsLabel: '$seeAllLabel ${title.toLowerCase()}',
              onPressed: onSeeAll,
            ),
        ],
      ),
    ),
  );
}
