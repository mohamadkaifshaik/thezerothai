import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../shared/widgets/primitives/buttons/app_icon_button.dart';
import '../../../../shared/widgets/primitives/display/app_scene.dart';
import '../../../../shared/widgets/primitives/display/app_seats.dart';
import '../../../../shared/widgets/primitives/display/dz_mark.dart';
import 'entry_help.dart';

/// The page of someone who is not in yet: signing in, and what may stand
/// between signing in and Home.
///
/// From [AppBreakpoints.expanded] up the dark [EntryPanel] stands beside the
/// [body]; below that the page is one column with a header. On a phone
/// [actions] are pinned at the bottom, above the keyboard; where the window is
/// too low for that, and on wider windows, they follow the body. [after]
/// comes last.
class EntryPage extends StatelessWidget {
  const EntryPage({
    super.key,
    required this.body,
    required this.actions,
    this.after,
    this.onBack,
    this.showBack = false,
    this.centred = false,
  });

  final Widget body;
  final Widget actions;
  final Widget? after;

  /// The way back to Welcome; null while it is not possible now.
  final VoidCallback? onBack;

  /// A back button in the header; without it the header names the app.
  final bool showBack;

  /// The body in the middle of the page on phones, not at the top.
  final bool centred;

  static const double formWidth = 400;
  static const String backLabel = 'All sign-in options';

  /// Whether the dark panel has room beside the page.
  static bool isSplit(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= AppBreakpoints.expanded;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final split = isSplit(context);
    final phone = media.size.width < AppBreakpoints.mobile;
    // Pinned actions must leave room for a field above the keyboard.
    final pinned =
        phone &&
        media.size.height - media.viewInsets.bottom >=
            360 * media.textScaler.scale(1);
    final back = showBack
        ? AppIconButton(
            icon: DzIcons.back,
            glyphSize: 24,
            tooltip: backLabel,
            onPressed: onBack,
          )
        : null;
    const help = AuthHelpButton();
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [body, if (!pinned) actions, ?after],
    );
    final Widget page;
    if (split) {
      page = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const EntryPanel(),
          Expanded(
            child: SafeArea(
              left: false,
              child: Stack(
                children: [
                  _CentredScroll(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                      vertical: 64,
                    ),
                    child: column,
                  ),
                  if (back != null)
                    PositionedDirectional(top: 12, start: 12, child: back),
                  const PositionedDirectional(top: 12, end: 12, child: help),
                ],
              ),
            ),
          ),
        ],
      );
    } else {
      final gutter = phone ? 20.0 : 32.0;
      page = SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: back == null
                  ? EdgeInsets.fromLTRB(gutter, 20, AppSpacing.sm, 0)
                  : const EdgeInsets.fromLTRB(
                      AppSpacing.xs,
                      AppSpacing.sm,
                      AppSpacing.sm,
                      0,
                    ),
              child: Row(
                children: [
                  if (back != null) ...[
                    back,
                    const Spacer(),
                  ] else
                    const Expanded(child: EntryBrand()),
                  help,
                ],
              ),
            ),
            Expanded(
              child: centred || !phone
                  ? _CentredScroll(
                      padding: EdgeInsets.symmetric(
                        horizontal: gutter,
                        vertical: AppSpacing.md,
                      ),
                      child: column,
                    )
                  : SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        gutter,
                        AppSpacing.sm,
                        gutter,
                        20,
                      ),
                      child: column,
                    ),
            ),
            if (pinned)
              Padding(
                padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 20),
                child: actions,
              ),
          ],
        ),
      );
    }
    return Scaffold(body: page);
  }
}

/// [child] in the middle, at most [EntryPage.formWidth] wide; it scrolls when
/// it is taller than the window.
class _CentredScroll extends StatelessWidget {
  const _CentredScroll({required this.child, required this.padding});

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: padding,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: EntryPage.formWidth),
        child: child,
      ),
    ),
  );
}

/// The app's icon and name.
class EntryBrand extends StatelessWidget {
  const EntryBrand({super.key, this.onDark = false, this.size = 36});

  /// On the navy panel, where the icon is light, in both themes.
  final bool onDark;

  final double size;

  @override
  Widget build(BuildContext context) {
    final light = onDark || Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: light ? AppPalette.white : AppPalette.navy,
            borderRadius: BorderRadius.circular(10),
          ),
          child: DzMark(
            size: size,
            color: light ? AppPalette.navy : AppPalette.white,
          ),
        ),
        Flexible(
          child: Text(
            'DZEROTH',
            style: AppTextStyles.wordmark(
              onDark ? appDarkTheme : Theme.of(context),
            ).copyWith(fontSize: AppFontSize.body, letterSpacing: 1.2),
          ),
        ),
      ],
    );
  }
}

const kEntryHeadline = 'Your plans\ndeserve company.';
const kEntryPitch = 'Share what you want to do. Someone nearby wants that too.';

/// The dark side of the entry pages on tablet and desktop: what the app is
/// for, shown by a plan. Navy in both themes.
class EntryPanel extends StatelessWidget {
  const EntryPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final desktop = size.width >= AppBreakpoints.desktop;
    final padding = desktop ? 64.0 : 40.0;
    return Theme(
      data: appDarkTheme,
      child: ColoredBox(
        color: AppPalette.navy,
        child: SizedBox(
          width: math.min(700, size.width * (desktop ? .49 : .45)),
          child: SafeArea(
            right: false,
            child: EntryFill(
              padding: EdgeInsets.all(padding),
              children: [
                const EntryBrand(onDark: true, size: 40),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: EntryPlanCard(coverHeight: desktop ? 180 : 130),
                  ),
                ),
                EntryPitch(size: desktop ? 56 : 40, lead: desktop ? 18 : 16),
              ],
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

/// The headline of the app and the sentence under it, on navy.
class EntryPitch extends StatelessWidget {
  const EntryPitch({super.key, required this.size, this.lead = 16});

  final double size;

  /// The size of the sentence.
  final double lead;

  @override
  Widget build(BuildContext context) {
    final text = appDarkTheme.textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          // Already large: at twice the text the longest word would not fit.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.4,
            child: Text(
              kEntryHeadline,
              style: text.displaySmall?.copyWith(
                fontSize: size,
                height: 1.045,
                letterSpacing: -.035 * size,
                color: AppPalette.white,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.smd),
        Text(
          kEntryPitch,
          style: AppTextStyles.dzLead(appDarkTheme)
              .copyWith(fontSize: lead, height: lead == 18 ? 28 / 18 : 24 / 16),
        ),
      ],
    );
  }
}

/// A plan as the app shows one, to say what it is for before any words do. It
/// is a drawing: nobody's plan, not to be opened, and silent to a screen
/// reader. For the navy pages, so always dark.
class EntryPlanCard extends StatelessWidget {
  const EntryPlanCard({super.key, required this.coverHeight});

  final double coverHeight;

  @override
  Widget build(BuildContext context) {
    final colors = appDarkTheme.colorScheme;
    final text = appDarkTheme.textTheme;
    return ExcludeSemantics(
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.2,
        child: Theme(
          data: appDarkTheme,
          child: Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(AppRadius.card),
              border: Border.all(color: AppColors.dark.controlBorder),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: coverHeight,
                  child: const AppScene(AppSceneKind.coffee),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: AppSpacing.smd,
                  ),
                  child: Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Today, 5:30 PM',
                              style: text.bodySmall?.copyWith(
                                fontWeight: AppTypeTokens.weightUi,
                                color: AppColors.dark.accentText,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Filter coffee and sketching',
                              style: AppTextStyles.dzRowTitle(appDarkTheme)
                                  .copyWith(height: 21 / 16),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                const AppSeats(total: 5, taken: 2, size: 18),
                                Text(
                                  '3 spots left',
                                  style: text.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.md,
                          vertical: 9,
                        ),
                        decoration: const ShapeDecoration(
                          color: AppPalette.white,
                          shape: StadiumBorder(),
                        ),
                        child: Text(
                          'Ask to join',
                          style: text.labelMedium?.copyWith(
                            color: AppPalette.navy,
                            fontWeight: AppTypeTokens.weightUi,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
