import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

/// What stands on the teal band: navy, in both themes, as on the website.
final ThemeData appBandTheme = () {
  const ink = AppPalette.navy;
  final light = AppColors.light;
  return appLightTheme.copyWith(
    colorScheme: appLightTheme.colorScheme.copyWith(
      // The focus ring too: the accent would be lost on its own colour.
      primary: ink,
      onSurface: ink,
      onSurfaceVariant: ink,
      outline: ink,
      surfaceContainerHigh: AppPalette.white.withValues(alpha: .55),
    ),
    extensions: [
      ...appLightTheme.extensions.values.where((e) => e is! AppColors),
      light.copyWith(accentText: ink, uiBorder: ink),
    ],
  );
}();

/// The large words on the band, or over a page of it.
class AppBandTitle extends StatelessWidget {
  const AppBandTitle(this.text, {super.key, this.size = 40});

  final String text;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    // Already large: at twice the text the longest word would not fit.
    child: MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Text(
        text,
        style: appBandTheme.textTheme.displaySmall?.copyWith(
          fontSize: size,
          height: 1,
          letterSpacing: -.04 * size,
          color: AppPalette.navy,
        ),
      ),
    ),
  );
}

/// The City board page, the look of the website's first page: a teal band with
/// the [title], and a white [card] that starts on the band and ends on the
/// page.
///
/// Everything scrolls together but [footer], which is pinned at the bottom,
/// above the keyboard. [bottom] is at the foot of the window when there is
/// room, and after the rest when there is not.
class AppBoardPage extends StatelessWidget {
  const AppBoardPage({
    super.key,
    required this.top,
    required this.title,
    required this.card,
    this.titleSize,
    this.head,
    this.below,
    this.bottom,
    this.footer,
    this.aside,
    this.width = 480,
    this.cardPadding,
    this.announce = false,
  });

  /// The line above the title: the app's name or the progress, and the way
  /// out.
  final Widget top;
  final String title;
  final double? titleSize;

  /// Under the title, still on the band.
  final Widget? head;
  final Widget card;

  /// Under the card, on the page.
  final Widget? below;
  final Widget? bottom;
  final Widget? footer;

  /// Beside the card.
  final Widget? aside;

  /// The card's widest.
  final double width;
  final EdgeInsets? cardPadding;

  /// The page may take the place of the one that was open: say its title.
  final bool announce;

  /// How far the card reaches up onto the band.
  static const double _overlap = 44;
  static const double asideWidth = 340;
  static const double _asideGap = 56;

  @override
  Widget build(BuildContext context) {
    final safe = MediaQuery.paddingOf(context);
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    final edge = phone ? 14.0 : 32.0;
    final gutter = phone ? 20.0 : 32.0;
    final aside = this.aside;
    final wide = width + (aside == null ? 0 : _asideGap + asideWidth);

    Widget column(Widget child, double side) => Padding(
      padding: EdgeInsets.fromLTRB(side + safe.left, 0, side + safe.right, 0),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide),
          child: SizedBox(width: double.infinity, child: child),
        ),
      ),
    );

    final onBand = Theme(
      data: appBandTheme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              heightFactor: 1,
              child: top,
            ),
          ),
          SizedBox(height: phone ? AppSpacing.smd : 20),
          Semantics(
            liveRegion: announce,
            container: announce,
            child: AppBandTitle(title, size: titleSize ?? (phone ? 40 : 48)),
          ),
          if (head case final head?) ...[const SizedBox(height: 14), head],
          const SizedBox(height: 18),
        ],
      ),
    );

    final panel = AppBoardCard(padding: cardPadding, child: card);
    final upper = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: AppPalette.tealElectric,
          child: Padding(
            padding: EdgeInsets.only(top: phone ? AppSpacing.sm : 20),
            child: column(onBand, gutter),
          ),
        ),
        Stack(
          children: [
            const Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: _overlap,
              child: ColoredBox(color: AppPalette.tealElectric),
            ),
            column(
              aside == null
                  ? panel
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: _asideGap,
                      children: [
                        Expanded(child: panel),
                        Padding(
                          padding: const EdgeInsets.only(
                            top: _overlap + AppSpacing.md,
                          ),
                          child: SizedBox(width: asideWidth, child: aside),
                        ),
                      ],
                    ),
              edge,
            ),
          ],
        ),
        if (below case final below?)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: column(below, phone ? 32 : gutter),
          ),
        const SizedBox(height: 20),
      ],
    );

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Stays under the clock while the page scrolls.
            ColoredBox(
              color: AppPalette.tealElectric,
              child: SizedBox(height: safe.top),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: box.maxHeight),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        upper,
                        if (bottom case final bottom?)
                          Padding(
                            padding: EdgeInsets.only(
                              bottom: 20 + (footer == null ? safe.bottom : 0),
                            ),
                            child: column(bottom, gutter),
                          )
                        else if (footer == null)
                          SizedBox(height: safe.bottom),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (footer case final footer?)
              Padding(
                padding: EdgeInsets.only(
                  top: AppSpacing.sm,
                  bottom: 20 + safe.bottom,
                ),
                child: column(footer, gutter),
              ),
          ],
        ),
      ),
    );
  }
}

/// The white card of a City board page.
class AppBoardCard extends StatelessWidget {
  const AppBoardCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final phone = MediaQuery.sizeOf(context).width < AppBreakpoints.mobile;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(AppRadius.board),
        border: Border.all(color: context.appColors.hairline),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: padding ?? EdgeInsets.all(phone ? 18 : 28),
          child: child,
        ),
      ),
    );
  }
}
