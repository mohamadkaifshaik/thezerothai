import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';
import '../../../../../shared/widgets/primitives/buttons/app_pill_button.dart';

TextStyle explorePhoneText(
  double size,
  double lineHeight, {
  FontWeight weight = FontWeight.w400,
  Color? color,
}) => TextStyle(
  fontFamily: AppFonts.body,
  fontSize: size,
  height: lineHeight / size,
  fontWeight: weight,
  letterSpacing: 0,
  color: color,
);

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
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final heading = Semantics(
      header: true,
      child: Text(
        title,
        style: explorePhoneText(
          18,
          22,
          weight: FontWeight.w800,
          color: colors.onSurface,
        ),
      ),
    );
    final seeAll = onSeeAll;
    if (seeAll == null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 4),
        child: heading,
      );
    }
    // The 48 dp link is centred on the title's line, so the title sits where
    // it does without the link (13 dp of the link above it).
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 5, 4, 0),
      child: Row(
        children: [
          Expanded(child: heading),
          Semantics(
            button: true,
            label: '$seeAllLabel ${title.toLowerCase()}',
            excludeSemantics: true,
            onTap: seeAll,
            child: AppPillButton(
              key: ValueKey('explore-see-all-${title.toLowerCase()}'),
              label: seeAllLabel,
              variant: AppButtonVariant.text,
              onPressed: seeAll,
            ),
          ),
        ],
      ),
    );
  }
}
