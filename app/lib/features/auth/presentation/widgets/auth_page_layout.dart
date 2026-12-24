import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/states/privacy_policy_link.dart';
import '../../../../shared/widgets/primitives/display/app_rings.dart';
import 'entry_help.dart';
import 'entry_page.dart';

/// Which of the three looks a width gets: one column on phones, a centred
/// column on narrow tablets, and the brand panel + form split from
/// [AppBreakpoints.expanded] up (landscape tablets, laptops, desktops).
enum AuthLook {
  phone,
  tablet,
  desktop;

  static AuthLook of(double width) => width < AppBreakpoints.mobile
      ? phone
      : width < AppBreakpoints.expanded
      ? tablet
      : desktop;

  /// The form panel's side padding: tighter on the even split.
  static double formPadding(double width) => width < AppBreakpoints.desktop
      ? AppAuthLayout.splitFormPaddingH
      : AppAuthLayout.desktopFormPaddingH;
}

/// The auth pages' frame for a page that is not sign-in or sign-up (Create
/// profile, Account deleted), from the same mocks: a phone page with the
/// [actions] pinned to the bottom, a centred tablet column between the
/// wordmark and the footer, and the desktop hero + form split. The words of
/// the form header and of the hero are the caller's.
class AuthFrame extends StatelessWidget {
  const AuthFrame({
    super.key,
    required this.eyebrow,
    required this.headline,
    required this.accent,
    required this.children,
    required this.actions,
    this.headlineTail = '.',
    this.phoneAction,
    this.phoneHeader,
    this.wideFooter,
  });

  final String eyebrow;
  final String headline;
  final String accent;

  /// Between the headline and the actions.
  final List<Widget> children;

  /// The buttons, full width.
  final Widget actions;

  /// What follows the accent word of the headline.
  final String headlineTail;

  /// At the top end of the phone page (Sign out).
  final Widget? phoneAction;
  final Widget? phoneHeader;

  /// Under [actions] on tablet and desktop (Sign out).
  final Widget? wideFooter;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        switch (AuthLook.of(constraints.maxWidth)) {
          AuthLook.phone => _phone(context),
          AuthLook.tablet => _tablet(context),
          AuthLook.desktop => _desktop(context, constraints.maxWidth),
        },
  );

  Widget _header(double size, {double fieldsTop = AppAuthLayout.fieldsTop}) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Eyebrow(eyebrow),
          const SizedBox(height: AppAuthLayout.eyebrowGap),
          _Headline(
            lead: headline,
            accent: accent,
            size: size,
            tail: headlineTail,
          ),
          SizedBox(height: fieldsTop),
        ],
      );

  Widget _body() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, child) in children.indexed) ...[
        if (i > 0) const SizedBox(height: AppAuthLayout.phoneFieldGap),
        child,
      ],
    ],
  );

  Widget _wide() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _header(AppAuthLayout.wideDisplaySize),
      _body(),
      const SizedBox(height: AppSpacing.lg),
      actions,
      ?wideFooter,
    ],
  );

  Widget _phoneText() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _header(
        phoneHeader == null ? AppAuthLayout.phoneDisplaySize : 30,
        fieldsTop: phoneHeader == null ? AppAuthLayout.phoneFieldsTop : 6,
      ),
      _body(),
    ],
  );

  Widget _phone(BuildContext context) => _Backdrop(
    rings: phoneHeader != null ? const [] : AppAuthLayout.phoneRings,
    ringsCentre: (size) => Offset(
      size.width - AppAuthLayout.phoneRingsFromTopEnd.dx,
      AppAuthLayout.phoneRingsFromTopEnd.dy,
    ),
    solidBackground: phoneHeader != null,
    child: _FillScroll(
      builder: (minHeight) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppAuthLayout.phonePaddingH,
            AppAuthLayout.phonePaddingTop,
            AppAuthLayout.phonePaddingH,
            AppAuthLayout.phonePaddingBottom,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  phoneHeader ??
                      Row(
                        children: [
                          const Expanded(child: _Wordmark()),
                          ?phoneAction,
                        ],
                      ),
                  SizedBox(
                    height: phoneHeader == null
                        ? AppAuthLayout.phoneHeaderTop
                        : 14,
                  ),
                  _phoneText(),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [actions],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _tablet(BuildContext context) => _Backdrop(
    rings: AppAuthLayout.wideRings,
    ringsCentre: (size) => Offset(
      size.width - AppAuthLayout.tabletRingsFromTopEnd.dx,
      AppAuthLayout.tabletRingsFromTopEnd.dy,
    ),
    child: _FillScroll(
      builder: (minHeight) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: minHeight),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppAuthLayout.tabletPaddingH,
            vertical: AppAuthLayout.tabletPaddingV,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(children: [Expanded(child: _Wordmark())]),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppAuthLayout.tabletFormWidth,
                  ),
                  child: _wide(),
                ),
              ),
              const _Footer(),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _desktop(BuildContext context, double width) => Scaffold(
    body: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const EntryPanel(),
        Expanded(
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surface,
            child: SafeArea(
              child: _FillScroll(
                builder: (minHeight) => ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minHeight),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: AuthLook.formPadding(width),
                      vertical: AppAuthLayout.desktopHeroPaddingV,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            maxWidth: AppAuthLayout.desktopFormWidth,
                          ),
                          child: _wide(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

/// The phone and tablet page: the hero wash on dark (the mocks), the plain
/// surface on light, with teal rings behind the content.
class _Backdrop extends StatelessWidget {
  const _Backdrop({
    required this.rings,
    required this.ringsCentre,
    required this.child,
    this.solidBackground = false,
  });

  final List<(double, double)> rings;
  final Offset Function(Size size) ringsCentre;
  final Widget child;
  final bool solidBackground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          gradient: dark && !solidBackground ? AppGradients.hero : null,
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: AppRings(
                rings: rings,
                color: context.appColors.accentText,
                centre: ringsCentre,
              ),
            ),
            SafeArea(child: child),
          ],
        ),
      ),
    );
  }
}

/// A scroll view whose child is told the viewport height, so a column can
/// fill the screen and still scroll when it is taller (large text, small
/// screens, the keyboard).
class _FillScroll extends StatelessWidget {
  const _FillScroll({required this.builder});

  final Widget Function(double minHeight) builder;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        SingleChildScrollView(child: builder(constraints.maxHeight)),
  );
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Text('DZEROTH', style: AppTextStyles.wordmark(Theme.of(context))),
  );
}

class _Eyebrow extends StatelessWidget {
  const _Eyebrow(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text.toUpperCase(),
    style: AppTextStyles.eyebrow(Theme.of(context))
        .copyWith(color: context.appColors.accentText),
  );
}

class _Headline extends StatelessWidget {
  const _Headline({
    required this.lead,
    required this.accent,
    required this.size,
    this.tail = '.',
  });

  final String lead;
  final String accent;
  final double size;
  final String tail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.displayLarge!.copyWith(
      fontSize: size,
      letterSpacing: AppTypeTokens.displayTracking * size,
      color: theme.colorScheme.onSurface,
    );
    return Semantics(
      header: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: lead),
            TextSpan(
              text: accent,
              style: TextStyle(color: context.appColors.accentText),
            ),
            TextSpan(text: tail),
          ],
        ),
        style: base,
      ),
    );
  }
}

/// "© year DZEROTH · Privacy Policy · Help" (tablet and desktop mocks).
class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final link = TextButton.styleFrom(
      foregroundColor: theme.colorScheme.onSurfaceVariant,
      textStyle: muted,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
    );
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('© ${DateTime.now().year} DZEROTH', style: muted),
        Text(' · ', style: muted),
        TextButton(
          style: link,
          onPressed: () => launchPrivacyPolicy(context),
          child: const Text('Privacy Policy'),
        ),
        Text(' · ', style: muted),
        TextButton(
          style: link,
          onPressed: () => launchTerms(context),
          child: const Text('Terms'),
        ),
        Text(' · ', style: muted),
        TextButton(
          style: link,
          onPressed: () => launchAbout(context),
          child: const Text('About'),
        ),
        Text(' · ', style: muted),
        TextButton(
          style: link,
          onPressed: () => showAuthHelp(context),
          child: const Text('Help'),
        ),
      ],
    );
  }
}
