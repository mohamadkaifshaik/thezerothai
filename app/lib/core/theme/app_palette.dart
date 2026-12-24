part of 'app_theme.dart';

/// The sign-in providers' own colours, and the border of their buttons.
abstract final class AppAuthPalette {
  static const providerBorder = Color(0xFFDCE0D8);
  static const googleBlue = Color(0xFF4285F4);
  static const googleGreen = Color(0xFF34A853);
  static const googleYellow = Color(0xFFFBBC05);
  static const googleRed = Color(0xFFEA4335);
}

/// Raw redesign colour tokens (ADR-0033). The [ColorScheme]s and [AppColors]
/// read them; widgets read the theme, not these.
abstract final class AppPalette {
  static const dangerSurfaceLight = Color(0xFFFEE4E2);
  static const warningSurfaceLight = Color(0xFFFFF4E5);
  static const avatarGreen = Color(0xFF2B8A3E);
  static const avatarViolet = Color(0xFF6D3EB3);
  static const avatarMagenta = Color(0xFFAA356B);
  static const avatarTeal = Color(0xFF007A70);

  /// Group feed sender names on the light theme: each at least 5.7:1 on the
  /// white incoming bubble (teal ink, sky, violet, amber, rose, green, blue,
  /// magenta).
  static const groupSendersLight = <Color>[
    Color(0xFF087066),
    Color(0xFF0369A1),
    Color(0xFF7C3AED),
    Color(0xFF8A4B00),
    Color(0xFFBE123C),
    Color(0xFF2B6E3A),
    Color(0xFF1D4ED8),
    Color(0xFFAA356B),
  ];

  /// The same eight hues on the dark theme: each at least 7.6:1 on the navy
  /// incoming bubble (`#1B2A44`).
  static const groupSendersDark = <Color>[
    Color(0xFF19D3BE),
    Color(0xFF7DD3FC),
    Color(0xFFC4B5FD),
    Color(0xFFF5B942),
    Color(0xFFFDA4AF),
    Color(0xFF86EFAC),
    Color(0xFF93C5FD),
    Color(0xFFF9A8D4),
  ];

  /// The photo viewer's scrim: black at 60 %, and the same black clear (so
  /// the gradient does not pass through grey).
  static const Color photoScrim = Color(0x99000000);
  static const Color photoScrimClear = Color(0x00000000);
  static const Color navy = Color(0xFF0D1528);
  static const Color navy2 = Color(0xFF1B2A44);
  static const Color navyDeep = Color(0xFF08101F);
  static const Color pearl = Color(0xFFFAFAFA);
  static const Color white = Color(0xFFFFFFFF);
  static const Color teal = Color(0xFF12B8A6);

  static const Color tealElectric = Color(0xFF19D3BE);
  static const Color text2 = Color(0xFF2A3446);

  // Accessibility set.
  static const Color tealText = Color(0xFF087066);
  static const Color uiBorderOnLight = Color(0xFF7A8392);
  static const Color uiBorderOnDark = Color(0xFF7B879B);
  static const Color mutedOnLight = Color(0xFF5B6475);
  static const Color mutedOnDark = Color(0xFF9AA3B2);

  /// Danger fill (white label 6.57) and danger text on light (5.98).
  static const Color danger = Color(0xFFB42318);

  /// Danger text and icons on dark (D2): 6.53 on navy.
  static const Color dangerOnDark = Color(0xFFF97066);

  /// Caution amber: text and icons on light (about 6:1 on pearl) and on dark
  /// (about 10:1 on navy).
  static const Color amberOnLight = Color(0xFF8A4B00);
  static const Color amberOnDark = Color(0xFFF5B942);

  /// Disputed (Full Story): violet text and icons on light (6.3:1 on its
  /// tint, 6.8:1 on pearl) and on dark (7.1:1 on navy under its tint), so a
  /// disputed story never reads as the amber of one still developing.
  static const Color disputedOnLight = Color(0xFF6D28D9);
  static const Color disputedOnDark = Color(0xFFC4B5FD);
  static const Color disputedSurfaceLight = Color(0xFFF3EEFF);

  /// Decorative only; never for input, chip or button borders.
  static const Color hairlineLight = Color(0x140D1528);
  static const Color hairlineDark = Color(0x1AFAFAFA);
  static const Color scrim = Color(0x7A08101F);

  /// The dark theme's modal scrim: black at 64 %. The light scrim (navy-deep
  /// at 48 %) barely darkens the navy page, so a dialog or sheet on dark
  /// read as part of the page.
  static const Color scrimDark = Color(0xA3000000);

  // Dark container ladder (D4).
  static const Color darkContainerLowest = navyDeep;

  /// The dark theme's page (the owner's choice, 2026-12-23): a step below the
  /// brand [navy], which stays the ink, the hero and the launch splash.
  static const Color darkSurface = Color(0xFF0A1020);
  static const Color darkContainerLow = Color(0xFF121C33);
  static const Color darkContainer = Color(0xFF16223B);
  static const Color darkContainerHigh = navy2;
  static const Color darkContainerHighest = Color(0xFF22324F);

  // Light container ladder (PR 1.3). surface is pearl; Lowest and Container
  // are white.
  static const Color lightContainerLow = Color(0xFFFAF9F6);
  static const Color lightContainerHigh = Color(0xFFEEF1F4);
  static const Color notificationDividerLight = Color(0xFFE6EAEE);
  static const Color notificationUnreadLight = Color(0xFFF0FAF8);

  /// The like colour: Rose Red, the same on every surface by the owner's
  /// choice (2026-12-23). 4.5:1 on Pearl and 4.1:1 on the dark page.
  static const Color rose = Color(0xFFE11D48);

  /// A Plus subscriber's verified tick: the same blue on Pearl, Navy and
  /// black, by the owner's choice (2026-12-21); a brand's tick is Electric
  /// Teal.
  static const Color verifiedBlue = Color(0xFF1D9BF0);

  /// People and who may see something, as a mark on Pearl.
  static const Color peopleBlue = Color(0xFF1D4ED8);
  static const Color areaMapLand = Color(0xFFE8F0E3);
  static const Color areaMapWater = Color(0xFFC6D0B1);
  static const Color areaMapSelection = Color(0x2912B8A6);
  static const Color areaMapPark = Color(0xFFDCE6D6);
  static const Color areaMapLake = Color(0xFFA9CFD6);
  static const Color areaMapLandDark = Color(0xFF16223B);
  static const Color areaMapParkDark = Color(0xFF1B2C45);
  static const Color areaMapLakeDark = Color(0xFF1D4A5C);
  static const Color areaMapRoadDark = Color(0xFF2C3E5E);
  static const Color lightContainerHighest = Color(0xFFE6EAEE);
  static const Color amberTileLight = Color(0xFFFAF7EA);
  static const Color segmentedTrackLight = lightContainerHigh;
  static const Color communityIconTileLight = Color(0xFFCCFBF1);
  static const Color communityAvatarBlue = Color(0xFF0369A1);
  static const Color communityAvatarPurple = Color(0xFF7C3AED);
  static const Color mediaControlScrim = Color(0xBF0B0F14);
  static const Color mediaControlLight = Color(0xE6FFFFFF);
  static const Color mediaVideoPlayFill = Color(0xF20F766E);
  static const Color mediaDotInactiveLight = Color(0xFFCBD5E1);
  static const Color mediaPosterFallback = Color(0xFF3F3F46);

  /// text2 on dark: pearl at 80 % over navy (dz.css `.dark .field label`).
  static const Color text2OnDark = Color(0xFFC7C7C7);

  /// Fallback avatar backgrounds (initials). The first three take
  /// [avatarInkOnTint] (navy), the last, [avatarTintNavy], takes
  /// [avatarInkOnNavy] (pearl); every pair is at least 4.5:1.
  static const Color avatarTintSlate = Color(0xFFC9D3DC);
  static const Color avatarTintMint = Color(0xFFBFE9E2);
  static const Color avatarTintSand = Color(0xFFE3DCCB);
  static const Color avatarTintNavy = navy;
  static const List<Color> avatarTints = [
    avatarTintSlate,
    avatarTintMint,
    avatarTintSand,
    avatarTintNavy,
  ];
  static const Color avatarInkOnTint = navy;
  static const Color avatarInkOnNavy = pearl;

  /// Text field fill on dark: dz.css `rgba(250,250,250,.06)` (pearl at 6 %).
  static const Color fieldFillDark = Color(0x0FFAFAFA);

  // The avatar drawer (Quick Access Navigation Drawer): alternating tinted
  // tiles, the divider and the aqua corner glow. Decorative; labels and icons
  // keep the theme's text and primary colours (AA on every tint).
  static const Color drawerTileBlue = Color(0xFFE2EFFB);
  static const Color drawerTileTeal = Color(0xFFDCF4EF);
  static const Color drawerTileBlueDark = Color(0xFF172C48);
  static const Color drawerTileTealDark = Color(0xFF123A3C);
  static const Color drawerDividerLight = Color(0xFFCADFEF);
  static const Color drawerDividerDark = Color(0xFF2A3D5A);
  static const Color drawerGlowAqua = Color(0xFFD3F0F8);
  static const Color drawerGlowMint = Color(0xFFBDEBE3);
  static const Color drawerGlowAquaDark = Color(0xFF1A4458);
  static const Color drawerGlowMintDark = Color(0xFF14544F);

  // Reference colors for the redesigned phone screens.
  static const Color welcomeBody = Color(0xFFA4ACBA);
  static const Color welcomeEyebrow = Color(0xFFBEC8C7);
  static const Color welcomePlanGreen = Color(0xFFDDF0DA);
  static const Color welcomePlanSlate = Color(0xFF263042);
  static const Color welcomePlanShadow = Color(0x80060B17);
  static const Color welcomePlanMeta = Color(0xFFAEB8C7);
  static const Color welcomeParticipantRose = Color(0xFFC8AFA2);
  static const Color welcomeParticipantSlate = Color(0xFF465267);
  static const Color welcomeParticipantSage = Color(0xFFC6D0B1);
  static const Color attachmentCountScrim = Color(0xCC0B0F14);
  static const Color phoneSecondaryInk = Color(0xFF334155);
  static const Color settingsSignOutBorder = Color(0xFFFECDD3);
  static const Color settingsSectionInk = Color(0xFF475569);
  static const Color settingsCardShadow = Color(0x0D0F172A);
  static const Color phoneNavSelection = Color(0xFF123B44);

  /// The unread dot on the navy phone bar.
  static const Color phoneNavDot = Color(0xFFF43F5E);
}

/// Redesign gradients. Declared only here. Buttons have none: the primary
/// fill is flat teal ([AppColors.primaryFill], the owner's choice, 2026-12-23).
abstract final class AppGradients {
  /// The photo viewer's legibility wash behind its top and bottom controls:
  /// black at 60 % fading to nothing towards the picture.
  static const LinearGradient photoScrimTop = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppPalette.photoScrim, AppPalette.photoScrimClear],
  );

  /// Behind full screen's controls, over a clip that may be bright: white
  /// text reads on it up to the author's row.
  static const LinearGradient videoScrim = LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: [Color(0xD9000000), Color(0xB3000000), AppPalette.photoScrimClear],
    stops: [0, 0.7, 1],
  );
  static const LinearGradient photoScrimBottom = LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: [AppPalette.photoScrim, AppPalette.photoScrimClear],
  );
  static const LinearGradient card = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppPalette.white, AppPalette.lightContainerHigh],
  );
  static const LinearGradient darkCard = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppPalette.navy2, AppPalette.navy],
  );

  /// The community cover band (Community.dc.html `.cover`): a diagonal
  /// navy wash under the teal rings.
  static const LinearGradient communityCover = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppPalette.navy2, AppPalette.navy],
  );

  /// dz.css `.hero`: radial-gradient(120% 120% at 85% 0%, ...).
  static const RadialGradient hero = RadialGradient(
    center: Alignment(0.7, -1),
    radius: 1.2,
    colors: [AppPalette.navy2, AppPalette.navy, AppPalette.navyDeep],
    stops: [0, 0.55, 1],
  );

  /// The dark splash wash (dzeroth-mobile Splash.html): radial-gradient(90%
  /// 60% at 50% 45%, navy2, navy 55%, navyDeep).
  static const RadialGradient splash = RadialGradient(
    center: Alignment(0, -.1),
    radius: .9,
    colors: [AppPalette.navy2, AppPalette.navy, AppPalette.navyDeep],
    stops: [0, .55, 1],
  );
}

/// The decorative corner glow of the avatar drawer header: a large aqua
/// disc and a smaller mint one over it, faded to transparent at the edge.
abstract final class AppDrawerGlow {
  static const RadialGradient aquaLight = RadialGradient(
    colors: [AppPalette.drawerGlowAqua, Color(0x00D3F0F8)],
    stops: [0.6, 1],
  );
  static const RadialGradient mintLight = RadialGradient(
    colors: [AppPalette.drawerGlowMint, Color(0x00BDEBE3)],
    stops: [0.6, 1],
  );
  static const RadialGradient aquaDark = RadialGradient(
    colors: [AppPalette.drawerGlowAquaDark, Color(0x001A4458)],
    stops: [0.6, 1],
  );
  static const RadialGradient mintDark = RadialGradient(
    colors: [AppPalette.drawerGlowMintDark, Color(0x0014544F)],
    stops: [0.6, 1],
  );
}

/// Redesign shadows (outer parts only; Flutter has no inset shadow).
abstract final class AppShadows {
  static const navy12 = Color(0x1F0D1528);
  static const navy5 = Color(0x0D0D1528);

  static const List<BoxShadow> card = [
    BoxShadow(color: Color(0x2E0D1528), offset: Offset(0, 11), blurRadius: 25),
  ];
  static const List<BoxShadow> brand = [
    BoxShadow(color: Color(0x380D1528), offset: Offset(0, 11), blurRadius: 25),
  ];
  static const List<BoxShadow> primaryGlow = [
    BoxShadow(color: primaryGlowColor, offset: Offset(0, 10), blurRadius: 26),
  ];

  /// The teal of [primaryGlow] (the profile hero's avatar and pill glows).
  static const Color primaryGlowColor = Color(0x5919D3BE);

  /// The floating bar's shadow (Dz artboards: 0 10px 24px rgba(15,23,42,.28)).
  static const List<BoxShadow> navBar = [
    BoxShadow(color: Color(0x470F172A), offset: Offset(0, 10), blurRadius: 24),
  ];

  /// The round header action and similar soft raised circles (Dz artboards:
  /// 0 1px 4px rgba(15,23,42,.08)).
  static const List<BoxShadow> softRaised = [
    BoxShadow(color: Color(0x140F172A), offset: Offset(0, 1), blurRadius: 4),
  ];

  /// The teal FAB's glow (Dz artboards: 0 8px 20px rgba(20,184,166,.35)).
  static const List<BoxShadow> fab = [
    BoxShadow(color: Color(0x5914B8A6), offset: Offset(0, 8), blurRadius: 20),
  ];

  /// The raised search pill of the phone results header (dzeroth-mobile
  /// SearchResults: 0 6px 16px rgba(13,21,40,.06)).
  static const List<BoxShadow> searchRaised = [
    BoxShadow(color: Color(0x0F0D1528), offset: Offset(0, 6), blurRadius: 16),
  ];
}

/// The small marks on the photos of Notifications: a fill and its ink, on
/// Pearl and on dark.
enum AppNotificationMark {
  like(
    (Color(0xFFFFE4E8), AppPalette.rose),
    (Color(0xFF43182A), AppPalette.rose),
  ),
  plan(
    (AppPalette.drawerTileTeal, AppPalette.tealText),
    (AppPalette.drawerTileTealDark, AppPalette.tealElectric),
  ),

  /// Something you count on is not what it was.
  change(
    (Color(0xFFFFF1DC), AppPalette.amberOnLight),
    (Color(0xFF33280F), AppPalette.amberOnDark),
  ),
  people(
    (AppPalette.drawerTileBlue, AppPalette.peopleBlue),
    (Color(0xFF172C48), Color(0xFF93C5FD)),
  ),
  words(
    (Color(0xFFE2E7EC), AppPalette.navy),
    (Color(0xFF22324F), AppPalette.pearl),
  );

  const AppNotificationMark(this.light, this.dark);

  final (Color, Color) light;
  final (Color, Color) dark;
}
