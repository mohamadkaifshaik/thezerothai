import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../gen/dzeroth/stories/v1/stories.pbenum.dart';

/// The words of a tier; '' for none.
String contributorTierLabel(ContributorTier tier) => switch (tier) {
  ContributorTier.CONTRIBUTOR_TIER_CONTRIBUTOR => 'Contributor',
  ContributorTier.CONTRIBUTOR_TIER_CONTEXT_BUILDER => 'Context Builder',
  ContributorTier.CONTRIBUTOR_TIER_TRUSTED_CONTRIBUTOR => 'Trusted Contributor',
  _ => '',
};

/// A Full Story contributor's tier. Other people's ratings earned it, dzeroth
/// checked nothing: it never uses a check mark or the word "verified", which
/// belong to the account badge. [compact] is for a line of text.
class ContributorBadge extends StatelessWidget {
  const ContributorBadge({super.key, required this.tier, this.compact = false});

  final ContributorTier tier;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final label = contributorTierLabel(tier);
    if (label.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = context.appColors;
    final dark = theme.brightness == Brightness.dark;
    final (fill, border, ink, glyph) = switch (tier) {
      ContributorTier.CONTRIBUTOR_TIER_TRUSTED_CONTRIBUTOR => (
        dark ? AppPalette.navyDeep : AppPalette.navy,
        dark
            ? AppPalette.tealElectric.withValues(alpha: 0.35)
            : AppPalette.navy,
        AppPalette.white,
        AppPalette.tealElectric,
      ),
      ContributorTier.CONTRIBUTOR_TIER_CONTEXT_BUILDER => (
        AppPalette.teal.withValues(alpha: 0.12),
        AppPalette.teal.withValues(alpha: 0.35),
        theme.colorScheme.onSurface,
        colors.accentText,
      ),
      _ => (
        dark ? AppPalette.navy2 : AppPalette.pearl,
        theme.colorScheme.onSurface.withValues(alpha: 0.14),
        theme.colorScheme.onSurface,
        colors.accentText,
      ),
    };
    return Semantics(
      label: 'Full Story tier: $label',
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: fill,
          shape: StadiumBorder(side: BorderSide(color: border)),
        ),
        child: Padding(
          padding: compact
              ? const EdgeInsets.symmetric(horizontal: 7, vertical: 2)
              : const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              DzIcon(
                tier == ContributorTier.CONTRIBUTOR_TIER_CONTRIBUTOR
                    ? DzIcons.list
                    : DzIcons.book,
                size: compact ? 12 : 16,
                color: glyph,
              ),
              SizedBox(width: compact ? 4 : 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style:
                      (compact
                              ? theme.textTheme.labelSmall
                              : theme.textTheme.labelMedium)
                          ?.copyWith(
                            color: ink,
                            fontWeight: AppTypeTokens.weightUi,
                          ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
