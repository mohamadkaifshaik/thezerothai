import 'package:material_ui/material_ui.dart';

import 'app_page_transitions.dart';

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
}

/// Colors and dimensions of the phone self-thread artboard.
abstract final class AppThread {
  static const canvas = Color(0xFFFAFAFA);
  static const highlight = Color(0xFFDCF4EF);
  static const rail = Color(0xFF8FBFBC);
  static const positionInk = Color(0xFF334155);
  static const addBorder = Color(0xFF9AA3B2);
  static const liked = Color(0xFFE11D48);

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
/// [AppPalette.dangerOnDark]). Sizes are dp; the legacy chrome sizes below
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

  /// Fixed width of the right-hand column shown from [AppBreakpoints.tablet].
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
  /// band A (one fluid column), 840-1199 band B (two panes). Tablet plan
  /// section 1.
  static const double expanded = 840;

  /// Desktop from: the extended rail and the 600 + 350 column cluster start
  /// at this width.
  static const double desktop = 1200;

  /// Legacy alias for [desktop].
  static const double tablet = desktop;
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

  // The tablet layout, 600-1199 dp (tablet plan section 1).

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
  static const double composerDialogMax = 600;

  /// Tallest the composer dialogs grow: `min(85 % of H, this)` (tablet plan
  /// section 4.1, Composer row).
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
  /// 280-400", tablet plan section 4.2).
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

/// Semantic colours that the Material [ColorScheme] has no slot for.
///
/// Read them with `context.appColors`. State and role colours come from the
/// [AppPalette] token family; the one brand gradient is [primaryFillGradient]
/// (ADR-0033 §6: gradients only where the design defines them).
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
    required this.primaryFillGradient,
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
  });

  /// Like heart and liked state: the danger red of the theme (text-safe on
  /// every surface step, because it also tints the count).
  final Color like;

  /// Repost icon and reposted state (teal; the label also changes).
  final Color repost;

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

  /// The primary button / own-bubble gradient and its label (navy on both
  /// ends: 9.61 and 7.30).
  final LinearGradient primaryFillGradient;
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

  /// Photo viewers retain a dark canvas in both light and dark themes.
  static const photoBackground = Color(0xFF000000);
  static const onPhotoBackground = Color(0xFFFFFFFF);
  static const mediaDisclosureBackground = Color(0xb3000000);
  static const markupRed = Color(0xfff45468);
  static const markupYellow = Color(0xffffc547);
  static const markupBlue = Color(0xff0878f4);
  static const markupBlack = Color(0xff111111);
  static const markupTextShadow = Color(0x99000000);

  static const AppColors dark = AppColors(
    like: AppPalette.dangerOnDark,
    repost: AppPalette.tealElectric,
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
    primaryFillGradient: AppGradients.primaryButton,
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
  );

  static const AppColors light = AppColors(
    like: AppPalette.danger,
    repost: AppPalette.tealText,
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
    primaryFillGradient: AppGradients.primaryButton,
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
    LinearGradient? primaryFillGradient,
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
      primaryFillGradient: primaryFillGradient ?? this.primaryFillGradient,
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
      primaryFillGradient: LinearGradient.lerp(
        primaryFillGradient,
        other.primaryFillGradient,
        t,
      )!,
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

ColorScheme _colorScheme(Brightness brightness) {
  if (brightness == Brightness.light) {
    return const ColorScheme(
      brightness: Brightness.light,
      // tealText, not the bright teal: Material defaults (focus ring, switch,
      // progress, text-button foreground) stay AA on pearl (5.43).
      primary: AppPalette.tealText,
      onPrimary: AppPalette.white,
      primaryContainer: AppPalette.lightContainerHigh,
      onPrimaryContainer: AppPalette.navy,
      // The `.btn.navy`.
      secondary: AppPalette.navy,
      onSecondary: AppPalette.pearl,
      secondaryContainer: AppPalette.lightContainerHigh,
      onSecondaryContainer: AppPalette.navy,
      // Tertiary has no role and stays banned in lib/ (it mirrors primary).
      tertiary: AppPalette.tealText,
      onTertiary: AppPalette.white,
      error: AppPalette.danger,
      onError: AppPalette.white,
      surface: AppPalette.pearl,
      onSurface: AppPalette.navy,
      onSurfaceVariant: AppPalette.mutedOnLight,
      surfaceDim: AppPalette.lightContainerHighest,
      surfaceBright: AppPalette.white,
      surfaceContainerLowest: AppPalette.white,
      surfaceContainerLow: AppPalette.lightContainerLow,
      // Cards and fields.
      surfaceContainer: AppPalette.white,
      surfaceContainerHigh: AppPalette.lightContainerHigh,
      surfaceContainerHighest: AppPalette.lightContainerHighest,
      outline: AppPalette.uiBorderOnLight,
      outlineVariant: AppPalette.hairlineLight,
      shadow: AppPalette.navyDeep,
      scrim: AppPalette.navyDeep,
      inverseSurface: AppPalette.navy,
      onInverseSurface: AppPalette.pearl,
      inversePrimary: AppPalette.tealElectric,
      surfaceTint: Colors.transparent,
    );
  }
  return const ColorScheme(
    brightness: Brightness.dark,
    primary: AppPalette.tealElectric,
    onPrimary: AppPalette.navy,
    primaryContainer: AppPalette.darkContainerHigh,
    onPrimaryContainer: AppPalette.pearl,
    secondary: AppPalette.pearl,
    onSecondary: AppPalette.navy,
    secondaryContainer: AppPalette.darkContainerHigh,
    onSecondaryContainer: AppPalette.pearl,
    tertiary: AppPalette.tealElectric,
    onTertiary: AppPalette.navy,
    // Amendment 1: danger text and icons on dark; fills use dangerFill.
    error: AppPalette.dangerOnDark,
    onError: AppPalette.navy,
    surface: AppPalette.darkSurface,
    onSurface: AppPalette.pearl,
    onSurfaceVariant: AppPalette.mutedOnDark,
    surfaceDim: AppPalette.darkContainerLowest,
    surfaceBright: AppPalette.darkContainerHighest,
    surfaceContainerLowest: AppPalette.darkContainerLowest,
    surfaceContainerLow: AppPalette.darkContainerLow,
    surfaceContainer: AppPalette.darkContainer,
    surfaceContainerHigh: AppPalette.darkContainerHigh,
    surfaceContainerHighest: AppPalette.darkContainerHighest,
    outline: AppPalette.uiBorderOnDark,
    outlineVariant: AppPalette.hairlineDark,
    shadow: AppPalette.navyDeep,
    scrim: AppPalette.navyDeep,
    inverseSurface: AppPalette.pearl,
    onInverseSurface: AppPalette.navy,
    inversePrimary: AppPalette.tealText,
    surfaceTint: Colors.transparent,
  );
}

ThemeData buildAppTheme({required Brightness brightness}) {
  final isDark = brightness == Brightness.dark;
  final colorScheme = _colorScheme(brightness);
  final appColors = isDark ? AppColors.dark : AppColors.light;
  final textTheme = buildAppTextTheme().apply(
    bodyColor: colorScheme.onSurface,
    displayColor: colorScheme.onSurface,
  );
  final pillShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.pill),
  );
  final hairline = BorderSide(color: appColors.hairline);
  // Component boundaries (outline buttons, chips) are >= 3:1 (ADR-0033 §4).
  final boundary = BorderSide(
    color: colorScheme.outline,
    width: AppSize.componentBorder,
  );
  // Sheets and menus sit one step above the page in dark; in light they
  // share the pearl page. Dialogs use the page surface (pearl / navy).
  final modalColor = isDark
      ? colorScheme.surfaceContainer
      : colorScheme.surface;
  const tapTarget = Size(AppSpacing.minTapTarget, AppSpacing.minTapTarget);
  // Filled and outlined buttons stretch to their parent's width by default
  // (existing call sites rely on it) and are 48 dp tall.
  const stretchTarget = Size.fromHeight(AppSpacing.minTapTarget);
  final menuShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppRadius.menu),
    side: BorderSide(color: colorScheme.outline),
  );
  OutlineInputBorder fieldBorder(Color color, {double width = 1}) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: BorderSide(color: color, width: width),
      );
  bool selected(Set<WidgetState> states) =>
      states.contains(WidgetState.selected);
  bool disabled(Set<WidgetState> states) =>
      states.contains(WidgetState.disabled);
  return ThemeData(
    useMaterial3: true,
    colorScheme: colorScheme,
    brightness: brightness,
    // Text outside the text theme defaults to the body family. The text
    // theme's own families win: ThemeData merges it over the defaults.
    fontFamily: AppFonts.body,
    textTheme: textTheme,
    scaffoldBackgroundColor: colorScheme.surface,
    canvasColor: colorScheme.surface,
    // 48 dp targets on every platform (D6): Material's adaptive density and
    // shrink-wrapped targets would make desktop and web controls smaller.
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    extensions: [appColors],
    pageTransitionsTheme: appPageTransitionsTheme,
    // Elevation stays 0 everywhere; depth comes only from AppShadows, which
    // the phase 2 primitives paint.
    dividerTheme: DividerThemeData(
      color: appColors.hairline,
      thickness: 1,
      space: 1,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: colorScheme.surface,
      foregroundColor: colorScheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: textTheme.titleLarge,
      shape: Border(bottom: hairline),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
    ),
    // The default FilledButton is the strong (inverse) pill, the `.btn.navy`:
    // navy on light, pearl on dark. `ButtonStyle` cannot paint a gradient, so
    // the teal gradient primary (`AppColors.primaryFillGradient`) is a
    // primitive (PR 2.1).
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: stretchTarget,
        shape: pillShape,
        textStyle: textTheme.labelLarge,
        backgroundColor: appColors.strongPillFill,
        foregroundColor: appColors.strongPillLabel,
        disabledBackgroundColor: appColors.disabledPillFill,
        disabledForegroundColor: appColors.disabledPillLabel,
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: stretchTarget,
        shape: pillShape,
        side: boundary,
        textStyle: textTheme.labelLarge,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: tapTarget,
        shape: pillShape,
        textStyle: textTheme.labelLarge,
        foregroundColor: appColors.accentText,
        elevation: 0,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        minimumSize: tapTarget,
        shape: pillShape,
        textStyle: textTheme.labelLarge,
      ).copyWith(elevation: const WidgetStatePropertyAll(0)),
    ),
    // The design draws navy at 6 %; onSurface is navy on light and keeps the
    // hover visible on the navy page (pearl at 6 %).
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: tapTarget,
        hoverColor: colorScheme.onSurface.withValues(alpha: 0.06),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: colorScheme.primary,
      foregroundColor: colorScheme.onPrimary,
      elevation: 0,
      focusElevation: 0,
      hoverElevation: 0,
      highlightElevation: 0,
      shape: const CircleBorder(),
    ),
    // dz.css `.field`: labels above the field, a >= 3:1 boundary, the
    // selected-indicator colour at 2 dp on focus.
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: isDark
          ? AppPalette.fieldFillDark
          : colorScheme.surfaceContainer,
      isDense: false,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.fieldVertical,
      ),
      floatingLabelBehavior: FloatingLabelBehavior.always,
      border: fieldBorder(colorScheme.outline),
      enabledBorder: fieldBorder(colorScheme.outline),
      focusedBorder: fieldBorder(appColors.selectedIndicator, width: 2),
      errorBorder: fieldBorder(colorScheme.error),
      focusedErrorBorder: fieldBorder(colorScheme.error, width: 2),
      hintStyle: TextStyle(color: colorScheme.onSurfaceVariant),
      errorStyle: textTheme.bodySmall?.copyWith(color: colorScheme.error),
      helperStyle: textTheme.bodySmall?.copyWith(
        color: colorScheme.onSurfaceVariant,
      ),
    ),
    // Pills with a >= 3:1 boundary; the selected one takes the indicator
    // colour and keeps its check mark (never colour alone). The visual is
    // 32 dp inside a 48 dp target (materialTapTargetSize above).
    chipTheme: ChipThemeData(
      shape: pillShape,
      side: WidgetStateBorderSide.resolveWith(
        (states) => boundary.copyWith(
          color: selected(states) && !disabled(states)
              ? appColors.selectedIndicator
              : colorScheme.outline,
        ),
      ),
      labelStyle: textTheme.labelSmall?.copyWith(
        fontWeight: AppTypeTokens.weightUi,
      ),
      elevation: 0,
      pressElevation: 0,
    ),
    // The selected glyph is onPrimary on the indicator (selectedIndicator is
    // the primary); the filled icon variant also marks it. Phase 3 restyles.
    navigationBarTheme: NavigationBarThemeData(
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      height: AppSize.bottomNav,
      indicatorColor: appColors.selectedIndicator,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysHide,
      backgroundColor: colorScheme.surface,
      labelTextStyle: WidgetStatePropertyAll(textTheme.labelMedium),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: selected(states)
              ? colorScheme.onPrimary
              : colorScheme.onSurface,
          size: AppIconSize.lg,
        ),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: colorScheme.surface,
      indicatorColor: appColors.selectedIndicator,
      selectedIconTheme: IconThemeData(
        color: colorScheme.onPrimary,
        size: AppIconSize.lg,
      ),
      unselectedIconTheme: IconThemeData(
        color: colorScheme.onSurface,
        size: AppIconSize.lg,
      ),
      // Weight marks the selected label too, not colour alone.
      selectedLabelTextStyle: textTheme.labelMedium?.copyWith(
        fontWeight: AppTypeTokens.weightUi,
      ),
      unselectedLabelTextStyle: textTheme.labelMedium,
    ),
    drawerTheme: DrawerThemeData(
      backgroundColor: colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      scrimColor: appColors.scrim,
      elevation: 0,
      width: AppSize.drawerWidth,
      shape: const RoundedRectangleBorder(),
    ),
    // ThemeData cannot carry a BoxShadow list: the dialog primitive (PR 2.6)
    // paints AppShadows.brand.
    dialogTheme: DialogThemeData(
      backgroundColor: colorScheme.surface,
      surfaceTintColor: Colors.transparent,
      barrierColor: appColors.scrim,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
    ),
    // PopupMenuItem is 48 dp tall by default (kMinInteractiveDimension).
    popupMenuTheme: PopupMenuThemeData(
      color: modalColor,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: menuShape,
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(modalColor),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        elevation: const WidgetStatePropertyAll(0),
        shape: WidgetStatePropertyAll(menuShape),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: MenuItemButton.styleFrom(minimumSize: tapTarget),
    ),
    // The drag handle is a 48 dp target.
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: modalColor,
      surfaceTintColor: Colors.transparent,
      modalBarrierColor: appColors.scrim,
      elevation: 0,
      modalElevation: 0,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadius.sheetTop),
        ),
      ),
    ),
    // A navy toast on light, navy2 on the navy page; the action is
    // tealElectric (9.61 on navy, 7.60 on navy2).
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      // A swipe to the right dismisses it (not Material's down swipe). The
      // shell's Scaffold lifts it above the floating bar and the button.
      dismissDirection: DismissDirection.startToEnd,
      elevation: 0,
      backgroundColor: isDark
          ? colorScheme.surfaceContainerHigh
          : colorScheme.inverseSurface,
      // M3 defaults assume an inverse-surface snackbar; on the dark surface
      // they fail WCAG AA (F4 M1), so the colours are set explicitly.
      actionTextColor: isDark
          ? appColors.accentText
          : colorScheme.inversePrimary,
      closeIconColor: isDark
          ? colorScheme.onSurfaceVariant
          : colorScheme.onInverseSurface,
      contentTextStyle: textTheme.bodyMedium?.copyWith(
        color: isDark ? colorScheme.onSurface : colorScheme.onInverseSurface,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.menu),
      ),
    ),
    // AppTabBar is restyled in phase 2; this covers Material's TabBar.
    tabBarTheme: TabBarThemeData(
      indicator: UnderlineTabIndicator(
        borderSide: BorderSide(
          color: appColors.selectedIndicator,
          width: AppSize.tabIndicator,
        ),
      ),
      labelColor: colorScheme.onSurface,
      unselectedLabelColor: colorScheme.onSurfaceVariant,
      dividerColor: appColors.hairline,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (disabled(states)) return null;
        return selected(states) ? colorScheme.onPrimary : colorScheme.outline;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (disabled(states)) return null;
        return selected(states)
            ? appColors.selectedIndicator
            : colorScheme.surfaceContainerHighest;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (disabled(states)) return null;
        return selected(states) ? Colors.transparent : colorScheme.outline;
      }),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (disabled(states)) return null;
        return selected(states)
            ? appColors.selectedIndicator
            : Colors.transparent;
      }),
      checkColor: WidgetStatePropertyAll(colorScheme.onPrimary),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (disabled(states)) return null;
        return selected(states)
            ? const BorderSide(width: 0, color: Colors.transparent)
            : BorderSide(color: colorScheme.outline, width: 2);
      }),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (disabled(states)) return null;
        return selected(states)
            ? appColors.selectedIndicator
            : colorScheme.outline;
      }),
    ),
    // dz.css `.count`: navy on light, pearl on dark.
    badgeTheme: BadgeThemeData(
      backgroundColor: appColors.strongPillFill,
      textColor: appColors.strongPillLabel,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: colorScheme.primary,
    ),
  );
}

ThemeData get appLightTheme => buildAppTheme(brightness: Brightness.light);
ThemeData get appDarkTheme => buildAppTheme(brightness: Brightness.dark);

/// Approved authentication palette; scoped widgets retain the app-wide color policy.
abstract final class AppAuthPalette {
  static const navy = Color(0xFF101829);
  static const mint = Color(0xFFC6EFD6);
  static const paper = Color(0xFFFAFBF8);
  static const ink = Color(0xFF17202F);
  static const darkMuted = Color(0xFFA9B3A4);
  static const muted = Color(0xFF646C5D);
  static const link = Color(0xFF5D6C52);
  static const darkInk = Color(0xFFF5F7F2);
  static const darkBorder = Color(0xFF344052);
  static const providerBorder = Color(0xFFDCE0D8);
  static const darkField = Color(0xFF182235);
  static const focus = Color(0xFF73977B);
  static const storyEyebrow = Color(0xFFBEC8C7);
  static const storyCopy = Color(0xFFA4ACBA);
  static const inactiveCaption = Color(0x4DFFFFFF);
  static const storyNote = Color(0xFFA9B4BD);
  static const markBorder = Color(0x33FFFFFF);
  static const markShadow = Color(0x80030814);
  static const storyBorder = Color(0x12FFFFFF);
  static const tag = Color(0xFFA2AFAC);
  static const planSurface = Color(0xFF263042);
  static const planShadow = Color(0x30060B17);
  static const coffeeSurface = Color(0xFFFAF7EA);
  static const badmintonSurface = Color(0xFFDDF0DA);
  static const planDetail = Color(0xFFAEB8C7);
  static const avatarRose = Color(0xFFC8AFA2);
  static const avatarSage = Color(0xFFC6D0B1);
  static const avatarSlate = Color(0xFF465267);
  static const orbit = Color(0x09FFFFFF);
  static const darkTabTrack = Color(0xFF151F30);
  static const tabTrack = Color(0xFFEFF1EB);
  static const darkWelcome = Color(0xFF243A33);
  static const welcome = Color(0xFFE8F0E3);
  static const darkSelectedTab = Color(0xFF2A3548);
  static const googleBlue = Color(0xFF4285F4);
  static const googleGreen = Color(0xFF34A853);
  static const googleYellow = Color(0xFFFBBC05);
  static const googleRed = Color(0xFFEA4335);
  static const white = Color(0xFFFFFFFF);
}

/// Raw redesign colour tokens (ADR-0033). The [ColorScheme]s and [AppColors]
/// read them; widgets read the theme, not these.
abstract final class AppPalette {
  static const dangerSurfaceLight = Color(0xFFFEE4E2);
  static const warningSurfaceLight = Color(0xFFFFF4E5);
  static const avatarPink = Color(0xFFC2255C);
  static const avatarGreen = Color(0xFF2B8A3E);
  static const avatarBrick = Color(0xFF9C3523);
  static const avatarViolet = Color(0xFF6D3EB3);
  static const avatarMagenta = Color(0xFFAA356B);
  static const avatarTeal = Color(0xFF007A70);
  static const white40 = Color(0x66FFFFFF);

  static const searchFilterOutline = Color(0xFF7A8392);
  static const searchAvatarTints = [
    navy2,
    Color(0xFF8A4B00),
    navyDeep,
    Color(0xFF0369A1),
    Color(0xFF7C3AED),
    AppPostDetail.authorInkLight,
    AppPostDetail.actionLight,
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

  /// Large display text only (3.77 on pearl); never body text.
  static const Color tealDark = Color(0xFF0B8C7F);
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
  static const Color darkSurface = navy;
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
  static const Color notificationPlanTile = Color(0xFFDCF4EF);
  static const Color notificationLikeTile = Color(0xFFFFE4E8);
  static const Color notificationLikeInk = Color(0xFFBE123C);
  static const Color notificationFollowTile = Color(0xFFE2EFFB);
  static const Color notificationFollowInk = Color(0xFF1D4ED8);
  static const Color notificationReplyTile = Color(0xFFEEF1F4);
  static const Color notificationReplyInk = Color(0xFF2A3446);
  static const Color areaMapLand = Color(0xFFE8F0E3);
  static const Color areaMapWater = Color(0xFFC6D0B1);
  static const Color areaMapSelection = Color(0x2912B8A6);
  static const Color lightContainerHighest = Color(0xFFE6EAEE);
  static const Color planOverviewLight = Color(0xFFFAF7EA);
  static const Color segmentedTrackLight = Color(0xFFEFF1EB);
  static const Color linkPreviewBorderLight = Color(0xFFE2E8F0);
  static const Color pinnedTabButtonShadow = Color(0x140F172A);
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
  static const Color welcomeMarkBorder = Color(0x33FFFFFF);
  static const Color welcomePlanGreen = Color(0xFFDDF0DA);
  static const Color welcomePlanSlate = Color(0xFF263042);
  static const Color welcomePlanShadow = Color(0x80060B17);
  static const Color welcomePlanMeta = Color(0xFFAEB8C7);
  static const Color welcomeParticipantRose = Color(0xFFC8AFA2);
  static const Color welcomeParticipantSlate = Color(0xFF465267);
  static const Color welcomeParticipantSage = Color(0xFFC6D0B1);
  static const Color attachmentCountScrim = Color(0xCC0B0F14);
  static const Color phoneSecondaryInk = Color(0xFF334155);
  static const Color settingsSignOutInk = Color(0xFFBE123C);
  static const Color settingsSignOutBorder = Color(0xFFFECDD3);
  static const Color settingsSectionInk = Color(0xFF475569);
  static const Color settingsCardShadow = Color(0x0D0F172A);
  static const Color composerLimitInk = Color(0xFFB91C1C);
  static const Color composerDraftHover = Color(0xFFF0FDFA);
  static const Color phoneNavSelection = Color(0xFF123B44);
}

/// Redesign gradients. Declared only here.
abstract final class AppGradients {
  static const LinearGradient primaryButton = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AppPalette.tealElectric, AppPalette.teal],
  );
  static const LinearGradient mineBubble = primaryButton;

  /// The photo viewer's legibility wash behind its top and bottom controls:
  /// black at 60 % fading to nothing towards the picture.
  static const LinearGradient photoScrimTop = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppPalette.photoScrim, AppPalette.photoScrimClear],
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
  static const LinearGradient lightBubble = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppPalette.white, AppPalette.lightContainerHighest],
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
  static const navy10 = Color(0x1A0D1528);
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

/// Redesign motion tokens.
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

/// Redesign typography tokens (ADR-0033 §2). [buildAppTextTheme] and
/// [AppTextStyles] are built from them.
abstract final class AppTypeTokens {
  static const List<double> displaySizes = [28, 32, 36, 40, 48, 52];
  static const double displayTracking = -0.035;
  static const double displayLineHeight = 1.02;
  static const double eyebrowSize = 12;

  /// Tablet and desktop scale (dz.css, `--type-scale` 1): captions 12-13,
  /// secondary 14, body and row titles 15, buttons and the Post pill 17, the
  /// desktop rail labels 17 (one step with the Post pill under them), card
  /// and section titles 19, bar titles 20.
  static const double railLabelSize = 17;

  /// Inter optical sizes: text 14, display 32 from 20 sp up.
  static const double opszText = 14;
  static const double opszDisplay = 32;
  static const double displayOpszFrom = 20;
  static const double cardTitleSize = 19;
  static const FontWeight eyebrowWeight = FontWeight.w700;
  static const double eyebrowTracking = 0.24;
  static const double wordmarkSize = 15;
  static const FontWeight wordmarkWeight = FontWeight.w700;
  static const double wordmarkTracking = 0.13;
  static const double bodySize = 15;
  static const double bodyLineHeight = 1.42;
  static const double focalPostSize = AppFocalPost.bodySize;
  static const double focalPostLineHeight = AppFocalPost.bodyLineHeight;

  /// The reply composer's text (ReplyComposer mocks): 19 sp full screen on a
  /// phone, 20 sp in the tablet and desktop dialog, at 1.35 / 1.4.
  static const double replyFieldSizePhone = 19;
  static const double replyFieldLineHeightPhone = 1.35;
  static const double replyFieldSizeDialog = 20;
  static const double replyFieldLineHeightDialog = 1.4;
  static const FontWeight weightDisplay = FontWeight.w800;
  static const FontWeight weightUi = FontWeight.w700;
  static const FontWeight weightLabel = FontWeight.w600;
  static const FontWeight weightBody = FontWeight.w500;
}

/// The bundled family (`pubspec.yaml`: `Inter.ttf`, one variable TTF with the
/// `wght` 100-900 and `opsz` 14-32 axes, plus `Inter-Italic.ttf`). The mocks
/// use Inter, and Inter Display for headings; [display] and [body] are the
/// same family, and [_type] picks the optical size from the text size (14 for
/// text, 32 from [AppTypeTokens.displayOpszFrom] sp up, which is Inter
/// Display). Weight is `fontWeight` only (the engine maps it onto `wght`,
/// `test/core/theme/typography_test.dart`); only `opsz` is a variation.
abstract final class AppFonts {
  /// Display, headings, screen titles, wordmark and eyebrow.
  static const String display = 'Inter';

  /// Body, UI labels, buttons, inputs and post text.
  static const String body = 'Inter';

  /// The Dz redesign's headings (`pubspec.yaml`: `PlusJakartaSans.ttf`, a
  /// variable TTF with a `wght` 200-800 axis, plus its italic). Only the
  /// `AppTextStyles` Dz roles use it; it has no `opsz` axis.
  static const String heading = 'PlusJakartaSans';
}

TextStyle _type(
  String family,
  double size,
  FontWeight weight, {
  required double height,
  double tracking = 0,
}) => TextStyle(
  fontFamily: family,
  fontSize: size,
  fontWeight: weight,
  fontVariations: family == AppFonts.heading
      ? null
      : [
          // Inter Display (opsz 32) for headings, Inter (opsz 14) for text.
          FontVariation(
            'opsz',
            size >= AppTypeTokens.displayOpszFrom
                ? AppTypeTokens.opszDisplay
                : AppTypeTokens.opszText,
          ),
        ],
  height: height,
  // Tracking is relative to size (em), never an absolute value.
  letterSpacing: tracking * size,
  textBaseline: TextBaseline.alphabetic,
  leadingDistribution: TextLeadingDistribution.even,
);

TextStyle _display(double size) => _type(
  AppFonts.display,
  size,
  AppTypeTokens.weightDisplay,
  height: AppTypeTokens.displayLineHeight,
  tracking: AppTypeTokens.displayTracking,
);

/// The redesign type scale (ADR-0033 §2), built from scratch so no Material
/// default (tracking, line height, weight) leaks in. Colourless: the theme
/// applies `onSurface`.
///
/// Headings and labels have no design tracking or line height; they use 0
/// tracking and the line heights below on purpose (not Material's values).
TextTheme buildAppTextTheme() {
  const w800 = AppTypeTokens.weightDisplay;
  const w700 = AppTypeTokens.weightUi;
  const w600 = AppTypeTokens.weightLabel;
  const w500 = AppTypeTokens.weightBody;
  const display = AppFonts.display;
  const body = AppFonts.body;
  return TextTheme(
    displayLarge: _display(52),
    displayMedium: _display(40),
    displaySmall: _display(28),
    headlineLarge: _type(display, 24, w800, height: 1.25),
    headlineMedium: _type(display, 22, w800, height: 1.25),
    headlineSmall: _type(display, 20, w800, height: 1.25),
    // Top bar and screen titles.
    titleLarge: _type(display, 20, w800, height: 1.25),
    titleMedium: _type(body, 17, w700, height: 1.3),
    // Display names, section titles: 15 sp on a 20 dp line.
    titleSmall: _type(body, 15, w700, height: 1.33),
    // Post body and composer text.
    bodyLarge: _type(
      body,
      AppTypeTokens.bodySize,
      w500,
      height: AppTypeTokens.bodyLineHeight,
    ),
    bodyMedium: _type(body, 14, w500, height: 1.4),
    bodySmall: _type(body, 13, w500, height: 1.35),
    // Buttons.
    labelLarge: _type(body, 15, w700, height: 1.33),
    labelMedium: _type(body, 14, w600, height: 1.33),
    labelSmall: _type(body, 12, w600, height: 1.33),
  );
}

/// Redesign text styles outside the Material text theme. Each takes the
/// active theme so it carries the scheme's colours.
abstract final class AppTextStyles {
  /// Small uppercase kicker above a heading: Inter 12 sp w700, +0.24 em.
  /// Uppercase the string at the call site (`toUpperCase()`); it is never the
  /// only carrier of information (ADR-0033 §4).
  static TextStyle eyebrow(ThemeData theme) => _type(
    AppFonts.display,
    AppTypeTokens.eyebrowSize,
    AppTypeTokens.eyebrowWeight,
    height: 1.33,
    tracking: AppTypeTokens.eyebrowTracking,
  ).copyWith(color: theme.colorScheme.onSurfaceVariant);

  /// The title of a side-column card ("Talked about today", "You might like",
  /// "Follow requests"; dz.css `.box h3`): Inter Display 19 sp w800.
  static TextStyle cardTitle(ThemeData theme) => _type(
    AppFonts.display,
    AppTypeTokens.cardTitleSize,
    AppTypeTokens.weightDisplay,
    height: 1.25,
    tracking: -0.01,
  ).copyWith(color: theme.colorScheme.onSurface);

  /// [cardTitle] from 600 dp up; the phone keeps its 17 sp w700 title.
  static TextStyle? cardTitleFor(BuildContext context) {
    final theme = Theme.of(context);
    return MediaQuery.sizeOf(context).width >= AppBreakpoints.mobile
        ? cardTitle(theme)
        : theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700);
  }

  /// Size of a security code group by width: desktop, tablet, phone.
  static const double securityCodeFigureDesktop = 20;
  static const double securityCodeFigureTablet = 16;
  static const double securityCodeFigurePhone = 18;

  /// One group of a security code: Inter [size] sp w600 with tabular figures
  /// (every digit the same width, so groups line up in a grid).
  static TextStyle securityCodeFigure(ThemeData theme, {double size = 20}) =>
      _type(
        AppFonts.body,
        size,
        FontWeight.w600,
        height: 1.3,
        tracking: 0.04,
      ).copyWith(
        color: theme.colorScheme.onSurface,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  /// The "DZEROTH" wordmark: Inter 15 sp w700, +0.13 em.
  static TextStyle wordmark(ThemeData theme) => _type(
    AppFonts.display,
    AppTypeTokens.wordmarkSize,
    AppTypeTokens.wordmarkWeight,
    height: 1.2,
    tracking: AppTypeTokens.wordmarkTracking,
  ).copyWith(color: theme.colorScheme.onSurface);

  /// The opened post's text: Inter 17 sp on a 24 dp line.
  static TextStyle focalPost(ThemeData theme) => _type(
    AppFonts.body,
    AppTypeTokens.focalPostSize,
    AppTypeTokens.weightBody,
    height: AppTypeTokens.focalPostLineHeight / AppTypeTokens.focalPostSize,
  ).copyWith(color: theme.colorScheme.onSurface);

  // ---- Dz redesign roles (design canvas, G0). Sizes, weights, spacing and
  // line heights are the artboards' px values (1 px = 1 dp). Only the nine
  // Dz* artboards set Plus Jakarta Sans (their headings, wordmark and
  // monogram); every Z* artboard is Inter throughout, so each role carries
  // the family of the artboards it comes from. Where an artboard sets no
  // line-height (CSS `normal`) the role keeps the line noted on it.
  // Colour is onSurface unless the role is a muted one (onSurfaceVariant);
  // callers may copyWith.

  static TextStyle _dz(
    ThemeData theme,
    String family,
    double size,
    FontWeight weight, {
    double? line,
    double spacing = 0,
    bool italic = false,
    bool tabular = false,
    bool muted = false,
  }) =>
      _type(
        family,
        size,
        weight,
        height: line == null ? 1.25 : line / size,
        tracking: spacing / size,
      ).copyWith(
        color: muted
            ? theme.colorScheme.onSurfaceVariant
            : theme.colorScheme.onSurface,
        fontStyle: italic ? FontStyle.italic : FontStyle.normal,
        fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
      );

  static const _h = AppFonts.heading;
  static const _b = AppFonts.body;

  /// Welcome headline (ZWelcome): Inter 38/800, -1.2, 42.
  static TextStyle dzHeadlineXl(ThemeData t) =>
      _dz(t, _b, 38, FontWeight.w800, line: 42, spacing: -1.2);

  /// The Plus headline (ZPlus): Inter 32/800, -0.8, 37.
  static TextStyle dzHeadline(ThemeData t) =>
      _dz(t, _b, 32, FontWeight.w800, line: 37, spacing: -0.8);

  /// The Plans headline ("What's your plan?", DzPlans): Jakarta 32/800, -1
  /// (the artboard sets no line-height; 37 like [dzHeadline]).
  static TextStyle dzHeadlinePlans(ThemeData t) =>
      _dz(t, _h, 32, FontWeight.w800, line: 37, spacing: -1);

  /// Page headline (ZArea, ZCreateProfile, ZSignIn): Inter 30/800, -0.8, 36.
  static TextStyle dzHeadlineL(ThemeData t) =>
      _dz(t, _b, 30, FontWeight.w800, line: 36, spacing: -0.8);

  /// Page headline (ZCalls, ZChangeHandle, ZDeleteAccount, ZExportData):
  /// Inter 28/800, -0.7, 34. ZArticle's title is the same at -0.6.
  static TextStyle dzHeadlineM(ThemeData t) =>
      _dz(t, _b, 28, FontWeight.w800, line: 34, spacing: -0.7);

  /// Hero name on the Profile band (DzProfile): Jakarta 26/800, -0.5, 31.
  static TextStyle dzHeroName(ThemeData t) =>
      _dz(t, _h, 26, FontWeight.w800, line: 31, spacing: -0.5);

  /// Hero title of a detail page (ZPlanDetail): Inter 26/800, -0.6, 31.
  static TextStyle dzHeroTitle(ThemeData t) =>
      _dz(t, _b, 26, FontWeight.w800, line: 31, spacing: -0.6);

  /// Screen title in a Dz header (DzPlans, DzMessages) and the Settings back
  /// header (DzSettings): Jakarta 24/800.
  static TextStyle dzScreenTitle(ThemeData t) =>
      _dz(t, _h, 24, FontWeight.w800, line: 30);

  /// Screen title in a Z header (ZNotifications): Inter 24/800, -0.5.
  static TextStyle dzScreenTitleZ(ThemeData t) =>
      _dz(t, _b, 24, FontWeight.w800, line: 30, spacing: -0.5).copyWith(
        fontVariations: const [FontVariation('opsz', AppTypeTokens.opszText)],
      );

  /// Back-header title of the Z screens (ZBookmarks, ZLists, ZSignIn...):
  /// Inter 22/800, -0.4.
  static TextStyle dzTitle(ThemeData t) =>
      _dz(t, _b, 22, FontWeight.w800, line: 28, spacing: -0.4);

  /// The Settings back-header title (DzSettings): Jakarta 24/800, no
  /// spacing.
  static TextStyle dzBackTitleSettings(ThemeData t) =>
      _dz(t, _h, 24, FontWeight.w800, line: 30);

  /// The opened post's back-header title ("Post", DzPost): Jakarta 20/800
  /// (no line-height in the artboard: the 25 default).
  static TextStyle dzBackTitle(ThemeData t) => _dz(t, _h, 20, FontWeight.w800);

  /// The thread back-header title (DzThread): Jakarta 20/800 on a 24 line.
  static TextStyle dzBackTitleThread(ThemeData t) =>
      _dz(t, _h, 20, FontWeight.w800, line: 24);

  /// The composer's header title (DzCompose): Jakarta 18/800.
  static TextStyle dzComposeTitle(ThemeData t) =>
      _dz(t, _h, 18, FontWeight.w800, line: 24);

  /// Empty-state title (DzPlans "No plans yet"): Jakarta 22/800.
  static TextStyle dzEmptyTitle(ThemeData t) =>
      _dz(t, _h, 22, FontWeight.w800, line: 28);

  /// Card and section heading (ZCommunities, ZExplore, ZDataUsage): Inter
  /// 18/800.
  static TextStyle dzHeading(ThemeData t) =>
      _dz(t, _b, 18, FontWeight.w800, line: 24);

  /// Smaller section heading (DzHome): Inter 17/700.
  static TextStyle dzHeadingS(ThemeData t) =>
      _dz(t, _b, 17, FontWeight.w700, line: 22);

  /// Card title (ZLists, ZPlanDetail, ZStudio, ZPlus): Inter 16/800.
  static TextStyle dzCardTitle(ThemeData t) =>
      _dz(t, _b, 16, FontWeight.w800, line: 22);

  /// The day number of a plan's date block (DzPlans): Inter 19/800.
  static TextStyle dzDateNumber(ThemeData t) =>
      _dz(t, _b, 19, FontWeight.w800, line: 24);

  /// The wordmark in the Home bar (DzHome, DzMedia): Jakarta 17/800, 5 px
  /// spacing.
  static TextStyle dzWordmark(ThemeData t) =>
      _dz(t, _h, 17, FontWeight.w800, line: 22, spacing: 5);

  /// The smaller wordmark on the Profile band (DzProfile): Jakarta 15/800,
  /// 5 px spacing.
  static TextStyle dzWordmarkSmall(ThemeData t) =>
      _dz(t, _h, 15, FontWeight.w800, line: 20, spacing: 5);

  /// The welcome wordmark (ZWelcome): Inter 14/800, 5 px spacing.
  static TextStyle dzWordmarkWelcome(ThemeData t) =>
      _dz(t, _b, 14, FontWeight.w800, line: 18, spacing: 5);

  /// The italic "D0" monogram inside an avatar: 14/800 italic (12 for a 36 dp
  /// avatar, 22-26 for hero avatars via [size]). [family] is Jakarta on the
  /// Dz screens and [AppFonts.body] (Inter) on the Z screens.
  static TextStyle dzMonogram(
    ThemeData t, {
    double size = 14,
    String family = AppFonts.heading,
  }) => _dz(t, family, size, FontWeight.w800, italic: true, line: size * 1.2);

  /// Section caps (DzSettings, ZEncryption, ZNotifSettings): Inter 12/700
  /// with 2.5 px spacing (uppercase at the call site).
  static TextStyle dzSectionCaps(ThemeData t) =>
      _dz(t, _b, 12, FontWeight.w700, line: 16, spacing: 2.5, muted: true);

  /// Caps label (ZCommunities, ZLists, ZSearch, ZNotifications, ZStudio):
  /// Inter 13/700, 1 px spacing.
  static TextStyle dzCaps(ThemeData t) =>
      _dz(t, _b, 13, FontWeight.w700, line: 18, spacing: 1, muted: true);

  /// Eyebrow over a headline (ZWelcome, ZPlus, ZCreateProfile): Inter
  /// 13/700, 2 px spacing.
  static TextStyle dzEyebrow(ThemeData t) =>
      _dz(t, _b, 13, FontWeight.w700, line: 18, spacing: 2, muted: true);

  /// Field label caps (ZPlanDetail "WHEN", ZChangeHandle "CURRENT"): Inter
  /// 12/700, 0.5 px spacing.
  static TextStyle dzFieldLabel(ThemeData t) =>
      _dz(t, _b, 12, FontWeight.w700, line: 16, spacing: 0.5, muted: true);

  /// Kicker caps over a band (ZExplore "HAPPENING NEARBY"): Inter 12/700,
  /// 1.5 px spacing.
  static TextStyle dzKicker(ThemeData t) =>
      _dz(t, _b, 12, FontWeight.w700, line: 16, spacing: 1.5, muted: true);

  /// Group caps (ZCommunityMembers): Inter 12/700, 2 px spacing.
  static TextStyle dzGroupCaps(ThemeData t) =>
      _dz(t, _b, 12, FontWeight.w700, line: 16, spacing: 2, muted: true);

  /// Row title: Inter 16/700.
  static TextStyle dzRowTitle(ThemeData t) =>
      _dz(t, _b, 16, FontWeight.w700, line: 22);

  /// Compact row title and author name: Inter 15/700.
  static TextStyle dzRowTitleS(ThemeData t) =>
      _dz(t, _b, 15, FontWeight.w700, line: 21);

  /// Body text: Inter 15 on a 22 line.
  static TextStyle dzBody(ThemeData t) =>
      _dz(t, _b, 15, FontWeight.w400, line: 22);

  /// Reply text: Inter 15 on a 21 line.
  static TextStyle dzBodyReply(ThemeData t) =>
      _dz(t, _b, 15, FontWeight.w400, line: 21);

  /// Opened post text: Inter 19 on a 27 line.
  static TextStyle dzBodyDetail(ThemeData t) =>
      _dz(t, _b, 19, FontWeight.w400, line: 27);

  /// Handle and secondary line: Inter 14, muted.
  static TextStyle dzSubtitle(ThemeData t) =>
      _dz(t, _b, 14, FontWeight.w400, line: 20, muted: true);

  /// Meta line: Inter 13, muted.
  static TextStyle dzMeta(ThemeData t) =>
      _dz(t, _b, 13, FontWeight.w400, line: 19, muted: true);

  /// Footnote: Inter 12, muted.
  static TextStyle dzFootnote(ThemeData t) =>
      _dz(t, _b, 12, FontWeight.w400, line: 16, muted: true);

  /// Action counts: Inter 13/600 with tabular figures (no jump when a count
  /// changes).
  static TextStyle dzCount(ThemeData t) =>
      _dz(t, _b, 13, FontWeight.w600, line: 18, tabular: true);

  /// Feed tab label: Inter 15/600 (selected tabs use 700).
  static TextStyle dzTab(ThemeData t, {bool selected = false}) =>
      _dz(t, _b, 15, selected ? FontWeight.w700 : FontWeight.w600, line: 20);

  /// Chip label: Inter 15/600.
  static TextStyle dzChip(ThemeData t) =>
      _dz(t, _b, 15, FontWeight.w600, line: 20);

  /// Button label: Inter 15/700.
  static TextStyle dzButton(ThemeData t) =>
      _dz(t, _b, 15, FontWeight.w700, line: 20);

  /// Small pill button label (Follow): Inter 14/700.
  static TextStyle dzButtonS(ThemeData t) =>
      _dz(t, _b, 14, FontWeight.w700, line: 20);

  /// Badge ("Author", counts): Inter 11/700.
  static TextStyle dzBadge(ThemeData t) =>
      _dz(t, _b, 11, FontWeight.w700, line: 14);

  /// Badge, larger: Inter 12/700.
  static TextStyle dzBadgeL(ThemeData t) =>
      _dz(t, _b, 12, FontWeight.w700, line: 16);

  /// The accented part of a display headline, in the accent text colour
  /// (tealText on light, tealElectric on dark; AA at any size). [size] is one
  /// of [AppTypeTokens.displaySizes].
  static TextStyle displayAccent(ThemeData theme, {double size = 28}) {
    assert(AppTypeTokens.displaySizes.contains(size), 'not a display size');
    final colors =
        theme.extension<AppColors>() ??
        (theme.brightness == Brightness.dark
            ? AppColors.dark
            : AppColors.light);
    return _display(size).copyWith(color: colors.accentText);
  }
}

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

/// The photo viewer's bottom panel, as X's phone app draws it over black
/// (measured on x.com): muted grey for idle icons and counts, and X's pink,
/// green and blue for liked, reposted and bookmarked.
abstract final class AppPhotoPanel {
  static const Color muted = Color(0xFF71767B);
  static const Color liked = Color(0xFFF91880);
  static const Color reposted = Color(0xFF00BA7C);
  static const Color bookmarked = AppPalette.tealElectric;

  /// The "Post your reply" pill and its icon buttons.
  static const Color replyField = Color(0xFF202327);

  /// The panel is dark in both themes, so the dark theme's teal accent (the
  /// link colour of the feeds) is the one that reads on it.
  static const Color accent = AppPalette.tealElectric;

  /// The verified badge keeps its own blue (not an accent).
  static const Color verified = Color(0xFF1D9BF0);

  /// Sizes (dp): the author's avatar, the viewer's avatar, the reply pill's
  /// height, and the action glyphs.
  static const double authorAvatar = 40;
  static const double replyAvatar = 32;
  static const double replyFieldHeight = 40;
  static const double actionIcon = AppIconSize.actionViewer;
}

/// Sizes of the post screens' redesign (PostPhoto, Composer, Drafts).
abstract final class AppPostsLayout {
  /// The photo viewer's round controls (close, previous, next, view post).
  static const double photoButton = 44;

  /// The pearl wash behind them, over the black stage.
  static const double photoButtonTint = 0.12;
  static const double photoScrimTopHeight = 120;
  static const double photoScrimBottomHeight = 220;

  /// The phone viewer (screen 37): the header bar's padding (`10px 8px`)
  /// over [AppPalette.photoScrim], the position label's size, and the
  /// footer's padding (`10px 16px 18px`).
  static const double photoHeaderPadV = 10;
  static const double photoHeaderPadH = AppSpacing.sm;
  static const double photoHeaderLabel = 15;
  static const double photoFooterPadTop = 10;
  static const double photoFooterPadH = AppSpacing.md;
  static const double photoFooterPadBottom = 18;

  /// The phone footer's author avatar, its "Name · caption" text and the gap
  /// above the action row.
  static const double photoFooterAvatar = 32;
  static const double photoFooterText = 14;
  static const double photoFooterActionsGap = AppSpacing.sm;

  /// Follow and ALT sit beside the caption up to this text scale and from
  /// this screen width; past either they move to a line under it.
  static const double photoFooterInlineMaxScale = 1.3;
  static const double photoFooterInlineMinWidth = 360;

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

/// Geometry and light-palette details of the phone Article reader.
abstract final class AppArticleReader {
  static const ink = Color(0xFF0D1528);
  static const prose = Color(0xFF2A3446);
  static const rule = Color(0xFFE6EAEE);
  static const double toolbarHeight = 72;
  static const double toolbarInset = 8;
  static const double toolbarGap = 6;
  static const double actionSize = 44;
  static const double progressHeight = 3;
  static const double coverHeight = 210;
  static const double avatarSize = 36;
  static const double followHeight = 34;
  static const double followPadding = 15;
  static const double followTextSize = 13;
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
  static const double markWide = 130;
  static const double markRadiusPhone = 18;
  static const double markRadiusWide = 34;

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
  static const double wideMarkGap = 30;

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

  /// Explore's Trending and Media sections (the Explore reference): the
  /// section title's size, the gap above a section, the media row's target
  /// tile width (columns = row width / this, 3 to [mediaMaxColumns]), the
  /// tile's width : height and the See all page's grid gap.
  static const double sectionTitleSize = 22;
  static const double sectionGap = 20;
  static const double mediaTileTarget = 150;
  static const int mediaMinColumns = 3;
  static const int mediaMaxColumns = 6;

  /// The Trending Media grid on a tablet (600-1199), in both bands.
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
  static const double desktopFormWidth = 470;
  static const double heroDisplayMax = 88;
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
  static const double actionsGap = 14;
  static const double dividerGap = 22;
  static const double socialGap = 10;
  static const double socialHeight = 52;
  static const double socialMarkSize = 18;

  // Splash.
  static const double splashLogoPhone = 104;
  static const double splashLogoWide = 150;
  static const double splashLogoRadiusPhone = 28;
  static const double splashLogoRadiusWide = 40;
  static const double splashLogoHalo = 10;
  static const double splashWordmarkPhone = 18;
  static const double splashWordmarkWide = 22;
  static const double splashGap = 26;
  static const double splashTaglineTop = 40;
  static const double splashLoaderBottom = 64;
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
  static const Color ink = AppPalette.white;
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
  static const double avatar = 56;
  static const double avatarGap = 12;
  static const double nameSize = 16;
  static const double nameGap = 6;
  static const double statusSize = 12;
  static const double handleSize = 13;
  static const double bioTop = 8;
  static const double bioSize = 14;
  static const double bioHeight = 20 / 14;
  static const double metaTop = 6;
  static const double metaSize = 12;
  static const double metaGap = 12;
  static const double countsTop = 2;
  static const double countsSize = 13;
  static const double countsGap = 16;
  static const double actionsTop = 4;
  static const double buttonHeight = 36;
  static const double buttonGap = 8;
  static const double buttonSize = 13;

  /// The status label's ink (`#19A394`).
  static const Color statusInk = Color(0xFF19A394);

  /// The outline pill's border on a light page (`#CBD5E1`).
  static const Color outlineLight = Color(0xFFCBD5E1);

  /// Media tab grid: three columns, 2 dp apart and around.
  static const int mediaColumns = 3;
  static const double mediaGap = 2;
}
