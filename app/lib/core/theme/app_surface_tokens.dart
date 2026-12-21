part of 'app_theme.dart';

/// New-message picker geometry (dzeroth-mobile RecipientPicker; the tablet
/// and desktop mocks' dz.css `.search`, `.sect`, `.row`). Colours come from
/// the theme, shadows from [AppShadows].
abstract final class AppPickerLayout {
  // Phone: the raised pill and the 20 dp page gutter.
  static const double phoneGutter = 20;
  static const double phoneSearchTop = 12;
  static const double phoneSearchBottom = 4;
  static const double phoneSectionTop = 14;
  static const double phoneSectionBottom = 2;
  static const double phoneHandleSize = 13;

  // Tablet / desktop: the flat pill and the 16 dp `.row` gutter.
  static const double dialogGutter = 16;
  static const double dialogSectionTop = 20;
  static const double dialogSectionBottom = 8;
  static const double dialogHandleSize = 14;

  // Both.
  static const double searchHeight = 48;
  static const double rowPaddingV = 12;
  static const double rowGap = 12;
}

/// A post's active actions on dark surfaces (the dark theme and both
/// viewers' black panels): a warm rose like, the brand's Electric Teal
/// repost and an amber bookmark. Light surfaces use the deeper pairs on
/// [AppColors] (`like`, `repost`, `bookmark`), so every state clears 3:1.
abstract final class AppEngagement {
  static const Color liked = AppPalette.roseOnDark;
  static const Color reposted = AppPalette.tealElectric;
  static const Color bookmarked = AppPalette.amberOnDark;
}

/// The photo viewer's bottom panel, as X's phone app draws it over black
/// (measured on x.com): muted grey for idle icons and counts, and the
/// [AppEngagement] colours for liked, reposted and bookmarked.
abstract final class AppPhotoPanel {
  static const Color muted = Color(0xFF71767B);
  static const Color liked = AppEngagement.liked;
  static const Color reposted = AppEngagement.reposted;
  static const Color bookmarked = AppEngagement.bookmarked;

  /// The phone viewer's ⋮ menu: X's near-black surface, no border (sampled
  /// on the device).
  static const Color menu = Color(0xFF0B0B0C);

  /// The "Post your reply" pill and its icon buttons.
  static const Color replyField = Color(0xFF202327);

  /// X's grey pills and circles on the phone viewer (sampled on the device):
  /// the action pills, the Follow pill.
  static const Color pill = Color(0xFF1A2127);

  /// X's reply bar under the phone viewer (sampled on the device).
  static const Color replyBar = Color(0xFF141414);

  /// The phone reply bar's outline (X: one device pixel, so a hairline).
  static const Color replyBarOutline = Color(0xFF2F3336);

  /// The phone reply bar's least height and its side margins (X: 55 dp tall,
  /// 8 dp from the screen's sides).
  static const double replyBarHeight = 55;
  static const double replyBarMargin = AppSpacing.sm;

  /// The hold sheet's rows (X): 56 dp tall, the icon's box 32 dp in, so its
  /// glyph lands about 35 dp from the edge.
  static const double sheetRowHeight = 56;
  static const double sheetIconInset = 32;

  /// The panel is dark in both themes, so the dark theme's teal accent (the
  /// link colour of the feeds) is the one that reads on it.
  static const Color accent = AppPalette.tealElectric;

  /// The actions' width beside the author and caption on a landscape phone
  /// (the video viewer's full screen).
  static const double sideActionsWidth = 340;

  /// A person's verified tick on the black panel: the Teal family, a step
  /// below the brand tick's Electric Teal.
  static const Color verified = AppPalette.teal;

  /// Sizes (dp): the author's avatar, the viewer's avatar, the reply pill's
  /// height, and the action glyphs.
  static const double authorAvatar = 40;
  static const double replyAvatar = 32;
  static const double replyFieldHeight = 40;
  static const double actionIcon = AppIconSize.actionViewer;

  /// The phone viewer's action pills and circles (X): 40 dp tall.
  static const double pillHeight = 40.0;
}

/// The phone video viewer (X's, sampled on a Redmi K20 Pro): the scrubber
/// over the fixed control row, the row's glyphs and the time.
abstract final class AppVideoViewer {
  /// The scrubber: played, buffered and the rest of the track.
  static const Color scrubPlayed = Color(0xFFEFF3F4);
  static const Color scrubBuffered = Color(0xFF646464);
  static const Color scrubTrack = Color(0xFF3D3D3D);

  /// The control row's glyphs and the time label.
  static const Color control = Color(0xFFD9D9D9);
  static const Color time = Color(0xFF999999);

  /// The scrubber's drawn height at rest (X: 8 px, square ends) and while
  /// dragged (a rounded pill); its touch band is a tap target tall.
  static const double scrubHeight = 3;
  static const double scrubHeightActive = 12;

  /// The control row: its height above the system inset, its glyphs, and
  /// the room each control takes (48 dp apart).
  static const double rowHeight = 44;
  static const double controlIcon = 22;
  static const double timeSize = 15;

  /// The big "0:46 / 1:54" over the stage while the scrubber is dragged.
  static const double scrubReadoutSize = 26;

  /// The playback speeds the speed button steps through, and the one a long
  /// press holds.
  static const List<double> speeds = [1, 1.25, 1.5, 2];
  static const double holdSpeed = 2;

  /// The mini-player: its drop shadow, and the wash over the clip while its
  /// controls show.
  static const Color dockShadow = Color(0x66000000);
  static const Color dockScrim = Color(0x59000000);
}

/// The photo editor's colours (sampled from X): dark chrome over the photo
/// in both themes. [white] and [black] are also the text pills' colours in
/// the flattened image.
abstract final class AppPhotoEditor {
  static const Color black = Color(0xff000000);
  static const Color white = Color(0xffffffff);
  static const Color button = Color(0xff2a2a2a);
  static const Color label = Color(0xffe7e9ea);
  static const Color disabledPill = Color(0xff787a7a);
  static const Color danger = Color(0xfff4212e);

  /// The panels over the photo (Enhance's card, the filter strip).
  static const Color card = Color(0xff16181c);

  /// X's blue: the selected font chip and a dragged item's outline.
  static const Color accent = Color(0xff1d9bf0);

  /// A collage's empty cell, its `+`, and an unselected layout icon.
  static const Color emptyCell = Color(0xff151515);
  static const Color emptyCellIcon = Color(0xffa0a0a0);
  static const Color layoutIcon = Color(0xff787878);

  /// The box behind a burned-in video caption (85% black, as X draws it).
  static const Color captionBox = Color(0xd9000000);
}

/// Sizes of the post screens' redesign (PostPhoto, Composer, Drafts).
abstract final class AppPostsLayout {
  /// The photo viewer's round controls (close, previous, next, view post).
  static const double photoButton = 44;

  /// The pearl wash behind them, over the black stage.
  static const double photoButtonTint = 0.12;
  static const double photoScrimTopHeight = 120;
  static const double photoScrimBottomHeight = 220;

  /// The phone viewer: where its round Close and More options sit in the
  /// safe area's top corners (10 dp down; 20 dp in, as on X).
  static const double photoHeaderPadV = 10;
  static const double photoHeaderPadH = 20;

  /// The ALT chip (30 tall, 1.5 white border, radius 8, 12/800) and the alt
  /// text card above the row (navy, radius 12, 14/20).
  static const double photoAltChipHeight = 30;
  static const double photoAltChipBorder = 1.5;
  static const double photoAltChipRadius = AppRadius.sm;
  static const double photoAltChipText = 12;
  static const double photoAltChipPadH = 10;
  static const double photoAltCardRadius = AppRadius.md;
  static const double photoAltCardText = 14;
  static const double photoAltCardPadV = 10;
  static const double photoAltCardPadH = AppSpacing.smd;
  static const Color photoAltCard = AppPalette.navy2;

  /// The stage's bottom inset when the action row sits under the photo.
  static const double photoActionsInset = 150;

  /// The draft icon square of a Drafts row on the wide layouts, and its tint.
  static const double draftIcon = 40;
  static const double draftIconTint = 0.12;
}

/// Plans geometry (dzeroth-mobile, tablet and desktop Home, PlanDetail,
/// PlanPeople, PlanCreate, PlanEdit and MyPlans). Colours come from the
/// theme, shadows from [AppShadows].
abstract final class AppPlansLayout {
  // The plan page's hero: full width, rounded under, with the back and menu
  // circles in it.
  static const double heroRadius = 34;
  static const double heroButton = 44;
  static const double heroGutter = 24;

  // The list cards: the phone's 20 dp page gutter, the wide layouts' 16 dp.
  static const double phoneGutter = 20;
  static const double wideGutter = 16;

  // The list card's inner padding; "I'm in" lines up with the card's text.
  static const double cardPad = 20;
  static const double phoneCardPad = 14;
  static const double dateTileWidth = 58;
  static const double dateTileHeight = 64;

  // The compact rows of My plans (the tile, then eyebrow, title and time).
  static const double tileSize = 52;

  // A form lays Cost beside Open spots from this content width.
  static const double formPairMin = 480;
}

/// Lists geometry per screen size (dp): the phone mocks' 20 dp page gutter
/// and raised cards, and the tablet / desktop mocks' 16 dp flat `.row`s, hero
/// and section labels (dz.css). Colours come from the theme, gradients from
/// [AppGradients], shadows from [AppShadows].
abstract final class AppListsLayout {
  // Rows (Lists, a person's Lists, Manage pinned's "Add from your Lists").
  static const double phoneGutter = 20;
  static const double wideGutter = 16;
  static const double tileSize = 52;
  static const double tileRadius = 16;
  static const double phoneRowGap = 14;
  static const double wideRowGap = 12;
  static const double phoneRowPaddingV = 12;
  static const double wideRowPaddingV = 14;

  // Section titles: the phone's display h2 and the wide `.sect` label.
  static const double phoneSectionTop = 14;
  static const double phoneSectionTitle = 20;
  static const double wideSectionTop = 16;
  static const double wideSectionTitle = 19;
  static const double sectionBottom = 2;
  static const double sectLabelBottom = 8;

  // The page header's title and subtitle.
  static const double phoneTitle = 19;
  static const double wideTitle = 20;
  static const double phoneSubtitle = 12;
  static const double wideSubtitle = 13;

  // The List page's hero.
  static const double heroGutter = 24;
  static const double heroWideTop = 22;
  static const double heroWideBottom = 26;
  static const double heroWideRadius = 28;
  static const double heroPhoneBottom = 22;
  static const double heroPhoneTitle = 34;
  static const double heroWideTitle = 48;
  static const double heroPhoneBody = 14;
  static const double heroWideBody = 16;
  static const double heroPhoneStat = 14;
  static const double heroWideStat = 20;
  static const double heroButtonHeight = 40;
  static const double heroButtonGap = 10;
  static const double heroRingSize = 360;
  // The ring's centre: 120 dp past the right edge, 30 dp below the top.
  static const double heroRingOffsetX = 60;
  static const double heroRingOffsetY = 30;
  static const double heroRingAlpha = 0.14;
  static const double heroOutlineAlpha = 0.28;
  static const double heroIconFillAlpha = 0.08;
  static const double heroIconBorderAlpha = 0.14;

  // Manage pinned: the phone's raised row cards.
  static const double raisedPadding = 12;
  static const double raisedGap = 10;
  static const double pinnedTile = 40;
}

/// Messages geometry (dzeroth-mobile Conversations, DraftThread and Chat; the
/// tablet and desktop mocks' dz.css `.row`, `.bub`, `.search`). Phone gutters
/// are 20 dp, tablet and desktop 16 dp. Colours come from the theme, gradients
/// from [AppGradients].
abstract final class AppMessagesLayout {
  // Inbox rows.
  static const double phoneGutter = 20;
  static const double wideGutter = 16;
  static const double avatar = 50;
  static const double rowGap = 12;
  static const double rowPaddingV = 12;

  // The "Message requests" card: phone / tablet and desktop.
  static const double requestsRadiusPhone = 20;
  static const double requestsRadiusWide = 18;
  static const double requestsInsetPhone = 20;
  static const double requestsInsetWide = 12;
  static const double requestsTopPhone = 10;
  static const double requestsTopWide = 8;
  static const double requestsPaddingH = 14;
  static const double requestsPaddingV = 12;

  /// The card's teal tint (the mock's 10 %).
  static const double requestsTint = 0.10;

  // The desktop side column's "Select a conversation" card.
  static const double sideCardPaddingH = 28;
  static const double sideCardPaddingV = 32;

  // The thread header's avatar.
  static const double headerAvatar = 42;

  // Bubbles and the composer pill.
  static const double bubbleRadius = 22;
  static const double bubbleTail = 6;
  static const double bubblePaddingH = 16;
  static const double bubblePaddingV = 12;

  /// The caller's bubble glows (0 8 18 teal 28 %); the peer's lifts (0 8 18
  /// navy 12 %).
  static const List<BoxShadow> mineShadow = [
    BoxShadow(color: Color(0x4719D3BE), offset: Offset(0, 8), blurRadius: 18),
  ];
  static const List<BoxShadow> theirsShadow = [
    BoxShadow(color: Color(0x1F0D1528), offset: Offset(0, 8), blurRadius: 18),
  ];
  static const double composerPhone = 52;
  static const double composerWide = 50;
  static const double composerGap = 10;

  // The first-message hero: the rings behind the dot.
  static const double heroOrbit = 120;
  static const double heroOrbitInner = 22;
  static const double heroDot = 14;
  static const double heroRingOuterAlpha = 0.25;
  static const double heroRingInnerAlpha = 0.45;
  static const double heroRingInnerWidth = 1.5;
  static const double heroDotHaloAlpha = 0.35;
  static const double heroDotHalo = 4;
  static const double heroDotGlowAlpha = 0.45;
  static const double heroDotGlowBlur = 22;
  static const double heroDotGlowSpread = 6;

  // Encrypted thread rows: the lock before a system line, the widest the
  // own-device alert grows on desktop, and the dimmed bubble of a row on its way.
  static const double lineIcon = 14;
  static const double ownDeviceAlertMaxWidth = 480;
  static const double pendingOpacity = 0.6;
}

/// Geometry and colors of Screen 21, the phone Communities directory.
abstract final class AppCommunitiesPhone {
  static const headerHeight = 77.0;
  static const cardWidth = 170.0;
  static const cardHeight = 139.0;
  static const inset = 14.0;
  static const cardGap = 10.0;
  static const sectionGap = 22.0;
  static const tile = 44.0;
  static const tileRadius = 14.0;
  static const searchShadow = Color(0x1A0D1528);
  static const tealTile = (AppThread.highlight, AppPalette.tealText);
  static const navyTile = (AppPalette.navy, AppPalette.tealElectric);
  static const blueTile = (Color(0xFFE2EFFB), Color(0xFF1D4ED8));
  static const greenTile = (Color(0xFFDDF0DA), Color(0xFF2B8A3E));
  static const amberTile = (
    AppPalette.planOverviewLight,
    AppPalette.amberOnLight,
  );
}

/// Communities geometry from the directory and detail mocks.
abstract final class AppCommunitiesLayout {
  // Directory card: the phone's 52 dp tile, the tablet / desktop's 64 dp.
  static const double cardTilePhone = 52;
  static const double cardTileWide = 64;
  static const double cardPaddingPhone = 14;
  static const double cardPaddingVWide = 16;
  static const double cardPaddingHWide = 18;
  static const double cardNameWide = 17;

  // Community hero (tablet / desktop): a navy card under the bar.
  static const double heroPaddingTop = 22;
  static const double heroPaddingH = 24;
  static const double heroPaddingBottom = 26;
  static const double heroRadius = 28;
  static const double heroRingDiameter = 360;
  static const double heroRingEnd = -120;
  static const double heroRingTop = -150;
  static const double heroRingAlpha = 0.14;
}

/// Creator Studio, Advertise and Calls geometry per screen size (dp), from
/// the dzeroth-mobile, tablet and desktop mocks (dz.css `.empty`, `.card`,
/// `.display`). Colours come from the theme, gradients from [AppGradients].
abstract final class AppStudioLayout {
  /// The header's vertical padding on a phone (every Creator Studio state).
  static const double headerPaddingPhone = 14;

  // Creator Studio stat cards (phone 16 dp, tablet / desktop 18 x 20 dp).
  static const double pagePaddingPhone = 20;
  static const double pagePaddingWide = 16;
  static const double statGap = 12;
  static const double statPaddingPhone = 16;
  static const double statPaddingVWide = 18;
  static const double statPaddingHWide = 20;
  static const double statValuePhone = 28;
  static const double statValueWide = 32;

  // The coming-soon page: the phone centres it over teal rings, the tablet
  // and desktop start it at the leading edge.
  static const double comingPaddingPhone = 32;
  static const double comingPaddingVWide = 56;
  static const double comingPaddingHWide = 40;
  static const double tilePhone = 84;
  static const double tileRadiusPhone = 28;
  static const double tileGlowBlur = 34;
  static const double tileIconPhone = 40;
  static const double tileWide = 64;
  static const double tileRadiusWide = 22;
  static const double tileIconWide = 30;
  static const double eyebrowTopWide = 28;
  static const double eyebrowBottomWide = 10;
  static const double headlinePhone = 36;
  static const double headlineWide = 40;
  static const double bodyMaxWidth = 420;
  static const double actionWidthPhone = 240;
  static const double actionGap = 12;
  static const double phoneGap = 18;
}

/// The optional "Add a profile photo" step after sign-up (CreateProfile
/// mock's 84 dp dashed circle). Colours come from the theme.
abstract final class AppPhotoStepLayout {
  static const double circle = 84;
  static const double border = 1.5;
  static const double dash = 6;
  static const double dashGap = 4;
  static const double fillAlpha = 0.08;
  static const double cameraIcon = 26;
}

/// Article editor geometry (dzeroth-mobile, tablet and desktop Article
/// mocks): the dashed cover drop, the display title and the toolbar pill.
/// Colours come from the theme, shadows from [AppShadows].
abstract final class AppArticlesLayout {
  static const double gutter = 20;
  static const double phoneCoverHeight = 170;
  static const double wideCoverHeight = 220;
  static const double coverBorder = 1.5;
  static const double coverDash = 7;
  static const double coverDashGap = 5;
  static const double coverFillAlpha = 0.06;
  static const double phoneTitle = 34;
  static const double wideTitle = 44;
  static const double toolbarPadding = 4;
  static const double toolbarGap = 2;
}

/// Geometry and light-palette details of the Article reader.
abstract final class AppArticleReader {
  static const ink = Color(0xFF0D1528);
  static const prose = Color(0xFF2A3446);
  static const rule = Color(0xFFE6EAEE);

  /// A code block's surface on the light (Pearl) page.
  static const codeSurface = Color(0xFFF1F3F6);
  static const double toolbarHeight = 72;
  static const double toolbarInset = 8;
  static const double toolbarGap = 6;
  static const double actionSize = 48;
  static const double progressHeight = 3;
  static const double coverHeight = 210;
  static const double avatarSize = 36;
  static const double followHeight = 34;
  static const double followPadding = 15;
  static const double followTextSize = 13;

  /// The floating action pill: its widest, its gap to the screen's sides
  /// and bottom, and the space left under the last reply so the pill never
  /// covers it.
  static const double pillMaxWidth = 480;
  static const double pillMargin = 16;
  static const double pillReserve = 88;
}

/// Account pages (Change handle, Download my data, Delete account) and the
/// Premium and Reset password dialogs: the mocks' padded page with a display
/// headline and its actions, pinned to the bottom on the phone and inline
/// from 600 dp. Sizes are dp; headline sizes are [AppTypeTokens.displaySizes].
abstract final class AppAccountLayout {
  static const double pagePaddingH = 24;
  static const double pagePaddingTop = 20;
  static const double pagePaddingBottom = 32;
  static const double phoneHeadline = 36;
  static const double wideHeadline = 48;
  static const double dialogHeadline = 32;
  static const double sectionGap = 16;
  static const double actionsGap = 10;
  static const double actionsTop = 22;
}

/// Welcome (Main) geometry per screen size (dp), from the dzeroth-mobile,
/// tablet and desktop Main mocks: the brand mark and its spacing.
abstract final class AppWelcomeLayout {
  static const double markPhone = 36;
  static const double markWide = 96;
  static const double markRadiusPhone = 18;
  static const double markRadiusWide = 26;

  /// Gap from the wordmark to the mark on the phone page.
  static const double phoneMarkTop = 72;
  static const double phonePreviewWidth = 244;
  static const double phoneHeadlineSize = 38;
  static const List<(double, double)> phoneRings = [
    (110, .22),
    (180, .14),
    (250, .08),
  ];
  static const Offset phoneRingsCentre = Offset(195, 110);

  /// Gap from the mark to the eyebrow on tablet and in the desktop hero.
  static const double wideMarkGap = 24;

  /// Gap between stacked provider pills.
  static const double providerGap = 12;
}

/// Geometry of Explore, Bookmarks, Follow requests, Followers / Following,
/// Blocked / Muted and Edit profile (dzeroth-mobile, tablet and desktop mocks;
/// the tablet and desktop main columns are the same).
abstract final class AppExplorePeopleLayout {
  /// Follow requests on a phone: round 40 dp answers inside 48 dp targets.
  static const double answerButton = 40;
  static const double answerBorder = 1.5;

  /// Explore's ranked trend rows: the rank column's least width, its gap to
  /// the text, and the row's side padding on a phone and from 600 dp.
  static const double trendRankWidth = 24;
  static const double trendRankGap = 14;
  static const double trendPaddingPhone = 20;
  static const double trendPaddingWide = 16;

  /// Explore's section title size and the gap above a section (from the
  /// Explore reference), and the media grid skeleton's sizing
  /// (`ExploreMediaGridSkeleton`): its target tile width (columns = row
  /// width / this, 3 to [mediaMaxColumns]), the tile's width : height and
  /// its grid gap.
  static const double sectionTitleSize = 22;
  static const double sectionGap = 20;
  static const double mediaTileTarget = 150;
  static const int mediaMinColumns = 3;
  static const int mediaMaxColumns = 6;

  /// The media grid skeleton's columns on a tablet (600-1199), in both
  /// bands.
  static const int mediaTabletColumns = 4;
  static const double mediaTileAspect = 0.75;
  static const double mediaGap = 6;

  /// Edit profile: the flat band behind the avatar (a phone's inset card, a
  /// wide layout's full-width strip), how far the avatar hangs over its
  /// bottom edge, the surface-coloured ring round it, and the form's side
  /// padding on a phone and from 600 dp.
  static const double editBandPhone = 120;
  static const double editBandWide = 150;
  static const double editAvatarOverlap = 48;
  static const double editAvatarRing = 4;
  static const double editAvatarInsetPhone = 18;
  static const double editAvatarGap = 14;
  static const double editPaddingPhone = 20;
  static const double editPaddingWide = 16;
}

/// Settings geometry per screen size (dp): the phone mock's raised cards
/// (dzeroth-mobile Settings) and the tablet / desktop mocks' flat boxes and
/// category list (dz.css `.box`, `.row`, `.sect`, `.search`). Colours come
/// from the theme, gradients from [AppGradients], shadows from [AppShadows].
abstract final class AppSettingsLayout {
  // Phone page.
  static const double pagePaddingH = 20;
  static const double pagePaddingV = 16;
  static const double groupGap = 18;
  static const double labelGap = 8;
  static const double labelInset = 4;
  static const double raisedPadding = 4;
  static const double raisedRowMinHeight = 64;
  static const double raisedRowPaddingH = 14;
  static const double raisedRowPaddingV = 6;
  static const double raisedRowGap = 14;

  // Tablet / desktop.
  static const double flatRowPaddingH = 16;
  static const double flatRowPaddingV = 12;
  static const double flatRowGap = 12;
  static const double flatLabelTop = 20;
  static const double flatLabelBottom = 8;
  static const double searchHeight = 46;
  static const double searchPaddingH = 18;
  static const double searchGap = 10;
  static const double searchBottom = 10;
  static const double categoryPaddingV = 14;
  static const double selectedBarWidth = 3;

  /// Row titles in both looks: 15 sp, the UI weight.
  static const double titleSize = 15;
}

/// Splash, sign-in and sign-up geometry per screen size (dp), from the
/// dzeroth-mobile, tablet and desktop Splash / SignIn / SignUp mocks. Colours
/// come from the theme, gradients from [AppGradients].
abstract final class AppAuthLayout {
  // Teal rings: (diameter, alpha) from the inside out.
  static const List<(double, double)> phoneRings = [
    (112, .4),
    (208, .24),
    (320, .12),
  ];
  static const List<(double, double)> wideRings = [
    (180, .4),
    (300, .24),
    (420, .12),
    (600, .08),
    (820, .05),
  ];
  static const List<(double, double)> splashPhoneRings = [
    (140, .4),
    (260, .24),
    (400, .12),
    (560, .06),
  ];
  static const List<(double, double)> splashWideRings = [
    (220, .4),
    (380, .24),
    (560, .12),
    (760, .08),
    (980, .05),
  ];

  /// Phone ring centre, from the top-right corner.
  static const Offset phoneRingsFromTopEnd = Offset(60, 120);

  /// Tablet ring centre, from the top-right corner.
  static const Offset tabletRingsFromTopEnd = Offset(210, 260);

  // Phone page.
  static const double phonePaddingH = 24;
  static const double phonePaddingTop = 12;
  static const double phonePaddingBottom = 24;
  static const double phoneDisplaySize = 40;
  static const double phoneSignInDisplaySize = 30;
  static const double phoneFieldGap = 12;
  static const double phoneHeaderTop = 12;
  static const double phoneFieldsTop = 16;

  // Tablet page (one centred column).
  static const double tabletPaddingH = 64;
  static const double tabletPaddingV = 48;
  static const double tabletFormWidth = 540;

  // Desktop split: hero 1.6 : form 1.
  static const int desktopHeroFlex = 16;
  static const int desktopFormFlex = 10;
  static const double desktopHeroPaddingH = 72;
  static const double desktopHeroPaddingV = 56;
  static const double desktopFormPaddingH = 64;

  /// The form panel's side padding on the even split (landscape tablets,
  /// small laptops).
  static const double splitFormPaddingH = 40;

  /// The square behind each feature glyph in `AuthShowcase`'s rows.
  static const double showcaseGlyph = 40;

  /// Below this window height the showcase rows drop their detail line.
  static const double showcaseDetailMinHeight = 860;
  static const double desktopFormWidth = 470;
  static const double heroDisplayMax = 76;
  static const double heroDisplayMin = 56;
  static const double heroBodySize = 22;
  static const double heroBodyWidth = 520;

  /// Form headline on tablet and desktop.
  static const double wideDisplaySize = 52;

  // Shared form rhythm.
  static const double eyebrowGap = 14;
  static const double fieldsTop = 32;
  static const double fieldGap = 16;
  static const double fieldLabelGap = 6;

  /// The reserved request-error line above an auth submit button.
  static const double formErrorSlot = 32;
  static const double actionsGap = 14;
  static const double dividerGap = 22;
  static const double socialGap = 10;
  static const double socialHeight = 52;
  static const double socialMarkSize = 18;

  // Splash. The mark is centred on the window at the same size as the
  // Android, iOS and web launch screens draw it, so the hand-off from the
  // native splash to the first Flutter frame does not move or blink.
  static const double splashMark = 112;

  /// The teal halo round `AppBrandMark`.
  static const double brandMarkHalo = 10;
  static const double splashWordmarkPhone = 18;
  static const double splashWordmarkWide = 22;

  /// Gap from the mark's bottom edge to the wordmark.
  static const double splashGap = 28;
  static const double splashLoaderBottom = 64;

  /// The wash, rings and words fade in over this; the mark is there from the
  /// first frame.
  static const Duration splashReveal = Duration(milliseconds: 520);

  /// The loader shows only on a slow start (a session restore that takes
  /// longer than this); fast starts never flash it.
  static const Duration splashLoaderDelay = Duration(milliseconds: 900);
  static const Size splashPill = Size(22, 8);
  static const double splashPillGap = 10;
}

/// Profile hero geometry per screen size (dp), from the dzeroth-mobile
/// Profile mock (phone) and the tablet / desktop Profile mocks (they share one
/// hero, so one "wide" set serves both). The hero is navy in both brightness
/// modes, so its on-dark colours are tokens here; the rest comes from the
/// theme, [AppGradients] and [AppShadows].
abstract final class AppProfileLayout {
  /// Bottom corners of the hero.
  static const double heroRadius = 32;

  // Phone (< 600).
  static const double phonePaddingH = 20;
  static const double phonePaddingTop = 14;
  static const double phonePaddingBottom = 22;
  static const double phoneGap = 14;
  static const double phoneChipGap = 6;
  static const double phoneAvatar = 72;
  static const double phoneAvatarGap = 16;
  static const double phoneNameSize = 26;
  static const double phoneHandleSize = 15;
  static const double phoneBioSize = 15;
  static const double phoneStatValueSize = 20;
  static const double phoneStatLabelSize = 13;
  static const double phoneStatsPaddingV = 10;
  static const double phoneButtonHeight = 48;
  static const double phoneButtonGap = 10;
  static const double phoneIconButton = 44;

  // Tablet and desktop (>= 600).
  static const double widePaddingH = 24;
  static const double widePaddingTop = 14;
  static const double widePaddingBottom = 18;
  static const double wideGap = 12;
  static const double wideChipGap = 8;
  static const double wideAvatar = 88;
  static const double wideAvatarRing = 4;
  static const double wideAvatarGap = 18;
  static const double wideNameSize = 30;
  static const double wideHandleSize = 14;
  static const double wideBioSize = 15;
  static const double wideStatValueSize = 20;
  static const double wideStatLabelSize = 13;
  static const double wideStatsPaddingV = 10;
  static const double wideButtonHeight = 40;
  static const double wideButtonGap = 10;
  static const double wideIconButton = 40;

  /// Corner of the stats pill.
  static const double statsRadius = 20;

  /// A disabled action pill.
  static const double disabledOpacity = .5;

  static const double phoneAvatarRing = 3;

  // Teal rings behind the hero (diameter, alpha), centred this far from the
  // top-end corner.
  static const List<(double, double)> phoneRings = [
    (120, .35),
    (200, .22),
    (290, .12),
  ];
  static const Offset phoneRingsFromTopEnd = Offset(60, 90);
  static const List<(double, double)> wideRings = [(280, .14), (480, .14)];
  static const Offset wideRingsFromTopEnd = Offset(80, 40);

  /// The glow under the filled action pill (elevation, in dp).
  static const double pillGlowElevation = 8;
  static const Color pillGlow = AppShadows.primaryGlowColor;

  /// Letter spacing of the stat numbers (em).
  static const double statValueTracking = -0.02;

  /// Above this text scale the stats are rows and the avatar sits above the
  /// name.
  static const double largeTextScale = 1.3;

  // On-dark tokens (pearl and teal over the navy hero).
  static const Color onDarkFill = Color(0x14FAFAFA);
  static const Color onDarkBorder = Color(0x24FAFAFA);

  /// Focus, hover and pressed ink over the navy hero.
  static const Color onDarkInk = Color(0x1FFAFAFA);
  static const Color onDarkOutline = Color(0x47FAFAFA);
}

/// Scheduled posts geometry per screen size (dp): the dzeroth-mobile,
/// tablet and desktop Scheduled mocks' cards. The card itself is
/// `AppCard` (the `card` gradient, radius and shadow).
abstract final class AppScheduledLayout {
  // Phone list: 16 x 20 padding, 14 between cards.
  static const double phoneListPaddingH = 20;
  static const double phoneListPaddingV = 16;
  static const double phoneCardGap = 14;
  static const double phoneTimeSize = 13;
  static const double phoneTextSize = 15;
  static const double phoneTextGap = 10;

  // Tablet / desktop: 12 x 16 card margins, 18 x 20 padding.
  static const double wideCardGap = 24;
  static const double wideCardPaddingH = 20;
  static const double wideCardPaddingV = 18;
  static const double wideTimeSize = 14;
  static const double wideTextSize = 16;
  static const double wideTextGap = 10;
  static const double wideActionsGap = 14;

  /// The clock glyph sits on the time line's cap height.
  static const double iconTop = 2;
}

/// The phone Plus page (design screen 27): a full navy page with teal rings
/// at the top-right, a 56 dp header with the close X, and a Plus card.
abstract final class AppPremiumPhone {
  static const double headerHeight = 56;
  static const double headerPadH = AppSpacing.sm;
  static const double closeTarget = 44;
  static const double closeIcon = 22;
  static const double closeStroke = 2;

  /// Body padding `0 20 20`.
  static const double bodyPadH = 20;
  static const double bodyPadBottom = 20;

  /// Rings: radius and stroke alpha, centred this far in and down from the
  /// page's top-right corner.
  static const List<(double, double)> rings = [
    (90, .25),
    (150, .14),
    (205, .08),
  ];
  static const Offset ringsFromTopEnd = Offset(60, 60);

  static const double eyebrowSize = 13;
  static const double eyebrowSpacing = 2;
  static const double titleSize = 32;
  static const double titleHeight = 37 / 32;
  static const double titleSpacing = -0.8;
  static const double subtitleSize = 15;
  static const double subtitleGap = AppSpacing.sm;
  static const double cardTop = 18;

  /// The price card: radius 24, a 1.5 teal border and 18 dp padding.
  static const double cardRadius = 24;
  static const double cardBorder = 1.5;
  static const double cardPad = 18;
  static const double priceSize = 30;
  static const double periodSize = 14;
  static const double noteSize = 12;
  static const double perksTop = 14;
  static const double perkGap = 10;
  static const double perkSize = 15;
  static const double perkHeight = 21 / 15;
  static const double perkIcon = 20;
  static const double perkIconStroke = 2.6;

  /// The Get Plus pill.
  static const double buttonTop = 16;
  static const double buttonHeight = 54;
  static const double buttonRadius = 27;
  static const double buttonSize = 16;

  /// The footer: 12 / 18 text, 10 dp under the button.
  static const double footerTop = 10;
  static const double footerSize = 12;
  static const double footerHeight = 18 / 12;

  static const Color page = AppPalette.navy;
  static const Color card = AppPalette.navy2;
  static const Color accent = AppPalette.tealElectric;
  static const Color muted = AppPalette.mutedOnDark;
  // Brand light tone on navy (premium audit P3): pearl, not pure white.
  static const Color ink = AppPalette.pearl;
  static const Color onAccent = AppPalette.navy;
}

/// The phone Profile header (design screen 6): a white band with the wordmark
/// and round icon buttons, the 56 dp avatar beside the name, bio, counts and
/// two 36 dp pills. Colours come from the theme except the two the design
/// fixes (the status ink and the outline pill's border).
abstract final class AppProfilePhone {
  static const double padH = 16;
  static const double padTop = 10;
  static const double padBottom = 12;
  static const double iconButton = 36;
  static const double iconGap = 6;
  static const double wordmarkSize = 13;
  static const double wordmarkTracking = 3;
  static const double identityTop = 8;
  static const double avatar = 60;
  static const double avatarGap = 12;
  static const double nameSize = 22;
  static const double nameGap = 6;
  static const double statusTop = 8;
  static const double statusSize = 13;
  static const double handleSize = 14;
  static const double bioTop = 10;
  static const double bioSize = 15;
  static const double bioHeight = 1.4;
  static const double metaTop = 8;
  static const double metaSize = 13;
  static const double metaGap = 12;
  static const double countsTop = 4;
  static const double countsSize = 13;
  static const double countsGap = 16;
  static const double actionsTop = 6;
  static const double buttonHeight = 38;
  static const double buttonGap = 8;
  static const double buttonSize = 14;

  /// The status label's ink (`#19A394`).
  static const Color statusInk = Color(0xFF19A394);

  /// The outline pill's border on a light page (`#CBD5E1`).
  static const Color outlineLight = Color(0xFFCBD5E1);

  /// Media tab grid: three columns, 2 dp apart and around.
  static const int mediaColumns = 3;
  static const double mediaGap = 2;
}
