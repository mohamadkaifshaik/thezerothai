import 'package:material_ui/material_ui.dart';

import '../../../../../core/theme/app_theme.dart';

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

/// A section heading of the phone Explore page. With [onSeeAll] it carries a
/// "See all" link on the right (a 48 dp target, spoken as "See all" plus the
/// lower-cased title); the title stays where it is without one.
class ExplorePhoneHeading extends StatelessWidget {
  const ExplorePhoneHeading(this.title, {super.key, this.onSeeAll});

  final String title;
  final VoidCallback? onSeeAll;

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
    final accent = context.appColors.accentText;
    // The 48 dp link is centred on the title's line, so the title sits where
    // it does without the link (13 dp of the link above it).
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 5, 4, 0),
      child: Row(
        children: [
          Expanded(child: heading),
          Semantics(
            button: true,
            label: 'See all ${title.toLowerCase()}',
            excludeSemantics: true,
            onTap: seeAll,
            child: TextButton(
              key: ValueKey('explore-see-all-${title.toLowerCase()}'),
              onPressed: seeAll,
              style: TextButton.styleFrom(
                foregroundColor: accent,
                minimumSize: const Size(
                  AppSpacing.minTapTarget,
                  AppSpacing.minTapTarget,
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'See all',
                    style: explorePhoneText(
                      15,
                      18,
                      weight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                  Icon(Icons.chevron_right, size: 20, color: accent),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
