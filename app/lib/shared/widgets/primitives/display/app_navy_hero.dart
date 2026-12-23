import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import 'app_rings.dart';

/// The navy page hero shared by the List and Community pages: the phone
/// block ([AppNavyHero]), the tablet and desktop card ([AppNavyHeroCard]),
/// and the text and button styles both draw with. The List detail design is
/// the reference; the Community page follows it.

/// The phone hero's Back and overflow controls: 48 dp targets (the app's
/// minimum) around the white glyphs.
final ButtonStyle kNavyHeroIconStyle = IconButton.styleFrom(
  minimumSize: const Size.square(AppSpacing.minTapTarget),
  maximumSize: const Size.square(AppSpacing.minTapTarget),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  foregroundColor: AppPalette.white,
  visualDensity: VisualDensity.standard,
);

/// The phone hero's title: 26 sp, w800, white.
const TextStyle kNavyHeroTitleStyle = TextStyle(
  fontFamily: AppFonts.body,
  color: AppPalette.white,
  fontSize: 26,
  fontWeight: FontWeight.w800,
  letterSpacing: -0.5,
  height: 31 / 26,
);

/// The phone hero's metadata and counts: 14 sp in muted-on-dark.
const TextStyle kNavyHeroMetadataStyle = TextStyle(
  fontFamily: AppFonts.body,
  color: AppPalette.mutedOnDark,
  fontSize: AppFontSize.label,
  fontWeight: FontWeight.w400,
  height: 17 / 14,
  letterSpacing: 0,
);

/// The phone hero's 44 dp stadium buttons (Pin to Home, Edit), each in a
/// 48 dp tap target: outlined white, or [selected] filled electric teal on
/// navy text.
ButtonStyle navyHeroActionStyle({bool selected = false}) =>
    OutlinedButton.styleFrom(
      foregroundColor: selected ? AppPalette.navy : AppPalette.white,
      backgroundColor: selected ? AppPalette.tealElectric : Colors.transparent,
      disabledForegroundColor: selected
          ? AppPalette.navy
          : AppPalette.mutedOnDark,
      disabledBackgroundColor: selected ? AppPalette.tealElectric : null,
      side: BorderSide(
        color: selected ? AppPalette.tealElectric : AppPalette.white40,
        width: 1,
      ),
      minimumSize: const Size(0, 44),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      tapTargetSize: MaterialTapTargetSize.padded,
      visualDensity: VisualDensity.standard,
      shape: const StadiumBorder(),
      textStyle: kNavyHeroMetadataStyle.copyWith(fontWeight: FontWeight.w700),
    );

/// "N Members": a bold white count and a muted noun, in the metadata style.
class NavyHeroStat extends StatelessWidget {
  const NavyHeroStat({super.key, required this.count, required this.noun});

  final int count;

  /// The singular noun; an "s" is added for any count but one.
  final String noun;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: '$count',
          style: const TextStyle(
            color: AppPalette.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        TextSpan(text: ' $noun${count == 1 ? '' : 's'}'),
      ],
    ),
    style: kNavyHeroMetadataStyle,
  );
}

/// The phone hero: a flat navy block with two teal rings at the top end,
/// Back and [menu] in its top row, and [child] (title, details, buttons)
/// under them. It scrolls with its page.
class AppNavyHero extends StatelessWidget {
  const AppNavyHero({super.key, required this.child, this.onBack, this.menu});

  final Widget child;

  /// Back in the top row; null leaves the row out (with no [menu] either).
  final VoidCallback? onBack;

  /// The overflow menu at the end of the top row.
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Material(
      color: AppPalette.navy,
      clipBehavior: Clip.hardEdge,
      child: Stack(
        children: [
          Positioned.fill(
            child: AppRings(
              rings: const [(100, 0.3), (190, 0.15)],
              color: AppPalette.tealElectric,
              centre: (size) => Offset(rtl ? 50 : size.width - 50, 40),
            ),
          ),
          Padding(
            // The 48 dp controls sit 2 dp further out than the design's 44,
            // so the glyphs stay where the design puts them.
            padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 14, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (onBack != null)
                  Row(
                    children: [
                      IconButton(
                        style: kNavyHeroIconStyle,
                        tooltip: 'Back',
                        icon: const DzIcon(
                          DzIcons.back,
                          size: 22,
                          color: AppPalette.white,
                        ),
                        onPressed: onBack,
                      ),
                      const Spacer(),
                      ?menu,
                    ],
                  ),
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 10,
                    top: 2,
                    end: 2,
                  ),
                  child: child,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The overflow button of the phone hero: the white "more" glyph in a 44 dp
/// target. Use it as a [PopupMenuButton]'s icon with [kNavyHeroIconStyle].
const Widget kNavyHeroMoreIcon = DzIcon(
  DzIcons.more,
  size: 20,
  color: AppPalette.white,
);

/// The tablet and desktop hero: the radial navy card with 28 dp bottom
/// corners and one large teal ring off the top end. Text and icons in
/// [child] default to pearl; with [darkTheme] the child also reads the dark
/// theme (for controls that take their colours from it).
class AppNavyHeroCard extends StatelessWidget {
  const AppNavyHeroCard({
    super.key,
    required this.child,
    this.darkTheme = false,
  });

  final Widget child;
  final bool darkTheme;

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context) == TextDirection.rtl;
    Widget body = DefaultTextStyle.merge(
      style: const TextStyle(color: AppPalette.pearl),
      child: IconTheme(
        data: const IconThemeData(color: AppPalette.pearl),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppListsLayout.heroGutter,
            AppListsLayout.heroWideTop,
            AppListsLayout.heroGutter,
            AppListsLayout.heroWideBottom,
          ),
          child: child,
        ),
      ),
    );
    if (darkTheme) body = Theme(data: appDarkTheme, child: body);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: AppGradients.hero,
        borderRadius: BorderRadius.vertical(
          bottom: Radius.circular(AppListsLayout.heroWideRadius),
        ),
      ),
      child: ClipRect(
        child: Stack(
          children: [
            Positioned.fill(
              child: AppRings(
                rings: const [
                  (AppListsLayout.heroRingSize, AppListsLayout.heroRingAlpha),
                ],
                color: AppPalette.tealElectric,
                centre: (size) => Offset(
                  rtl
                      ? -AppListsLayout.heroRingOffsetX
                      : size.width + AppListsLayout.heroRingOffsetX,
                  AppListsLayout.heroRingOffsetY,
                ),
              ),
            ),
            body,
          ],
        ),
      ),
    );
  }
}

/// The wide hero's display title: [name] with its last word in electric
/// teal ("Coffee club" with "club" teal). No full stop is added.
class NavyHeroDisplayTitle extends StatelessWidget {
  const NavyHeroDisplayTitle({super.key, required this.name});

  final String name;

  /// 48 sp display, pearl.
  static TextStyle? styleOf(ThemeData theme) {
    const size = AppListsLayout.heroWideTitle;
    return theme.textTheme.displaySmall?.copyWith(
      fontSize: size,
      fontWeight: AppTypeTokens.weightDisplay,
      height: AppTypeTokens.displayLineHeight,
      letterSpacing: size * AppTypeTokens.displayTracking,
      color: AppPalette.pearl,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = styleOf(Theme.of(context));
    final trimmed = name.trim();
    final cut = trimmed.lastIndexOf(' ') + 1;
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          TextSpan(text: trimmed.substring(0, cut)),
          TextSpan(
            text: trimmed.substring(cut),
            style: const TextStyle(color: AppPalette.tealElectric),
          ),
        ],
      ),
    );
  }
}
