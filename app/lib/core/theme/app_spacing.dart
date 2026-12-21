part of 'app_theme.dart';

abstract final class AppFollowRequests {
  static const noticeLight = Color(0xFFDCF4EF);
  static const noticeInkLight = Color(0xFF2A3446);
  static const declineBorderLight = Color(0xFF7A8392);
  static const avatarTints = [
    Color(0xFFC2255C),
    Color(0xFF2B8A3E),
    Color(0xFF8A4B00),
    Color(0xFF354BA2),
    Color(0xFF644398),
  ];
}

/// The colour of one tile in the phone composer's attachment tray.
enum ComposerTrayTone { blue, green, cyan, pink, amber, violet }

/// The phone composer's attachment tray: a pastel circle per tile with its
/// icon in a deeper shade of the same hue (at least 3:1 on the circle), and
/// on dark a tinted circle with a lighter icon.
abstract final class AppComposerTray {
  static const _ink = {
    ComposerTrayTone.blue: Color(0xFF2F6FDB),
    ComposerTrayTone.green: Color(0xFF1E8A4C),
    ComposerTrayTone.cyan: Color(0xFF13809E),
    ComposerTrayTone.pink: Color(0xFFC42F5E),
    ComposerTrayTone.amber: Color(0xFFA86F00),
    ComposerTrayTone.violet: Color(0xFF7446D4),
  };
  static const _fill = {
    ComposerTrayTone.blue: Color(0xFFE3ECFB),
    ComposerTrayTone.green: Color(0xFFDDF3E4),
    ComposerTrayTone.cyan: Color(0xFFDDF1F8),
    ComposerTrayTone.pink: Color(0xFFFBE3EA),
    ComposerTrayTone.amber: Color(0xFFFDF1D6),
    ComposerTrayTone.violet: Color(0xFFECE5FB),
  };

  /// The tray's raised sheet: white on light, the raised surface on dark.
  static Color sheet(BuildContext context) {
    final theme = Theme.of(context);
    return theme.brightness == Brightness.light
        ? AppPalette.white
        : theme.colorScheme.surfaceContainerHigh;
  }

  /// The soft shadow above the sheet.
  static const sheetShadow = Color(0x140D1B24);

  /// The circle and icon colours of a tile.
  static (Color fill, Color ink) tone(
    BuildContext context,
    ComposerTrayTone tone,
  ) {
    final ink = _ink[tone]!;
    if (Theme.of(context).brightness == Brightness.light) {
      return (_fill[tone]!, ink);
    }
    return (
      ink.withValues(alpha: 0.24),
      Color.lerp(ink, AppPalette.white, 0.5)!,
    );
  }
}

abstract final class AppPostDetail {
  static const ruleLight = Color(0xFFE6EAEE);
  static const controlBorderLight = Color(0xFFCBD5E1);
  static const repliesBackgroundLight = Color(0xFFEEF1F4);
  static const inkLight = Color(0xFF0D1528);
  static const mutedLight = Color(0xFF5B6475);
  static const actionLight = Color(0xFF475569);
  static const disabledLight = Color(0xFFE2E8F0);
  static const authorFillLight = Color(0xFFCCFBF1);
  static const authorInkLight = Color(0xFF115E59);

  static Color rule(BuildContext context) {
    final theme = Theme.of(context);
    return theme.brightness == Brightness.light
        ? ruleLight
        : theme.colorScheme.outlineVariant;
  }

  static Color controlBorder(BuildContext context) {
    final theme = Theme.of(context);
    return theme.brightness == Brightness.light
        ? controlBorderLight
        : theme.colorScheme.outline;
  }

  /// The phone "Post your reply" bar (the photo viewer's, in the app's
  /// theme): white in light, a raised surface in dark.
  static Color replyBarFill(BuildContext context) {
    final theme = Theme.of(context);
    return theme.brightness == Brightness.light
        ? AppPalette.white
        : theme.colorScheme.surfaceContainerHigh;
  }
}

/// Colors and dimensions of the phone self-thread artboard.
abstract final class AppThread {
  static const canvas = Color(0xFFFAFAFA);
  static const highlight = Color(0xFFDCF4EF);
  static const rail = Color(0xFF8FBFBC);
  static const positionInk = Color(0xFF334155);
  static const addBorder = Color(0xFF9AA3B2);

  // Screen 41 (thread with replies).
  /// The opened post's tint.
  static const openPost = Color(0xFFE6F0EF);

  /// The "Author" tag's fill (its ink is [AppPalette.tealText]).
  static const authorFill = Color(0xFFDCF4EF);

  /// A reply the viewer just sent.
  static const ownReply = Color(0xFFF0FAF8);

  /// The thin rail beside replies to a reply.
  static const nestedRail = Color(0xFFE6EAEE);

  /// The short line before "Show N more replies".
  static const moreLine = Color(0xFFC9D3DC);

  /// The "On: ..." chip behind a reply to an earlier post.
  static const contextChip = Color(0xFFEEF1F4);

  /// The reply box's pill border.
  static const replyBoxBorder = Color(0xFF9AA3B2);

  static const double nestedAvatar = 32;
  static const double nestedIndent = 52;
  static const double moreIndent = 68;
  static const double moreHeight = 44;
  static const double replyBoxAvatar = 36;
  static const double replyBoxPill = 42;
  static const double replyBoxBorderWidth = 1.5;
  static const double statusDot = 7;

  static const double avatar = 40;
  static const double rowTop = 14;
  static const double railGap = 4;
  static const double railWidth = 2;
}

/// Colors and dimensions of the phone reply page (screen 42).
abstract final class AppReplyPage {
  static const double headerHeight = 60;
  static const double closeTarget = 44;
  static const double titleSize = 20;
  static const double sendHeight = 40;
  static const double bodyTop = 14;
  static const double bodyGutter = 16;
  static const double columnGap = 12;
  static const double metaSize = 15;
  static const double targetLine = 21;
  static const int targetMaxLines = 4;
  static const double replyingToSize = 13;
  static const double fieldSize = 17;
  static const double fieldLine = 25;
  static const double fieldMinHeight = 120;
  static const double photoHeight = 180;
  static const double photoRadius = 16;
  static const double removeTarget = 40;
  static const double removeDot = 28;
  static const double altHeight = 28;
  static const double altSize = 12;
  static const double toolTarget = 44;
  static const double toolIcon = 22;
  static const double counterSize = 13;
  static const double sheetRadius = 32;
  static const double actionHeight = 52;

  /// The rail from the answered post down to the viewer's avatar.
  static const Color rail = Color(0xFFC9D3DC);

  /// The "+ ALT" chip's fill (navy-deep at 80 %).
  static const Color altFill = Color(0xCC08101F);

  /// The "Discard reply?" sheet's outlined button.
  static const Color keepBorder = Color(0xFF7A8392);

  /// The answered post's text.
  static const Color targetInk = Color(0xFF2A3446);
}

/// Design tokens shared by every screen. Never hard-code a `Color(0x...)` or
/// a raw size outside this file.
///
/// The colour system is the redesign of ADR-0033 (with amendment 1): pearl
/// and navy surfaces, teal actions, and gradients only where the design
/// defines them ([AppGradients]). The ADR's accessibility corrections
/// override the design tokens where they conflict (teal text on light is
/// [AppPalette.tealText]; borders reach 3:1; danger text on dark is
/// [AppPalette.dangerOnDark]). Sizes are dp; the sizes below
/// were measured on x.com and migrate section by section.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;

  /// The 12dp step X uses for card top padding and several gaps.
  static const double smd = 12;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;

  /// Minimum interactive target size for accessibility (48dp rule).
  static const double minTapTarget = 48;

  /// Between a post action's glyph and its count.
  static const double actionGap = 6;

  /// Between two post actions (icon plus count) in the packed row.
  static const double actionItemGap = 20;

  /// Minimum width of a short filled action button (an app-bar "Save").
  static const double minButtonWidth = 72;

  /// Vertical content padding of a text field (dz.css `.field`: 16 x 13).
  static const double fieldVertical = 13;
}

/// Icon sizes (dp). Visuals sit inside a 48dp tap target.
abstract final class AppIconSize {
  /// Verified badge, small inline glyphs.
  static const double sm = 16;
  static const double md = 20;
  static const double lg = 24;
  static const double xl = 40;

  /// Small action glyphs outside the post row (dz.css `.acts`, 18 px).
  static const double action = 18;

  /// The post action row glyph in a feed row (DzHome: 19 px icons in 44 dp
  /// boxes). Was [action] (18) before the Dz redesign.
  static const double postAction = 19;

  /// The five-icon row of the opened post (DzPost: 21 px in 48 dp boxes).
  static const double actionDetail = 21;

  /// The photo viewer's action row (ZPhotoViewer: 22 px in 48 dp boxes).
  static const double actionViewer = 22;

  /// Drawn box of a post action in a feed row (DzHome, DzThread: 44 px high,
  /// 10 dp of side padding around the glyph and count; Save and Share are
  /// 44 x 44). The tap area still grows to AppSpacing.minTapTarget (48)
  /// around it (`AppTapArea`), without changing the layout.
  static const double actionTarget = 44;

  /// The spread rows' boxes (DzPost, ZPhotoViewer: 48 x 48), and the boxes
  /// of the distributed row on tablet and desktop.
  static const double actionTargetSpread = 48;
  static const double actionSidePadding = 10;

  /// Space between a glyph and its count (DzHome `gap: 5px`).
  static const double actionCountGap = 5;
}

/// The opened post on its post page: text 17dp on a 24dp line on phones (the
/// mobile PostDetail design), 21dp at 1.4 from the tablet width up (the
/// tablet and desktop PostDetail designs); action glyphs a step above the
/// list rows.
abstract final class AppFocalPost {
  static const double bodySize = 19;
  static const double bodyLineHeight = 27;
  static const double bodySizeWide = 21;
  static const double bodyLineHeightWide = 29.4;
  static const double actionIcon = AppIconSize.actionDetail;

  /// Below 600dp the actions use the same 21 px glyph as the DzPost artboard
  /// (it was the list size, 18, before the Dz redesign) and the avatar is
  /// 48dp.
  static const double actionIconPhone = AppIconSize.actionDetail;
  static const double phoneAvatar = 48;
}

/// Opacity levels for tints over a surface.
abstract final class AppOpacity {
  /// Tint of a highlighted (for example unread) row: a hint, never the only
  /// signal.
  static const double rowTint = 0.08;

  /// Fill of the leading result bar of a poll (accent over the surface); the
  /// other bars use the border colour. Text over it keeps AA in both themes.
  static const double pollLeadingBar = 0.35;

  /// The thread rail between connected posts: the accent at this alpha.
  static const double threadRail = 0.35;
}

/// Page-level layout widths (dp) of the desktop/web shell.
abstract final class AppLayout {
  /// Widest the main (feed) column grows; wider windows centre it between
  /// 1dp borders.
  static const double mainColumnMaxWidth = AppSize.contentMax;

  /// Fixed width of the right-hand column shown from [AppBreakpoints.desktop].
  static const double sideColumnWidth = AppSize.sideColumn;

  /// Widest a conversation state notice grows (it centres above the composer).
  static const double stateNoticeMaxWidth = 720;
}

abstract final class AppRadius {
  /// A single post image frame (X: 16).
  static const double postMedia = 16;

  /// A tile in the several-images row (X: 8).
  static const double postMediaTile = 8;

  /// Legacy, migrate in sections.
  static const double sm = 8;

  /// Legacy, migrate in sections.
  static const double md = 12;

  /// Legacy, migrate in sections.
  static const double lg = 16;

  /// Legacy, migrate in sections.
  static const double pill = 999;

  // Redesign tokens (ADR-0033).
  static const double card = 24;
  static const double cardSmall = 20;
  static const double field = 16;
  static const double tile = 14;
  static const double bubble = 22;
  static const double bubbleTail = 6;
  static const double sheetTop = 32;

  /// Menus, popup menus and snackbars.
  static const double menu = 16;
}

/// Responsive layout breakpoints (window width, dp).
abstract final class AppBreakpoints {
  /// Phones end here: the tablet layouts start at this width.
  static const double mobile = 600;

  /// The Material 3 *expanded* boundary inside the tablet range: 600-839 is
  /// band A (one fluid column), 840-1199 band B (two panes).
  static const double expanded = 840;

  /// Desktop from: the persistent left sidebar and wide multi-pane layouts
  /// start at this width.
  static const double desktop = 1200;
}

/// The Follow button, as on x.com (measured 2026-11): a 32dp pill (36dp
/// large) inside a 48dp hit target. Its colours are fixed per theme, not
/// taken from the brand palette.
abstract final class AppFollowButton {
  static const double heightCompact = 32;
  static const double heightLarge = 36;
  static const double paddingH = 16;
  static const double minWidth = 77;
  static const double fontCompact = 14;
  static const double fontLarge = 15;
  static const double borderWidth = 1;
  static const double spinner = 16;
  static const double disabledOpacity = 0.5;

  /// The keyboard focus ring: width and the gap between it and the pill.
  /// The Message circle that sits beside Follow on a profile hero (X): the
  /// icon inside a 36dp outlined circle, in a 48dp hit target.
  static const double circleIcon = 20;
  static const double focusRingWidth = 2;
  static const double focusRingGap = 2;

  /// Follow, dark theme: pale fill, near-black label.
  static const Color darkFill = Color(0xFFEFF3F4);
  static const Color darkFillText = Color(0xFF0F1419);

  /// Follow, light theme: near-black fill, white label.
  static const Color lightFill = Color(0xFF0F1419);
  static const Color lightFillText = Color(0xFFFFFFFF);

  /// Following / Requested outline.
  static const Color darkBorder = Color(0xFF536471);
  static const Color lightBorder = Color(0xFFCFD9DE);

  /// Unfollow / Cancel on hover or press, and the Unblock fill.
  static const Color danger = Color(0xFFF4212E);
  static const Color dangerBorder = Color(0x80F4212E);
  static const Color dangerFill = Color(0x1AF4212E);
  static const Color onDanger = Color(0xFFFFFFFF);
}

/// Sizes of the shared chrome (dp), measured on x.com 2026-10-22 and divided
/// by the verified 1.25 display scale.
abstract final class AppSize {
  /// Post media (X style, full body width): a single image is as wide as the
  /// body column at its own aspect ratio, clamped only at the extremes
  /// ([postMediaPortraitAspect] 9:16 tallest, [postMediaLandscapeAspect] 3:1
  /// widest; beyond them it is center-cropped). Several images share one
  /// height (see `PostMedia.rowHeight`).
  static const double postMediaLandscapeAspect = 3;
  static const double postMediaPortraitAspect = 9 / 16;

  /// The aspect used when a ref has no stored size (4:5).
  static const double postMediaDefaultAspect = 4 / 5;

  /// Row height rule, as fractions of the column width: at most
  /// [postMediaRowMaxHeightFraction]; three or more tiles use
  /// [postMediaRowAreaFraction] / the mean of the first two tiles' aspects
  /// (two tiles fill the column).
  static const double postMediaRowMaxHeightFraction = 1.243;
  static const double postMediaRowAreaFraction = 0.591;

  /// The tallest a single frame grows on tablet and desktop (its width
  /// shrinks to keep the ratio). Phones are capped by 9:16. Rows are not
  /// held to this: X's rows reach [postMediaRowMaxHeightFraction] x column.
  static const double postMediaMaxSingleHeight = 520;

  /// A reply's media in the thread is held to this height at every width (a
  /// 9:16 photo is 158 x 280 instead of filling the screen); its width shrinks
  /// to keep the ratio, so nothing is cropped. Rows of several are held to
  /// [postMediaReplyRowHeight].
  static const double postMediaReplyMaxHeight = 280;
  static const double postMediaReplyRowHeight = 200;

  /// A post's single photo or video on a phone, in the feed and on the post
  /// page: held to this height (X's tile: a 9:16 clip is about 225 x 400
  /// instead of nearly the whole screen); its width shrinks to keep the
  /// ratio.
  static const double postMediaPhoneMaxHeight = 400;

  /// The post being answered, previewed in the reply composer: smaller still,
  /// so the field stays on screen.
  static const double postMediaPreviewMaxHeight = 200;
  static const double postMediaPreviewRowHeight = 120;

  /// The gap between tiles in the media row.
  static const double postMediaRowGap = 4;

  /// iOS keeps this much of the screen's left edge free for the system back
  /// swipe: a bled media row starts its scroll area here, not at the edge.
  static const double iosBackSwipeEdge = 20;

  /// The article card in a feed: a 16:9 cover over the text on a phone;
  /// from [articleCardWideWidth] the cover moves to the start (4:3, this
  /// fraction of the width) and the text sits beside it. A card never grows
  /// taller than [articleCardMaxCoverHeight] of cover.
  static const double articleCardCoverAspect = 16 / 9;
  static const double articleCardWideWidth = 520;
  static const double articleCardWideCoverFraction = 0.38;
  static const double articleCardMaxCoverHeight = 280;

  /// A wide card (cover beside the text) is never shorter than this.
  static const double articleCardWideMinHeight = 150;

  /// One row of a header: the top bar row, and the tab row below it.
  static const double headerRow = 53;

  /// The Dz header variants' row, as the canvas renders it. The artboards
  /// have no shared `box-sizing` rule (no `* {}` reset in any `.dc.html` or
  /// in canvas.json; `border-box` appears only inline on a few inputs,
  /// toggles and badges), so their headers are CSS `content-box`:
  /// `height: 60px` + `padding: 8px` top and bottom = a 76 dp row, and the
  /// 1 dp `border-bottom` below it ([dzHeaderBorder]), 77 dp in all.
  /// 40 dp avatar, 44 dp action.
  static const double dzHeaderRow = 76;

  /// The hairline under a Dz header, outside its row (content-box border).
  static const double dzHeaderBorder = 1;

  /// Other rendered header rows (content-box, border excluded): DzPost
  /// `52 + 2x8` = 68 (69 with the border), DzThread and DzCompose
  /// `56 + 2x8` = 72, and the DzHome top row `56 + 2x8` = 72 over a
  /// [dzTabRow] tab row.
  static const double dzHeaderRowPost = 68;
  static const double dzHeaderRowCompact = 72;

  /// The Dz feed tab row (DzHome, DzMedia: `height: 46px`, no vertical
  /// padding) and the DzProfile one (50).
  static const double dzTabRow = 46;
  static const double dzTabRowProfile = 50;
  static const double dzHeaderAvatar = 40;
  static const double dzHeaderAction = 44;

  /// Thickness of the active-tab bar (it is as wide as the label).
  static const double tabIndicator = 4;

  /// Horizontal padding on each side of a content-sized tab label: the label
  /// gap is 2x this (X: about 43dp on phones, 61dp on wide screens).
  static const double tabPaddingNarrow = 22;
  static const double tabPaddingWide = 30;

  /// Bottom navigation bar height (X: 54; ours keeps the 56dp M3 height).
  static const double bottomNav = 56;

  /// Pitch of the items of the left navigation rail.
  static const double navRailItem = 50;

  /// Rows of the avatar drawer and of the Settings list.
  static const double drawerRow = 56;
  static const double settingsRow = 48;

  /// Chat / Lists style rows (48dp avatar or thumbnail).
  static const double listRow = 72;

  /// The feed column never grows wider than this on wide screens.
  static const double contentMax = 600;

  /// The side column (cards: who to follow, trends) on wide screens.
  static const double sideColumn = 350;

  /// Width of the avatar drawer (capped at 85 % of the screen).
  static const double drawerWidth = 320;

  /// The drawer header avatar, a tile's icon, and the decorative corner glow.
  static const double drawerAvatar = 64;

  /// Minimum height of a quick tile of the drawer grid.
  static const double drawerTile = 96;
  static const double drawerTileIcon = 32;
  static const double drawerGlow = 200;

  /// Avatars.
  static const double avatarSm = 32;
  static const double avatarMd = 40;
  static const double avatarProfileWide = 133;
  static const double avatarProfileNarrow = 88;

  /// Visual heights of compact pills (the 48dp tap target stays around them).
  static const double pillCompact = 36;
  static const double pillSmall = 32;

  /// The wide-layout "Post" pill in the navigation rail (X: 233 x 52).
  static const double railPostWidth = 233;
  static const double railPostHeight = 52;

  /// Mobile floating compose button.
  static const double fab = 56;

  // Redesign tokens (ADR-0033). `bottomNav` and `fab` switch in phase 3.
  static const double buttonHeight = 52;
  static const double buttonHeightLarge = 56;

  /// The floating bar as the Dz artboards draw it: 64 tall (radius 32), 16
  /// from the sides, 14 above the bottom, five 50 round items (was 66 / 20 /
  /// 24 before the Dz redesign).
  static const double floatingNavHeight = 64;
  static const double floatingNavInset = 16;
  static const double floatingNavBottom = 14;
  static const double floatingNavItem = 50;

  /// The compose button's gap above the floating bar (artboards: FAB
  /// `bottom: 96px` = 64 + 14 + 18).
  static const double floatingFabGap = 18;
  static const double fabRedesign = 58;
  static const double avatarRow = 44;
  static const double avatarPost = 42;
  static const double avatarLg = 56;
  static const double avatarXl = 120;

  /// Boundary width of outline buttons and chips (component themes).
  static const double componentBorder = 1.5;

  // The tablet layout, 600-1199 dp.

  /// Width of the pinned `AppNavRail` (plus the leading safe-area inset).
  static const double railCompact = 80;

  /// Width of the extended `NavigationRail` of the desktop layout (>= 1200
  /// dp): Material's `minExtendedWidth`, which the app's theme keeps.
  static const double railExtended = 256;

  /// Widest a reading column (posts, forms, settings rows) grows inside a
  /// tablet pane; the pane and its header span the full width.
  static const double readableMax = 680;

  /// Band B list pane of a list-detail screen: `clamp(0.4 * C, min, max)`.
  static const double listPaneMin = 320;
  static const double listPaneMax = 400;

  /// Max width of a dialog, and of the composer dialogs.
  static const double dialogMax = 560;

  /// A form dialog whose fields scroll inside it (Edit links): its height
  /// before the window and the keyboard shorten it.
  static const double formDialogHeight = 640;
  static const double composerDialogMax = 600;

  /// Tallest the composer dialogs grow: `min(85 % of H, this)`.
  static const double composerDialogMaxHeight = 720;

  /// The desktop reply dialog (desktop ReplyComposer mock, dz.css `.scrim`
  /// and `.modal`): hung 64 dp under the top of the window, at most this
  /// tall (the mock's card: the bar, the post, four lines and the footer).
  static const double desktopModalTop = 64;
  static const double replyDialogDesktopHeight = 440;

  /// The character ring of the reply composer (ReplyComposer mocks): 26 dp
  /// on a phone, 24 dp in the dialog.
  static const double counterRingPhone = 26;
  static const double counterRing = 24;

  /// Width range of a confirm or alert dialog on the tablet layout ("D
  /// 280-400").
  static const double alertDialogMin = 280;
  static const double alertDialogMax = 400;

  /// Width of the scheduled post editor on tablet and desktop (the Schedule
  /// dialog is 440; the editor carries a text field too).
  static const double editScheduledDialog = 480;

  /// Width of a side sheet (the chat info sheet).
  static const double sideSheet = 360;

  /// Widest the security code grid grows (desktop dialog).
  static const double securityCodeGridMax = 360;
}

/// Redesign motion tokens.
/// The one top header of every primary screen (Home, Explore, Plans,
/// Rankings, Messages, Notifications): [AppTopBarStyle.primary]. Every
/// dimension of that header comes from here; screens never override them.
abstract final class AppHeaderTokens {
  /// The header row (the hairline, when drawn, is under it).
  static const double row = 64;

  /// The hairline under the header when no tab bar follows it.
  static const double divider = 1;

  /// Visual inset of the leading and trailing controls from the screen edge
  /// (the content gutter of the pills, search field and rows below).
  static const double visualInset = 16;

  /// Row padding at the start: the 48 dp avatar target adds 4 dp of slack
  /// around the 40 dp avatar, so the avatar is drawn [visualInset] in.
  static const double paddingStart = visualInset - (target - avatar) / 2;

  /// Row padding at the end: the 44 dp disc's 48 dp tap ring hangs outside
  /// its layout box (into this padding), so the disc is drawn [visualInset]
  /// in.
  static const double paddingEnd = visualInset;

  /// The account avatar (opens the drawer) and its tap target.
  static const double avatar = 40;
  static const double target = 48;

  /// Visual gap between the avatar and the title (or search field).
  static const double titleGap = 12;

  /// The round action disc, its icon, and the gap between two actions.
  static const double action = 44;
  static const double actionIcon = 20;
  static const double actionGap = 8;

  /// The search field in the Search variant (Explore) and the inbox search
  /// (Messages): one 44 dp pill.
  static const double searchHeight = 44;
  static const double searchIcon = 18;
  static const double searchFont = 15;
}

/// The one underline tab bar of the primary screens
/// ([AppTabBarStyle.primary]).
abstract final class AppTabTokens {
  /// The tab row (the 1 dp hairline is under it).
  static const double row = 46;

  /// Underline thickness (top corners rounded by the same amount), and the
  /// gap between the label and the underline.
  static const double indicator = 4;
  static const double indicatorGap = 10;

  /// Side padding of a content-sized tab, and the inset at each end of the
  /// row.
  static const double tabPadding = 12;
  static const double rowPadding = 12;

  /// Alignment rule: the tabs share the width equally when there are at most
  /// this many and every label fits its share; otherwise they are
  /// content-sized, start-aligned and scroll.
  static const int maxSpreadTabs = 4;
}

/// The one filter pill of the primary screens ([AppFilterPill]) and its row
/// ([AppFilterPillRow]).
abstract final class AppPillTokens {
  /// Minimum visual height (it grows with the text scale), inside a 48 dp
  /// tap target.
  static const double height = 36;
  static const double paddingH = 16;
  static const double border = 1.5;

  /// Between two pills, and the row's side padding (the content gutter).
  static const double gap = 8;
  static const double rowPaddingH = 16;

  /// Vertical row padding: with the 6 dp of tap-target slack above and below
  /// a 36 dp pill, the pills are drawn 8 dp from what is above and below.
  static const double rowPaddingV = 2;
}

class AppMotion {
  const AppMotion._({required this.movement});

  static const Curve expoOut = Cubic(0.16, 1, 0.3, 1);
  static const Curve backOut = Cubic(0.34, 1.56, 0.64, 1);
  static const Duration expoOutShort = Duration(milliseconds: 300);
  static const Duration expoOutLong = Duration(milliseconds: 450);
  static const Duration backOutDuration = Duration(milliseconds: 350);

  /// The photo viewer's controls fading out and back on a tap.
  static const Duration chromeFade = Duration(milliseconds: 180);

  /// A page push: a short fade and a slight slide, ease-out (see
  /// `AppPageTransitionsBuilder`). Not used under reduced motion.
  static const Duration pageTransition = Duration(milliseconds: 240);
  static const Curve pageCurve = Curves.easeOutCubic;

  /// How far a page slides in, as a fraction of its width.
  static const double pageSlide = 0.04;
  static const Duration headlineStaggerMin = Duration(milliseconds: 80);
  static const Duration headlineStaggerMax = Duration(milliseconds: 200);

  static const AppMotion full = AppMotion._(movement: true);
  static const AppMotion reduced = AppMotion._(movement: false);

  /// Whether slides and scales may run. When false, use a plain fade.
  final bool movement;

  /// Zero-movement fades under reduced motion.
  static AppMotion of(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ? reduced : full;

  /// Distance an element may travel while entering (0 when reduced).
  double offset(double distance) => movement ? distance : 0;
}
