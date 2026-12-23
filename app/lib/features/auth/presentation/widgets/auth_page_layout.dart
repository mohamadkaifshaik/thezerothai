import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/icons/dz_icon.dart';
import '../../../../core/icons/dz_icon_data.dart';
import '../../../../core/icons/dz_icons.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/theme_mode_cubit.dart';
import '../../../../core/widgets/states/privacy_policy_link.dart';
import '../../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../../../../shared/widgets/primitives/overlays/app_dialog.dart';
import '../../../../shared/widgets/primitives/display/app_rings.dart';
import 'email_password_form.dart';

/// The words of one auth mode. Phone, tablet and desktop show the same
/// copy, form and actions; only the arrangement differs.
@immutable
class AuthCopy {
  const AuthCopy._({
    required this.eyebrow,
    required this.headline,
    required this.accent,
    required this.heroHeadline,
    required this.heroAccent,
    required this.submitLabel,
    required this.switchPrompt,
    required this.switchAction,
  });

  final String eyebrow;

  /// The form headline: [headline] then [accent] in the accent colour, then
  /// a full stop.
  final String headline;
  final String accent;

  /// The desktop hero headline, built the same way.
  final String heroHeadline;
  final String heroAccent;

  final String submitLabel;
  final String switchPrompt;
  final String switchAction;

  static const signIn = AuthCopy._(
    eyebrow: 'Your people are here',
    headline: 'Good to see ',
    accent: 'you',
    heroHeadline: 'Your plans\ndeserve ',
    heroAccent: 'company',
    submitLabel: 'Sign in',
    switchPrompt: 'New to DZEROTH?',
    switchAction: 'Create an account',
  );

  static const signUp = AuthCopy._(
    eyebrow: 'Good things start with a plan',
    headline: 'A plan starts ',
    accent: 'here',
    heroHeadline: 'Start something\n',
    heroAccent: 'nearby',
    submitLabel: 'Create account',
    switchPrompt: 'Already have an account?',
    switchAction: 'Sign in',
  );
}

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

  /// The brand panel's and the form panel's shares of a split [width]:
  /// even on landscape tablets and small laptops, so the form keeps room,
  /// and 1.6 : 1 from [AppBreakpoints.desktop] up.
  static (int, int) splitFlex(double width) => width < AppBreakpoints.desktop
      ? (1, 1)
      : (AppAuthLayout.desktopHeroFlex, AppAuthLayout.desktopFormFlex);

  /// The brand panel's width in a split of [width].
  static double heroWidth(double width) {
    final (hero, form) = splitFlex(width);
    return width * hero / (hero + form);
  }

  /// The form panel's side padding: tighter on the even split.
  static double formPadding(double width) => width < AppBreakpoints.desktop
      ? AppAuthLayout.splitFormPaddingH
      : AppAuthLayout.desktopFormPaddingH;
}

/// Builds the screen's form for a look; the page passes how to arrange the
/// fields and the submit button.
typedef AuthFormFactory = Widget Function({
  required bool fieldIcons,
  required bool dense,
  required EmailPasswordFormBuilder builder,
});

/// Sign-in and sign-up use separate phone layouts, a centred tablet column
/// between the wordmark and footer, and the desktop hero and form split.
class AuthPageLayout extends StatelessWidget {
  const AuthPageLayout({
    super.key,
    required this.copy,
    required this.signUp,
    required this.form,
    required this.social,
    required this.onSwitchMode,
    required this.onBack,
  });

  final AuthCopy copy;
  final bool signUp;
  final AuthFormFactory form;

  /// The provider row uses the phone sign-in artboard's style on that screen.
  final Widget Function({required bool phoneSignIn}) social;

  /// Null while a request is in flight.
  final VoidCallback? onSwitchMode;

  /// "All sign-in options": back to Welcome. Null while a request is in
  /// flight.
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        switch (AuthLook.of(constraints.maxWidth)) {
          AuthLook.phone => signUp ? _phone(context) : _phoneSignIn(context),
          AuthLook.tablet => _tablet(context),
          AuthLook.desktop => _desktop(context, constraints.maxWidth),
        },
  );

  /// Everything under the submit button, in every look.
  Widget _after(
    BuildContext context, {
    required bool privacyLink,
    bool divider = true,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (divider)
        const AuthOrDivider()
      else
        const SizedBox(height: AppAuthLayout.actionsGap),
      social(phoneSignIn: false),
      const SizedBox(height: AppSpacing.sm),
      AuthSwitchLine(
        prompt: copy.switchPrompt,
        action: copy.switchAction,
        onPressed: onSwitchMode,
      ),
      if (signUp) ...[
        const SizedBox(height: AppSpacing.xs),
        const SignUpConsent(),
      ] else if (privacyLink) ...[
        const Center(child: PrivacyPolicyLink()),
        const SiteLinksRow(),
      ],
    ],
  );

  Widget _formHeader(
    BuildContext context,
    double size, {
    double fieldsTop = AppAuthLayout.fieldsTop,
    bool backLink = true,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (backLink) _BackLink(onPressed: onBack),
      _Eyebrow(copy.eyebrow),
      const SizedBox(height: AppAuthLayout.eyebrowGap),
      _Headline(lead: copy.headline, accent: copy.accent, size: size),
      SizedBox(height: fieldsTop),
    ],
  );

  Widget _phone(BuildContext context) => _Backdrop(
    rings: AppAuthLayout.phoneRings,
    ringsCentre: (size) => Offset(
      size.width - AppAuthLayout.phoneRingsFromTopEnd.dx,
      AppAuthLayout.phoneRingsFromTopEnd.dy,
    ),
    child: _FillScroll(
      builder: (minHeight) => form(
        fieldIcons: false,
        dense: true,
        builder: (context, fields, submit) => ConstrainedBox(
          constraints: BoxConstraints(minHeight: minHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppAuthLayout.phonePaddingH,
              AppAuthLayout.phonePaddingTop,
              AppAuthLayout.phonePaddingH,
              AppAuthLayout.phonePaddingBottom,
            ),
            // Fields at the top, actions at the bottom (the mock's
            // `margin-top: auto`); scrolls when it cannot fit.
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        // The phone mocks' "All sign-in options" link, as an
                        // icon so the wordmark and controls keep the row.
                        IconButton(
                          tooltip: _backLabel,
                          onPressed: onBack,
                          icon: const Icon(
                            Icons.arrow_back,
                            size: AppIconSize.md,
                          ),
                        ),
                        const Expanded(child: _Wordmark()),
                        const AuthAppearanceControl(),
                        const _HelpButton(),
                      ],
                    ),
                    SizedBox(height: AppAuthLayout.phoneHeaderTop),
                    _formHeader(
                      context,
                      AppAuthLayout.phoneDisplaySize,
                      fieldsTop: AppAuthLayout.phoneFieldsTop,
                      backLink: false,
                    ),
                    fields,
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      submit,
                      // The phone SignUp mock has no "or" rule.
                      _after(context, privacyLink: true, divider: !signUp),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  Widget _phoneSignIn(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: colors.surface,
        scrolledUnderElevation: 0,
        shape: const RoundedRectangleBorder(),
        toolbarHeight: 76,
        leadingWidth: 52,
        titleSpacing: 6,
        title: const Text('Sign in'),
        titleTextStyle: TextStyle(
          fontFamily: AppFonts.body,
          color: colors.onSurface,
          fontSize: AppFontSize.pageTitle,
          fontWeight: FontWeight.w800,
          letterSpacing: -.4,
        ),
        centerTitle: false,
        leading: Padding(
          padding: const EdgeInsetsDirectional.only(start: 8),
          child: IconButton(
            tooltip: _backLabel,
            onPressed: onBack,
            style: IconButton.styleFrom(fixedSize: const Size.square(44)),
            icon: const DzIcon(DzIcons.back, size: 22),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, thickness: 1, color: colors.surfaceDim),
        ),
      ),
      body: SafeArea(
        child: form(
          fieldIcons: false,
          dense: true,
          builder: (context, fields, submit) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Headline(
                  lead: copy.headline,
                  accent: copy.accent,
                  tail: ' again.',
                  size: 30,
                  style: TextStyle(
                    fontFamily: AppFonts.body,
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    height: 1.2,
                    letterSpacing: -.8,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Sign in with the email you used to join.',
                  style: TextStyle(
                    fontFamily: AppFonts.body,
                    fontSize: AppFontSize.body,
                    height: 19 / 15,
                    fontWeight: FontWeight.w400,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 22),
                fields,
                const SizedBox(height: 8),
                submit,
                const AuthOrDivider(phoneSignIn: true),
                social(phoneSignIn: true),
                const SizedBox(height: 10),
                AuthSwitchLine(
                  prompt: 'New around here?',
                  action: 'Create an account',
                  onPressed: onSwitchMode,
                  phoneSignIn: true,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _wideForm(BuildContext context, {required bool privacyLink}) => form(
    fieldIcons: true,
    dense: false,
    builder: (context, fields, submit) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _formHeader(context, AppAuthLayout.wideDisplaySize),
        fields,
        submit,
        _after(context, privacyLink: privacyLink),
      ],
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
              const Row(
                children: [
                  Expanded(child: _Wordmark()),
                  AuthAppearanceControl(),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.xl),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppAuthLayout.tabletFormWidth,
                  ),
                  child: _wideForm(context, privacyLink: false),
                ),
              ),
              const _Footer(),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _desktop(BuildContext context, double width) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: AuthLook.splitFlex(width).$1,
            child: _DesktopHero(
              eyebrow: copy.eyebrow,
              headline: copy.heroHeadline,
              accent: copy.heroAccent,
              width: AuthLook.heroWidth(width),
            ),
          ),
          Expanded(
            flex: AuthLook.splitFlex(width).$2,
            child: ColoredBox(
              color: theme.colorScheme.surface,
              child: SafeArea(
                child: Stack(
                  children: [
                    _FillScroll(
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
                                child: _wideForm(context, privacyLink: false),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const PositionedDirectional(
                      top: AppSpacing.md,
                      end: AppSpacing.md,
                      child: AuthAppearanceControl(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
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
    required this.heroEyebrow,
    required this.heroHeadline,
    required this.heroAccent,
    required this.children,
    required this.actions,
    this.headlineTail = '.',
    this.mark,
    this.phoneAction,
    this.phoneHeader,
    this.wideFooter,
    this.phonePreview,
  });

  final String eyebrow;
  final String headline;
  final String accent;
  final String heroEyebrow;
  final String heroHeadline;
  final String heroAccent;

  /// Between the headline and the actions.
  final List<Widget> children;

  /// The buttons, full width.
  final Widget actions;

  /// What follows the accent word of the headline.
  final String headlineTail;

  /// The brand mark of the welcome page: centred under the wordmark on the
  /// phone (the text and actions then sit at the bottom, with the mark above
  /// the free space), above the eyebrow on tablet and in the desktop hero.
  final Widget? mark;

  /// At the top end of the phone page (Sign out).
  final Widget? phoneAction;
  final Widget? phoneHeader;

  /// Welcome's plan illustration and brand treatment on narrow screens.
  final Widget? phonePreview;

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

  Widget _wide({bool withMark = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (withMark && mark != null) ...[
        Align(alignment: AlignmentDirectional.centerStart, child: mark),
        const SizedBox(height: AppWelcomeLayout.wideMarkGap),
      ],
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
      if (phonePreview != null) ...[
        _Eyebrow(eyebrow),
        const SizedBox(height: AppSpacing.sm),
        _Headline(
          lead: heroHeadline,
          accent: heroAccent,
          size: AppWelcomeLayout.phoneHeadlineSize,
        ),
        const SizedBox(height: AppSpacing.sm),
      ] else
        _header(
          phoneHeader == null ? AppAuthLayout.phoneDisplaySize : 30,
          fieldsTop: phoneHeader == null ? AppAuthLayout.phoneFieldsTop : 6,
        ),
      _body(),
    ],
  );

  Widget _phone(BuildContext context) => _Backdrop(
    rings: phoneHeader != null
        ? const []
        : phonePreview == null
        ? AppAuthLayout.phoneRings
        : AppWelcomeLayout.phoneRings,
    ringsCentre: (size) => phonePreview == null
        ? Offset(
            size.width - AppAuthLayout.phoneRingsFromTopEnd.dx,
            AppAuthLayout.phoneRingsFromTopEnd.dy,
          )
        : AppWelcomeLayout.phoneRingsCentre,
    solidBackground: phonePreview != null || phoneHeader != null,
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
                          if (phonePreview != null && mark != null) ...[
                            mark!,
                            const SizedBox(width: AppSpacing.smd),
                          ],
                          const Expanded(child: _Wordmark()),
                          ?phoneAction,
                        ],
                      ),
                  if (phonePreview != null) ...[
                    const SizedBox(height: AppSpacing.lg),
                    phonePreview!,
                  ] else if (mark != null) ...[
                    const SizedBox(height: AppWelcomeLayout.phoneMarkTop),
                    Center(child: mark),
                  ] else ...[
                    SizedBox(
                      height: phoneHeader == null
                          ? AppAuthLayout.phoneHeaderTop
                          : 14,
                    ),
                    _phoneText(),
                  ],
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (mark != null || phonePreview != null) ...[
                      _phoneText(),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    actions,
                  ],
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
                  child: _wide(withMark: true),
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
        Expanded(
          flex: AuthLook.splitFlex(width).$1,
          child: _DesktopHero(
            eyebrow: heroEyebrow,
            headline: heroHeadline,
            accent: heroAccent,
            mark: mark,
            width: AuthLook.heroWidth(width),
          ),
        ),
        Expanded(
          flex: AuthLook.splitFlex(width).$2,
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

/// The desktop brand panel: always the dark hero (desktop SignIn / SignUp
/// `section.hero`), whatever the appearance.
class _DesktopHero extends StatelessWidget {
  const _DesktopHero({
    required this.eyebrow,
    required this.headline,
    required this.accent,
    required this.width,
    this.mark,
  });

  final String eyebrow;
  final String headline;
  final String accent;
  final double width;
  final Widget? mark;

  @override
  Widget build(BuildContext context) {
    final textWidth = width - 2 * AppAuthLayout.desktopHeroPaddingH;
    final size = (textWidth / 9).clamp(
      AppAuthLayout.heroDisplayMin,
      AppAuthLayout.heroDisplayMax,
    );
    return Theme(
      data: buildAppTheme(brightness: Brightness.dark),
      child: Builder(
        builder: (context) {
          return DecoratedBox(
            decoration: const BoxDecoration(gradient: AppGradients.hero),
            child: Stack(
              children: [
                Positioned.fill(
                  child: AppRings(
                    rings: AppAuthLayout.wideRings,
                    color: context.appColors.accentText,
                    centre: (size) => Offset(
                      math.min(380, size.width / 2),
                      size.height * .55,
                    ),
                  ),
                ),
                SafeArea(
                  child: _FillScroll(
                    builder: (minHeight) => ConstrainedBox(
                      constraints: BoxConstraints(minHeight: minHeight),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppAuthLayout.desktopHeroPaddingH,
                          vertical: AppAuthLayout.desktopHeroPaddingV,
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _Wordmark(),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: AppSpacing.xl,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (mark != null) ...[
                                    mark!,
                                    const SizedBox(
                                      height: AppWelcomeLayout.wideMarkGap,
                                    ),
                                  ],
                                  _Eyebrow(eyebrow),
                                  const SizedBox(height: AppSpacing.md),
                                  // The form panel carries the page heading;
                                  // this one is decoration for readers.
                                  _Headline(
                                    lead: headline,
                                    accent: accent,
                                    size: size,
                                    header: false,
                                  ),
                                  const SizedBox(height: AppSpacing.xl),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: AppAuthLayout.heroBodyWidth,
                                    ),
                                    // Short windows (landscape tablets,
                                    // small laptops) drop the detail lines.
                                    child: AuthShowcase(
                                      dense:
                                          MediaQuery.sizeOf(context).height <
                                          AppAuthLayout.showcaseDetailMinHeight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const _Footer(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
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
    this.header = true,
    this.tail = '.',
    this.style,
  });

  final String lead;
  final String accent;
  final double size;
  final bool header;
  final String tail;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base =
        style ??
        theme.textTheme.displayLarge!.copyWith(
          fontSize: size,
          letterSpacing: AppTypeTokens.displayTracking * size,
          color: theme.colorScheme.onSurface,
        );
    return Semantics(
      header: header,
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

/// A rule with a word in the middle ("or", "or keep it classic").
class AuthOrDivider extends StatelessWidget {
  const AuthOrDivider({super.key, this.label = 'or', this.phoneSignIn = false});

  final String label;
  final bool phoneSignIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rule = Divider(
      height: 1,
      thickness: phoneSignIn ? 1 : null,
      color: phoneSignIn ? theme.colorScheme.surfaceDim : null,
    );
    return Padding(
      padding: EdgeInsets.symmetric(
        vertical: phoneSignIn ? 22 : AppAuthLayout.dividerGap,
      ),
      // The label wraps at large text instead of overflowing; the rules keep
      // what is left.
      child: LayoutBuilder(
        builder: (context, constraints) => Row(
          children: [
            Expanded(child: rule),
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth * .7),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.smd),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: phoneSignIn ? FontWeight.w400 : null,
                    height: phoneSignIn ? 16 / 13 : null,
                  ),
                ),
              ),
            ),
            Expanded(child: rule),
          ],
        ),
      ),
    );
  }
}

/// "New here? Sign up": a muted question and an accent action.
class AuthSwitchLine extends StatelessWidget {
  const AuthSwitchLine({
    super.key,
    required this.prompt,
    required this.action,
    required this.onPressed,
    this.phoneSignIn = false,
  });

  final String prompt;
  final String action;
  final VoidCallback? onPressed;
  final bool phoneSignIn;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final promptStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      fontWeight: phoneSignIn ? FontWeight.w400 : null,
      height: phoneSignIn ? 17 / 14 : null,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: phoneSignIn ? 4 : 0,
      children: [
        Text(prompt, style: promptStyle),
        TextButton(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: context.appColors.accentText,
            padding: phoneSignIn ? EdgeInsets.zero : null,
            minimumSize: phoneSignIn ? const Size(0, 48) : null,
            tapTargetSize: phoneSignIn
                ? MaterialTapTargetSize.shrinkWrap
                : null,
            textStyle: phoneSignIn
                ? promptStyle?.copyWith(fontWeight: FontWeight.w700)
                : null,
          ),
          child: Text(action),
        ),
      ],
    );
  }
}

const _backLabel = 'All sign-in options';

/// "← All sign-in options" above the eyebrow (the SignIn and SignUp mocks).
class _BackLink extends StatelessWidget {
  const _BackLink({required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        foregroundColor: context.appColors.accentText,
        padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
      ),
      icon: const Icon(Icons.arrow_back, size: AppIconSize.md),
      label: const Text(_backLabel),
    ),
  );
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

class _HelpButton extends StatelessWidget {
  const _HelpButton();

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Help',
    onPressed: () => showAuthHelp(context),
    icon: const Icon(Icons.help_outline, size: AppIconSize.md),
  );
}

/// What the auth pages offer, with the Privacy Policy.
void showAuthHelp(BuildContext context) => showAppDialog<void>(
  context: context,
  maxWidth: AppSize.alertDialogMax,
  builder: (context) => AppDialog(
    title: 'A plan starts here.',
    body: const Text(
      'Sign in or create an account with your email, or continue with an available '
      'provider. New email accounts need verification before you can '
      'continue.\n\n'
      'Location is optional. Dzeroth never reads your device\'s location; '
      'you can choose an area later in Settings.',
    ),
    actions: [
      AppPillButton(
        label: 'Help centre',
        variant: AppButtonVariant.outline,
        onPressed: () => launchHelpPage(context),
      ),
      AppPillButton(
        label: 'Privacy Policy',
        variant: AppButtonVariant.outline,
        onPressed: () => launchPrivacyPolicy(context),
      ),
      AppPillButton(
        label: 'Got it',
        onPressed: () => Navigator.of(context).pop(),
      ),
    ],
  ),
);

/// Light, Dark or System, before there is a Settings screen to reach.
class AuthAppearanceControl extends StatelessWidget {
  const AuthAppearanceControl({super.key});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ThemeModeCubit?>();
    if (cubit == null) return const SizedBox.shrink();
    return BlocBuilder<ThemeModeCubit, ThemeMode>(
      builder: (context, mode) => PopupMenuButton<ThemeMode>(
        tooltip: 'Appearance',
        initialValue: mode,
        onSelected: cubit.select,
        icon: Icon(switch (mode) {
          ThemeMode.light => Icons.light_mode_outlined,
          ThemeMode.dark => Icons.dark_mode_outlined,
          ThemeMode.system => Icons.brightness_auto_outlined,
        }, size: AppIconSize.md),
        itemBuilder: (_) => [
          for (final choice in [
            ThemeMode.light,
            ThemeMode.dark,
            ThemeMode.system,
          ])
            CheckedPopupMenuItem(
              value: choice,
              checked: choice == mode,
              child: Text(
                choice == ThemeMode.system ? 'System' : themeModeLabel(choice),
              ),
            ),
        ],
      ),
    );
  }
}

/// What DZEROTH is, in five real features, for the brand panel and the
/// welcome page: nearby intentions, local plans, reels, threaded discussions
/// and end-to-end encrypted messages. Each row is one reading-order item.
class AuthShowcase extends StatelessWidget {
  const AuthShowcase({super.key, this.compact = false, this.dense = false});

  /// Wrapping chips (narrow tablets) instead of icon rows with a line of
  /// detail.
  final bool compact;

  /// Icon rows with the title only.
  final bool dense;

  static const items = <(DzIconData, String, String)>[
    (
      DzIcons.mapPin,
      'Nearby intentions',
      'Say what you want to do and meet people close by who want it too.',
    ),
    (
      DzIcons.calendar,
      'Local plans',
      'Turn an idea into a plan with a time, a place and open spots.',
    ),
    (
      DzIcons.play,
      'Reels and media',
      'Short videos and photos from the people around you.',
    ),
    (
      DzIcons.reply,
      'Threaded discussions',
      'Conversations that stay readable, reply by reply.',
    ),
    (
      DzIcons.lock,
      'Private messages',
      'End-to-end encrypted with MLS. Only the people in the chat can read '
          'them.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final teal = context.appColors.accentText;
    final muted = theme.colorScheme.onSurfaceVariant;
    Widget glyph(DzIconData icon) => Container(
      width: AppAuthLayout.showcaseGlyph,
      height: AppAuthLayout.showcaseGlyph,
      decoration: BoxDecoration(
        color: teal.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      alignment: Alignment.center,
      child: DzIcon(icon, size: AppIconSize.md, color: teal),
    );
    if (compact) {
      return Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          for (final (icon, title, _) in items)
            Container(
              padding: const EdgeInsetsDirectional.fromSTEB(
                AppSpacing.smd,
                AppSpacing.sm,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.pill),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DzIcon(icon, size: AppIconSize.sm, color: teal),
                  const SizedBox(width: AppSpacing.sm),
                  Text(title, style: theme.textTheme.labelMedium),
                ],
              ),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (icon, title, detail)) in items.indexed) ...[
          if (i > 0) SizedBox(height: dense ? AppSpacing.smd : AppSpacing.md),
          MergeSemantics(
            child: Row(
              crossAxisAlignment: dense
                  ? CrossAxisAlignment.center
                  : CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(child: glyph(icon)),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      if (!dense) ...[
                        const SizedBox(height: 2),
                        Text(
                          detail,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// The sign-up consent line: the 13+ eligibility statement with the Terms of
/// Service and Privacy Policy as inline links. It is the only place the
/// entry screens state the age requirement.
class SignUpConsent extends StatefulWidget {
  const SignUpConsent({super.key});

  @override
  State<SignUpConsent> createState() => _SignUpConsentState();
}

class _SignUpConsentState extends State<SignUpConsent> {
  late final _terms = TapGestureRecognizer()
    ..onTap = () => launchTerms(context);
  late final _privacy = TapGestureRecognizer()
    ..onTap = () => launchPrivacyPolicy(context);

  @override
  void dispose() {
    _terms.dispose();
    _privacy.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      height: 1.5,
    );
    final accent = context.appColors.accentText;
    final link = TextStyle(
      color: accent,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
      decorationColor: accent,
    );
    return Text.rich(
      TextSpan(
        children: [
          const TextSpan(
            text:
                "By creating an account, you confirm you're 13 or older and "
                'agree to our ',
          ),
          TextSpan(text: 'Terms of Service', style: link, recognizer: _terms),
          const TextSpan(text: ' and '),
          TextSpan(text: 'Privacy Policy', style: link, recognizer: _privacy),
          const TextSpan(text: '.'),
        ],
      ),
      style: base,
      textAlign: TextAlign.center,
    );
  }
}
