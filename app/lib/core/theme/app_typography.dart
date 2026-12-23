part of 'app_theme.dart';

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

/// The text sizes (sp) of a style written out in a widget. Prefer a role of
/// the text theme or an [AppTextStyles] style; a size of its own is for a
/// widget that needs a weight or a line height no role has.
abstract final class AppFontSize {
  static const double badge = 11;
  static const double caption = 12;
  static const double small = 13;
  static const double label = 14;
  static const double body = 15;
  static const double row = 16;
  static const double title = 17;
  static const double heading = 20;
  static const double pageTitle = 22;
}

/// The brand families: Inter Display for headings and display text, Inter
/// for body and UI text.
///
/// `Inter.ttf` is one variable TTF with `wght` 100-900 and `opsz` 14-32 axes;
/// Inter Display is its `opsz` 32 cut, so every role names the same family
/// and [_type] sets the optical size. Weight is `fontWeight` only (the engine
/// maps it onto `wght`, `test/core/theme/typography_test.dart`).
abstract final class AppFonts {
  /// Display, headings, screen titles, wordmark and eyebrow (Inter Display).
  static const String display = 'Inter';

  /// Body, UI labels, buttons, inputs and post text (Inter).
  static const String body = 'Inter';

  /// The Dz roles' headings: Inter Display like every other heading.
  static const String heading = display;
}

/// Whether a style is a heading: large ([AppTypeTokens.displayOpszFrom] sp
/// and up) and bold (w700 and up). Headings always set in Inter Display,
/// whichever family the role names, so the brand rule holds app-wide.
bool _isHeading(double size, FontWeight weight) =>
    size >= AppTypeTokens.displayOpszFrom && weight.value >= 700;

TextStyle _type(
  String family,
  double size,
  FontWeight weight, {
  required double height,
  double tracking = 0,
}) {
  final resolved = _isHeading(size, weight) ? AppFonts.display : family;
  return TextStyle(
    fontFamily: resolved,
    fontSize: size,
    fontWeight: weight,
    fontVariations: resolved == AppFonts.display
        ? [
            // Inter Display (opsz 32) for headings, Inter (opsz 14) for
            // text.
            FontVariation(
              'opsz',
              size >= AppTypeTokens.displayOpszFrom
                  ? AppTypeTokens.opszDisplay
                  : AppTypeTokens.opszText,
            ),
          ]
        : null,
    height: height,
    // Tracking is relative to size (em), never an absolute value.
    letterSpacing: tracking * size,
    textBaseline: TextBaseline.alphabetic,
    leadingDistribution: TextLeadingDistribution.even,
  );
}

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
  // line heights are the artboards' px values (1 px = 1 dp). Families follow
  // the brand system, not the artboards: any heading (see [_isHeading]) sets
  // in Inter Display, the rest in Inter. Where an artboard sets no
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

  /// The Plans headline ("What's your plan?", DzPlans): Inter Display 32/800, -1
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

  /// Hero name on the Profile band (DzProfile): Inter Display 26/800, -0.5, 31.
  static TextStyle dzHeroName(ThemeData t) =>
      _dz(t, _h, 26, FontWeight.w800, line: 31, spacing: -0.5);

  /// Hero title of a detail page (ZPlanDetail): Inter 26/800, -0.6, 31.
  static TextStyle dzHeroTitle(ThemeData t) =>
      _dz(t, _b, 26, FontWeight.w800, line: 31, spacing: -0.6);

  /// Screen title in a Dz header (DzPlans, DzMessages) and the Settings back
  /// header (DzSettings): Inter Display 24/800.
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

  /// The Settings back-header title (DzSettings): Inter Display 24/800, no
  /// spacing.
  static TextStyle dzBackTitleSettings(ThemeData t) =>
      _dz(t, _h, 24, FontWeight.w800, line: 30);

  /// The opened post's back-header title ("Post", DzPost): Inter Display 20/800
  /// (no line-height in the artboard: the 25 default).
  static TextStyle dzBackTitle(ThemeData t) => _dz(t, _h, 20, FontWeight.w800);

  /// The thread back-header title (DzThread): Inter Display 20/800 on a 24 line.
  static TextStyle dzBackTitleThread(ThemeData t) =>
      _dz(t, _h, 20, FontWeight.w800, line: 24);

  /// The composer's header title (DzCompose): Inter Display 18/800.
  static TextStyle dzComposeTitle(ThemeData t) =>
      _dz(t, _h, 18, FontWeight.w800, line: 24);

  /// Empty-state title (DzPlans "No plans yet"): Inter Display 22/800.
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

  /// The wordmark in the Home bar (DzHome, DzMedia): Inter Display 17/800, 5 px
  /// spacing.
  static TextStyle dzWordmark(ThemeData t) =>
      _dz(t, _h, 17, FontWeight.w800, line: 22, spacing: 5);

  /// The smaller wordmark on the Profile band (DzProfile): Inter Display 15/800,
  /// 5 px spacing.
  static TextStyle dzWordmarkSmall(ThemeData t) =>
      _dz(t, _h, 15, FontWeight.w800, line: 20, spacing: 5);

  /// The welcome wordmark (ZWelcome): Inter 14/800, 5 px spacing.
  static TextStyle dzWordmarkWelcome(ThemeData t) =>
      _dz(t, _b, 14, FontWeight.w800, line: 18, spacing: 5);

  /// The italic "D0" monogram inside an avatar: 14/800 italic (12 for a 36 dp
  /// avatar, 22-26 for hero avatars via [size]). [family] is [AppFonts.heading] (Inter Display) on
  /// the Dz screens and [AppFonts.body] (Inter) on the Z screens.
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
