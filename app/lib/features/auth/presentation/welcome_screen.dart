import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/privacy_policy_link.dart';
import '../../../shared/widgets/primitives/display/app_brand_mark.dart';
import '../../../shared/widgets/primitives/display/dz_mark.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../domain/auth_failure.dart';
import 'bloc/auth_bloc.dart';
import 'bloc/auth_event.dart';
import 'bloc/auth_state.dart';
import 'widgets/auth_page_layout.dart';
import 'widgets/email_password_form.dart';
import 'widgets/session_ended_notice.dart';
import 'widgets/social_sign_in_buttons.dart';

/// The signed-out front door. Create account is the primary action and
/// Sign in the secondary one; Google and Apple follow as quicker routes.
/// Phones get one dark column with sample plans; narrow tablets a centred
/// column with the feature chips; wider screens the brand panel (features
/// and the encryption note) beside the action panel.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  // A provider sign-in error, inline above the provider buttons.
  String? _error;

  void _provider(AuthEvent event) {
    if (_error != null) setState(() => _error = null);
    context.read<AuthBloc>().add(event);
  }

  @override
  Widget build(BuildContext context) => BlocConsumer<AuthBloc, AuthState>(
    listenWhen: (previous, current) => current.failure != null,
    listener: (context, state) {
      final failure = state.failure;
      if (failure == null || failure.message.isEmpty) return;
      setState(() => _error = failure.message);
      context.read<AuthBloc>().add(const AuthFailureDismissed());
    },
    builder: (context, state) {
      final theme = Theme.of(context);
      final look = AuthLook.of(MediaQuery.sizeOf(context).width);
      final actions = _WelcomeActions(
        state: state,
        error: _error,
        onProvider: _provider,
        onDark: look == AuthLook.phone,
      );
      if (look == AuthLook.phone) {
        return _PhoneWelcome(state: state, actions: actions);
      }
      return AuthFrame(
        eyebrow: 'Welcome to DZEROTH',
        headline: 'Make ',
        accent: 'nearby',
        headlineTail: ' happen.',
        heroEyebrow: 'Zero distance',
        heroHeadline: 'Your plans\ndeserve ',
        heroAccent: 'company',
        mark: const AppBrandMark(
          size: AppWelcomeLayout.markWide,
          radius: AppWelcomeLayout.markRadiusWide,
        ),
        // The page footer carries Privacy, Terms, About and Help.
        actions: actions,
        children: [
          if (state.showsSessionEndNotice) SessionEndedNotice.of(state),
          Text(
            'Meet builders, founders, and thoughtful people nearby. Calm feeds, real plans, encrypted chat.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (look == AuthLook.tablet) ...[
            const SizedBox(height: AppSpacing.xs),
            const AuthShowcase(compact: true),
          ],
        ],
      );
    },
  );
}

/// Create account, Sign in, the provider row and the encryption note: the
/// same actions in every look ([onDark] for the phone's navy page).
class _WelcomeActions extends StatelessWidget {
  const _WelcomeActions({
    required this.state,
    required this.error,
    required this.onProvider,
    required this.onDark,
  });

  final AuthState state;
  final String? error;
  final void Function(AuthEvent event) onProvider;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final busy = state.isSubmitting;
    final theme = Theme.of(context);
    final muted = onDark
        ? AppPalette.mutedOnDark
        : theme.colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppPillButton(
          label: 'Create account',
          size: AppButtonSize.large,
          onPressed: busy ? null : () => context.go(AppRouter.signUpPath),
        ),
        const SizedBox(height: AppWelcomeLayout.providerGap),
        onDark
            ? OutlinedButton(
                onPressed: busy ? null : () => context.go(AppRouter.signInPath),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(
                    AppAuthLayout.socialHeight,
                  ),
                  side: _outline,
                  shape: const StadiumBorder(),
                  foregroundColor: AppPalette.white,
                  textStyle: theme.textTheme.labelLarge?.copyWith(
                    fontSize: AppFontSize.row,
                  ),
                ),
                child: const Text('Sign in'),
              )
            : AppPillButton(
                label: 'Sign in',
                variant: AppButtonVariant.outline,
                size: AppButtonSize.large,
                onPressed: busy ? null : () => context.go(AppRouter.signInPath),
              ),
        const AuthOrDivider(label: 'or continue with'),
        SocialSignInButtons(
          welcomeStyle: onDark,
          isSubmitting: busy,
          googleBusy: busy && state.submittingAction == AuthSubmitAction.google,
          appleBusy: busy && state.submittingAction == AuthSubmitAction.apple,
          onGoogleTap: () => onProvider(const AuthGoogleSignInRequested()),
          onAppleTap: () => onProvider(const AuthAppleSignInRequested()),
        ),
        // The reserved error line doubles as the gap before the note.
        AuthFormError(message: error),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            _WelcomeTrustPill(label: 'No ads', onDark: onDark),
            _WelcomeTrustPill(label: 'Your own tabs', onDark: onDark),
            _WelcomeTrustPill(label: 'E2EE DMs', onDark: onDark),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        MergeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_outline, size: AppIconSize.sm, color: muted),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  'Private messages are end-to-end encrypted.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(color: muted),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WelcomeTrustPill extends StatelessWidget {
  const _WelcomeTrustPill({required this.label, required this.onDark});

  final String label;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: onDark
            ? AppPalette.white.withValues(alpha: 0.08)
            : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: onDark
              ? AppPalette.white.withValues(alpha: 0.14)
              : colors.outlineVariant,
        ),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: onDark ? AppPalette.welcomeBody : colors.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

const _navy = AppPalette.navy;
const _teal = AppPalette.tealElectric;
const _muted = AppPalette.welcomeBody;
const _outline = BorderSide(color: AppPalette.uiBorderOnDark, width: 1.5);

class _PhoneWelcome extends StatelessWidget {
  const _PhoneWelcome({required this.state, required this.actions});

  final AuthState state;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    Widget link(String label, VoidCallback? onTap, TextStyle style) =>
        Semantics(
          link: true,
          child: InkWell(
            onTap: onTap,
            child: Text(label, style: style),
          ),
        );

    const legal = TextStyle(
      fontSize: AppFontSize.caption,
      color: AppPalette.mutedOnDark,
    );
    const legalLink = TextStyle(
      color: AppPalette.white,
      decoration: TextDecoration.underline,
      decorationColor: AppPalette.white,
    );
    final darkTheme = buildAppTheme(brightness: Brightness.dark);
    return Theme(
      data: darkTheme,
      child: Scaffold(
        backgroundColor: _navy,
        body: Stack(
          children: [
            const PositionedDirectional(
              top: -150,
              start: -65,
              child: CustomPaint(size: Size.square(520), painter: _Rings()),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (constraints.maxHeight - 44).clamp(
                        0.0,
                        double.infinity,
                      ),
                    ),
                    child: DefaultTextStyle(
                      style: TextStyle(
                        fontFamily: AppFonts.body,
                        color: AppPalette.white,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Column(
                            children: [
                              _WelcomeWordmark(),
                              SizedBox(height: 18),
                              _PlanPreview(),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (state.showsSessionEndNotice) ...[
                                SessionEndedNotice.of(state),
                                const SizedBox(height: 8),
                              ],
                              Text(
                                'ZERO DISTANCE',
                                style: AppTextStyles.eyebrow(darkTheme)
                                    .copyWith(
                                      color: AppPalette.welcomeEyebrow,
                                      fontSize: AppFontSize.small,
                                    ),
                              ),
                              const SizedBox(height: 8),
                              Semantics(
                                header: true,
                                child: Text.rich(
                                  const TextSpan(
                                    text: 'Your plans\ndeserve ',
                                    children: [
                                      TextSpan(
                                        text: 'company.',
                                        style: TextStyle(color: _teal),
                                      ),
                                    ],
                                  ),
                                  style: AppTextStyles.dzHeadlineXl(darkTheme)
                                      .copyWith(color: AppPalette.white),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Meet builders, founders, and thoughtful people nearby. Calm feeds, real plans, encrypted chat.',
                                style: darkTheme.textTheme.bodyLarge?.copyWith(
                                  color: _muted,
                                  fontSize: AppFontSize.row,
                                  height: 23 / 16,
                                ),
                              ),
                              const SizedBox(height: 22),
                              actions,
                              const SizedBox(height: 12),
                              DefaultTextStyle.merge(
                                style: legal,
                                textAlign: TextAlign.center,
                                child: Wrap(
                                  alignment: WrapAlignment.center,
                                  children: [
                                    const Text(
                                      'By continuing you agree to the ',
                                    ),
                                    link(
                                      'Terms',
                                      () => launchTerms(context),
                                      legalLink,
                                    ),
                                    const Text(' and '),
                                    link(
                                      'Privacy Policy',
                                      () => launchPrivacyPolicy(context),
                                      legalLink,
                                    ),
                                    const Text('.'),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WelcomeWordmark extends StatelessWidget {
  const _WelcomeWordmark();

  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const DzMark(size: 28),
      const SizedBox(width: AppSpacing.sm),
      Text(
        'DZEROTH',
        style: AppTextStyles.wordmark(Theme.of(context)).copyWith(
          color: AppPalette.white,
          fontSize: AppFontSize.label,
          fontWeight: FontWeight.w800,
          letterSpacing: 5,
        ),
      ),
    ],
  );
}

class _Rings extends CustomPainter {
  const _Rings();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final center = size.center(Offset.zero);
    canvas.drawCircle(center, 110, paint..color = _teal.withValues(alpha: .22));
    canvas.drawCircle(center, 180, paint..color = _teal.withValues(alpha: .14));
    canvas.drawCircle(center, 250, paint..color = _teal.withValues(alpha: .08));
  }

  @override
  bool shouldRepaint(_Rings oldDelegate) => false;
}

class _PlanPreview extends StatelessWidget {
  const _PlanPreview();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: 270,
      width: double.infinity,
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 6,
              top: 20,
              width: (constraints.maxWidth - 6).clamp(0.0, 230.0),
              child: Transform.rotate(
                angle: -.069813,
                child: const _PlanCard(coffee: true),
              ),
            ),
            Positioned(
              right: 0,
              top: 130,
              width: constraints.maxWidth.clamp(0.0, 220.0),
              child: Transform.rotate(
                angle: .052360,
                child: const _PlanCard(coffee: false),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.coffee});

  static const _green = AppPalette.welcomePlanGreen;
  final bool coffee;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: 1.2,
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: coffee ? AppPalette.welcomePlanSlate : _green,
        borderRadius: BorderRadius.circular(AppRadius.cardSmall),
        boxShadow: const [
          BoxShadow(
            color: AppPalette.welcomePlanShadow,
            blurRadius: 30,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (coffee) ...[
                const DecoratedBox(
                  decoration: BoxDecoration(
                    color: _teal,
                    shape: BoxShape.circle,
                  ),
                  child: SizedBox.square(dimension: 8),
                ),
                const SizedBox(width: 8),
              ],
              Flexible(
                child: Text(
                  coffee
                      ? 'Coffee \u00b7 Today 5:30 PM'
                      : 'Coworking \u00b7 Sat 10 AM',
                  style: TextStyle(
                    fontSize: AppFontSize.caption,
                    fontWeight: coffee ? FontWeight.w400 : FontWeight.w600,
                    color: coffee
                        ? AppPalette.welcomePlanMeta
                        : AppPalette.text2,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            coffee ? 'Founder coffee & teardown' : 'Weekend build sprint',
            style: TextStyle(
              color: coffee ? AppPalette.white : _navy,
              fontSize: AppFontSize.row,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (coffee) ...[
            const SizedBox(height: 4),
            const Text(
              'Indiranagar \u00b7 2 spots left',
              style: TextStyle(
                color: AppPalette.welcomePlanMeta,
                fontSize: AppFontSize.small,
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            SizedBox(
              width: 62,
              height: 26,
              child: Stack(
                children: [
                  for (final (index, color) in const [
                    AppPalette.welcomeParticipantRose,
                    AppPalette.welcomeParticipantSlate,
                    AppPalette.welcomeParticipantSage,
                  ].indexed)
                    Positioned(
                      left: index * 18.0,
                      child: Container(
                        width: 26,
                        height: 26,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color,
                          border: Border.all(color: _green, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
