import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/display/dz_mark.dart';
import '../../../../shared/widgets/primitives/layout/app_board_page.dart';
import 'entry_help.dart';

/// The page of someone who is not in yet: signing in, and what may stand
/// between signing in and Home. It carries on from the website: its teal
/// band, its words and its board of plans.
///
/// From [AppBreakpoints.expanded] up the board stands beside a card with the
/// [title] and the [body]; below that the title is on the band and the card
/// under it, with [below] after it and [bottom] at the foot of the window.
class EntryPage extends StatelessWidget {
  const EntryPage({
    super.key,
    required this.title,
    required this.body,
    this.switcher,
    this.below,
    this.bottom,
    this.onBack,
    this.showBack = false,
    this.announce = false,
  });

  final String title;
  final Widget body;

  /// Between the title and the body, built for the band ([onBand] true) or for
  /// the card.
  final Widget Function(bool onBand)? switcher;
  final Widget? below;
  final Widget? bottom;

  /// The way back to Welcome; null while it is not possible now.
  final VoidCallback? onBack;

  /// A back button in the header; without it the header names the app.
  final bool showBack;

  /// The page may take the place of the one that was open: say its title.
  final bool announce;

  static const String backLabel = 'All sign-in options';

  /// Whether the board has room beside the page.
  static bool isSplit(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= AppBreakpoints.expanded;

  @override
  Widget build(BuildContext context) {
    final top = Row(
      children: [
        if (showBack)
          Transform.translate(
            // The glyph, not its tap area, on the margin.
            offset: Offset(
              Directionality.of(context) == TextDirection.ltr ? -10 : 10,
              0,
            ),
            child: AppIconButton(
              icon: DzIcons.back,
              glyphSize: 24,
              tooltip: backLabel,
              onPressed: onBack,
            ),
          ),
        Expanded(
          child: showBack && !isSplit(context)
              ? const SizedBox.shrink()
              : const EntryBrand(),
        ),
        const AuthHelpButton(),
      ],
    );
    final switcher = this.switcher;
    if (!isSplit(context)) {
      return AppBoardPage(
        top: top,
        title: title,
        titleSize: MediaQuery.sizeOf(context).width < 360 ? 30 : 36,
        announce: announce,
        head: switcher?.call(true),
        card: body,
        below: below,
        bottom: bottom,
      );
    }
    return EntrySplit(
      top: top,
      card: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            liveRegion: announce,
            container: announce,
            child: Semantics(
              header: true,
              child: Text(title, style: AppTextStyles.dzEntryTitle(context)),
            ),
          ),
          const SizedBox(height: 18),
          if (switcher != null) ...[
            switcher(false),
            const SizedBox(height: 20),
          ],
          body,
          if (below case final below?) ...[
            const SizedBox(height: AppSpacing.md),
            below,
          ],
          if (bottom case final bottom?) ...[
            const SizedBox(height: AppSpacing.smd),
            bottom,
          ],
        ],
      ),
    );
  }
}

/// The entry pages on a wide window: the website's headline and board, with
/// the [card] beside them.
class EntrySplit extends StatelessWidget {
  const EntrySplit({super.key, required this.top, required this.card});

  final Widget top;
  final Widget card;

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= AppBreakpoints.desktop;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Stack(
                children: [
                  const Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    height: 440,
                    child: ColoredBox(color: AppPalette.tealElectric),
                  ),
                  SafeArea(
                    child: Center(
                      heightFactor: 1,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1184),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.xl,
                            20,
                            AppSpacing.xl,
                            AppSpacing.xxl,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Theme(data: appBandTheme, child: top),
                              SizedBox(height: desktop ? AppSpacing.xl : 20),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: desktop ? 56 : 32,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        AppBandTitle(
                                          kEntryHeadline,
                                          size: desktop ? 72 : 46,
                                        ),
                                        SizedBox(height: desktop ? 40 : 28),
                                        const EntryBoard(rows: 4),
                                      ],
                                    ),
                                  ),
                                  SizedBox(
                                    width: desktop ? 440 : 400,
                                    child: AppBoardCard(child: card),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [children] spread over the height of the window, first at the top and last
/// at the bottom; the page scrolls when they do not fit.
class EntryFill extends StatelessWidget {
  const EntryFill({super.key, required this.children, required this.padding});

  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: box.maxHeight),
        child: Padding(
          padding: padding,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          ),
        ),
      ),
    ),
  );
}

/// The app's icon and name.
class EntryBrand extends StatelessWidget {
  const EntryBrand({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    spacing: 12,
    children: [
      DecoratedBox(
        decoration: BoxDecoration(
          color: AppPalette.navy,
          borderRadius: BorderRadius.circular(10),
        ),
        child: DzMark(size: size, color: AppPalette.white),
      ),
      Flexible(
        child: Text(
          'DZEROTH',
          style: AppTextStyles.wordmark(Theme.of(context))
              .copyWith(fontSize: AppFontSize.body, letterSpacing: 1.2),
        ),
      ),
    ],
  );
}

/// The headline of the website's first page.
const kEntryHeadline = 'See what your city is up to';
const _kSampleNote = 'Sample plans in Hyderabad.';

typedef _SamplePlan = ({
  String time,
  String title,
  String place,
  int spots,
  int taken,
});

/// The first rows of the board on the website (`web/landing.html`).
const List<_SamplePlan> _samplePlans = [
  (
    time: '6:30 PM',
    title: 'Filter coffee and design critique',
    place: 'Jubilee Hills',
    spots: 4,
    taken: 2,
  ),
  (
    time: '7:00 PM',
    title: 'Quiet deep-work sprint',
    place: 'Banjara Hills',
    spots: 5,
    taken: 2,
  ),
  (
    time: '8:00 PM',
    title: 'Doubles badminton',
    place: 'Madhapur',
    spots: 3,
    taken: 2,
  ),
  (
    time: '8:30 PM',
    title: 'Biryani, table for six',
    place: 'Secunderabad',
    spots: 5,
    taken: 3,
  ),
];

/// The board of plans, to say what the app is for. A drawing, and it says so:
/// nobody's plans, not to be opened, and silent to a screen reader.
class EntryBoard extends StatelessWidget {
  const EntryBoard({super.key, this.rows = 3, this.bare = false});

  final int rows;

  /// Without a card of its own: it is in one.
  final bool bare;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final board = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, plan) in _samplePlans.take(rows).indexed) ...[
          if (i > 0) Divider(height: 1, color: context.appColors.hairline),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 11),
            child: Row(
              spacing: 14,
              children: [
                Text(
                  plan.time,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: AppTypeTokens.weightUi,
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        plan.title,
                        style: AppTextStyles.dzRowTitle(
                          theme,
                        ).copyWith(fontSize: AppFontSize.body, height: 19 / 15),
                      ),
                      Text(plan.place, style: small),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 4,
                  children: [
                    Row(
                      spacing: 4,
                      children: [
                        for (var s = 0; s < plan.spots; s++)
                          Container(
                            width: 11,
                            height: 11,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: s < plan.taken
                                  ? theme.colorScheme.onSurface
                                  : null,
                              border: Border.all(
                                color: theme.colorScheme.onSurface,
                                width: 1.5,
                              ),
                            ),
                          ),
                      ],
                    ),
                    Text(
                      '${plan.spots - plan.taken} left',
                      style: small?.copyWith(
                        color: theme.colorScheme.onSurface,
                        fontWeight: AppTypeTokens.weightUi,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.xs),
        Text(_kSampleNote, style: small),
      ],
    );
    return ExcludeSemantics(
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: bare
            ? board
            : AppBoardCard(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  18,
                ),
                child: board,
              ),
      ),
    );
  }
}
