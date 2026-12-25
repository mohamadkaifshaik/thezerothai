part of 'app_theme.dart';

/// Semantic colours that the Material [ColorScheme] has no slot for.
///
/// Read them with `context.appColors`. State and role colours come from the
/// [AppPalette] token family; the primary action is flat teal
/// ([primaryFill]); buttons never carry a gradient.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.like,
    required this.repost,
    required this.live,
    required this.recommendation,
    required this.positive,
    required this.warning,
    required this.accentText,
    required this.secondaryOnRaised,
    required this.strongPillFill,
    required this.strongPillLabel,
    required this.disabledPillFill,
    required this.disabledPillLabel,
    required this.selectedRow,
    required this.scrim,
    required this.primaryFill,
    required this.primaryFillLabel,
    required this.dangerFill,
    required this.onDangerFill,
    required this.uiBorder,
    required this.hairline,
    required this.text2,
    required this.selectedIndicator,
    required this.navBarSurface,
    required this.navBarSelected,
    required this.navBarUnselected,
    required this.rule,
    required this.bookmark,
    required this.verified,
    required this.controlBorder,
    required this.tealTint,
    required this.dangerTint,
    required this.warningTint,
    required this.infoTint,
    required this.infoText,
    required this.sunkenFill,
  });

  /// Like heart and liked state: Rose Red in both themes.
  final Color like;

  /// Repost icon and reposted state: the brand teal (tealText on light,
  /// Electric Teal on dark).
  final Color repost;

  /// Bookmark icon when saved: the brand teal, as [repost].
  final Color bookmark;

  /// A Plus subscriber's verified tick: blue (a brand's tick is flat
  /// Electric Teal).
  final Color verified;

  /// Live broadcast indicator (danger family).
  final Color live;

  /// Recommendation / assistant notification icon (teal family).
  final Color recommendation;

  /// A positive status (available handle).
  final Color positive;

  /// A caution that does not block (amber): text and icons, AA on every
  /// surface step.
  final Color warning;

  /// Colour for small accent *text* (links, hashtags, "Show more"):
  /// tealText on light, tealElectric on dark.
  final Color accentText;

  /// Secondary text on a raised surface (cards with a fill).
  final Color secondaryOnRaised;

  /// The strong (inverse) pill: navy on light, pearl on dark.
  final Color strongPillFill;
  final Color strongPillLabel;

  /// A disabled pill: flat, same shape.
  final Color disabledPillFill;
  final Color disabledPillLabel;

  /// Fill of the selected row of a list (Settings).
  final Color selectedRow;

  /// Barrier colour behind drawers, dialogs and sheets.
  final Color scrim;

  /// The primary button / own-bubble fill, flat teal, and its label (navy on
  /// it: 9.61).
  final Color primaryFill;
  final Color primaryFillLabel;

  /// Destructive fills (both themes) and their label.
  final Color dangerFill;
  final Color onDangerFill;

  /// Boundary of fields, chips and outline buttons (>= 3:1).
  final Color uiBorder;

  /// Decorative divider only (translucent; never a component boundary).
  final Color hairline;

  /// Secondary-strong text (field labels, rail rows).
  final Color text2;

  /// Selected tab / chip indicator.
  final Color selectedIndicator;

  /// The floating navigation bar: navy in both themes (design F16).
  final Color navBarSurface;
  final Color navBarSelected;
  final Color navBarUnselected;

  /// A rule between rows and sections on a page (the post page, forms):
  /// light grey on Pearl, the hairline on Navy.
  final Color rule;

  /// The outline of a small control (a sort pill, a stepper).
  final Color controlBorder;

  /// A quiet teal fill (a highlighted match, a selected step, the tile of an
  /// icon); its ink is [accentText].
  final Color tealTint;

  /// Under something lost or refused; its ink is the theme's error colour.
  final Color dangerTint;

  /// Under something that needs a look; its ink is [warning].
  final Color warningTint;

  /// Under something new; its ink is [infoText].
  final Color infoTint;
  final Color infoText;

  /// A recessed area under content (the replies band, a field well).
  final Color sunkenFill;

  /// Photo viewers retain a dark canvas in both light and dark themes.
  static const photoBackground = Color(0xFF000000);
  static const onPhotoBackground = Color(0xFFFFFFFF);
  static const mediaDisclosureBackground = Color(0xb3000000);

  static const AppColors dark = AppColors(
    like: AppEngagement.liked,
    repost: AppEngagement.reposted,
    bookmark: AppEngagement.bookmarked,
    verified: AppPalette.verifiedBlue,
    live: AppPalette.dangerOnDark,
    recommendation: AppPalette.tealElectric,
    positive: AppPalette.tealElectric,
    warning: AppPalette.amberOnDark,
    accentText: AppPalette.tealElectric,
    secondaryOnRaised: AppPalette.mutedOnDark,
    strongPillFill: AppPalette.pearl,
    strongPillLabel: AppPalette.navy,
    disabledPillFill: AppPalette.darkContainerHighest,
    disabledPillLabel: AppPalette.mutedOnDark,
    selectedRow: AppPalette.darkContainerHigh,
    scrim: AppPalette.scrimDark,
    primaryFill: AppPalette.tealElectric,
    primaryFillLabel: AppPalette.navy,
    dangerFill: AppPalette.danger,
    onDangerFill: AppPalette.white,
    uiBorder: AppPalette.uiBorderOnDark,
    hairline: AppPalette.hairlineDark,
    text2: AppPalette.text2OnDark,
    selectedIndicator: AppPalette.tealElectric,
    navBarSurface: AppPalette.navy,
    navBarSelected: AppPalette.tealElectric,
    navBarUnselected: AppPalette.mutedOnDark,
    rule: AppPalette.hairlineDark,
    controlBorder: AppPalette.uiBorderOnDark,
    tealTint: AppPalette.tealSurfaceDark,
    dangerTint: AppPalette.dangerSurfaceDark,
    warningTint: AppPalette.warningSurfaceDark,
    infoTint: AppPalette.infoSurfaceDark,
    infoText: AppPalette.infoOnDark,
    sunkenFill: AppPalette.darkContainer,
  );

  static const AppColors light = AppColors(
    like: AppPalette.rose,
    repost: AppPalette.tealText,
    bookmark: AppPalette.tealText,
    verified: AppPalette.verifiedBlue,
    live: AppPalette.danger,
    recommendation: AppPalette.tealText,
    positive: AppPalette.tealText,
    warning: AppPalette.amberOnLight,
    accentText: AppPalette.tealText,
    secondaryOnRaised: AppPalette.mutedOnLight,
    strongPillFill: AppPalette.navy,
    strongPillLabel: AppPalette.pearl,
    disabledPillFill: AppPalette.lightContainerHighest,
    disabledPillLabel: AppPalette.mutedOnLight,
    selectedRow: AppPalette.lightContainerHigh,
    scrim: AppPalette.scrim,
    primaryFill: AppPalette.tealElectric,
    primaryFillLabel: AppPalette.navy,
    dangerFill: AppPalette.danger,
    onDangerFill: AppPalette.white,
    uiBorder: AppPalette.uiBorderOnLight,
    hairline: AppPalette.hairlineLight,
    text2: AppPalette.text2,
    selectedIndicator: AppPalette.tealText,
    navBarSurface: AppPalette.navy,
    navBarSelected: AppPalette.tealElectric,
    navBarUnselected: AppPalette.mutedOnDark,
    rule: AppPalette.notificationDividerLight,
    controlBorder: AppPostDetail.controlBorderLight,
    tealTint: AppPalette.tealSurfaceLight,
    dangerTint: AppPalette.dangerSurfaceLight,
    warningTint: AppPalette.warningSurfaceLight,
    infoTint: AppPalette.infoSurfaceLight,
    infoText: AppPalette.peopleBlue,
    sunkenFill: AppPalette.lightContainerHigh,
  );

  @override
  AppColors copyWith({
    Color? like,
    Color? repost,
    Color? live,
    Color? recommendation,
    Color? positive,
    Color? warning,
    Color? accentText,
    Color? secondaryOnRaised,
    Color? strongPillFill,
    Color? strongPillLabel,
    Color? disabledPillFill,
    Color? disabledPillLabel,
    Color? selectedRow,
    Color? scrim,
    Color? primaryFill,
    Color? primaryFillLabel,
    Color? dangerFill,
    Color? onDangerFill,
    Color? uiBorder,
    Color? hairline,
    Color? text2,
    Color? selectedIndicator,
    Color? navBarSurface,
    Color? navBarSelected,
    Color? navBarUnselected,
    Color? rule,
    Color? bookmark,
    Color? verified,
    Color? controlBorder,
    Color? tealTint,
    Color? dangerTint,
    Color? warningTint,
    Color? infoTint,
    Color? infoText,
    Color? sunkenFill,
  }) {
    return AppColors(
      like: like ?? this.like,
      repost: repost ?? this.repost,
      live: live ?? this.live,
      recommendation: recommendation ?? this.recommendation,
      positive: positive ?? this.positive,
      warning: warning ?? this.warning,
      accentText: accentText ?? this.accentText,
      secondaryOnRaised: secondaryOnRaised ?? this.secondaryOnRaised,
      strongPillFill: strongPillFill ?? this.strongPillFill,
      strongPillLabel: strongPillLabel ?? this.strongPillLabel,
      disabledPillFill: disabledPillFill ?? this.disabledPillFill,
      disabledPillLabel: disabledPillLabel ?? this.disabledPillLabel,
      selectedRow: selectedRow ?? this.selectedRow,
      scrim: scrim ?? this.scrim,
      primaryFill: primaryFill ?? this.primaryFill,
      primaryFillLabel: primaryFillLabel ?? this.primaryFillLabel,
      dangerFill: dangerFill ?? this.dangerFill,
      onDangerFill: onDangerFill ?? this.onDangerFill,
      uiBorder: uiBorder ?? this.uiBorder,
      hairline: hairline ?? this.hairline,
      text2: text2 ?? this.text2,
      selectedIndicator: selectedIndicator ?? this.selectedIndicator,
      navBarSurface: navBarSurface ?? this.navBarSurface,
      navBarSelected: navBarSelected ?? this.navBarSelected,
      navBarUnselected: navBarUnselected ?? this.navBarUnselected,
      rule: rule ?? this.rule,
      bookmark: bookmark ?? this.bookmark,
      verified: verified ?? this.verified,
      controlBorder: controlBorder ?? this.controlBorder,
      tealTint: tealTint ?? this.tealTint,
      dangerTint: dangerTint ?? this.dangerTint,
      warningTint: warningTint ?? this.warningTint,
      infoTint: infoTint ?? this.infoTint,
      infoText: infoText ?? this.infoText,
      sunkenFill: sunkenFill ?? this.sunkenFill,
    );
  }

  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    if (other is! AppColors) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      like: mix(like, other.like),
      repost: mix(repost, other.repost),
      live: mix(live, other.live),
      recommendation: mix(recommendation, other.recommendation),
      positive: mix(positive, other.positive),
      warning: mix(warning, other.warning),
      accentText: mix(accentText, other.accentText),
      secondaryOnRaised: mix(secondaryOnRaised, other.secondaryOnRaised),
      strongPillFill: mix(strongPillFill, other.strongPillFill),
      strongPillLabel: mix(strongPillLabel, other.strongPillLabel),
      disabledPillFill: mix(disabledPillFill, other.disabledPillFill),
      disabledPillLabel: mix(disabledPillLabel, other.disabledPillLabel),
      selectedRow: mix(selectedRow, other.selectedRow),
      scrim: mix(scrim, other.scrim),
      primaryFill: mix(primaryFill, other.primaryFill),
      primaryFillLabel: mix(primaryFillLabel, other.primaryFillLabel),
      dangerFill: mix(dangerFill, other.dangerFill),
      onDangerFill: mix(onDangerFill, other.onDangerFill),
      uiBorder: mix(uiBorder, other.uiBorder),
      hairline: mix(hairline, other.hairline),
      text2: mix(text2, other.text2),
      selectedIndicator: mix(selectedIndicator, other.selectedIndicator),
      navBarSurface: mix(navBarSurface, other.navBarSurface),
      navBarSelected: mix(navBarSelected, other.navBarSelected),
      navBarUnselected: mix(navBarUnselected, other.navBarUnselected),
      rule: mix(rule, other.rule),
      bookmark: mix(bookmark, other.bookmark),
      verified: mix(verified, other.verified),
      controlBorder: mix(controlBorder, other.controlBorder),
      tealTint: mix(tealTint, other.tealTint),
      dangerTint: mix(dangerTint, other.dangerTint),
      warningTint: mix(warningTint, other.warningTint),
      infoTint: mix(infoTint, other.infoTint),
      infoText: mix(infoText, other.infoText),
      sunkenFill: mix(sunkenFill, other.sunkenFill),
    );
  }
}

/// Shortcut for the semantic colours of the current theme.
extension AppColorsContext on BuildContext {
  /// The semantic colours of the current theme. A theme without the extension
  /// (a plain `MaterialApp` in a test, a third-party route) falls back to the
  /// palette of its brightness, never to null.
  AppColors get appColors {
    final theme = Theme.of(this);
    return theme.extension<AppColors>() ??
        (theme.brightness == Brightness.dark
            ? AppColors.dark
            : AppColors.light);
  }
}
