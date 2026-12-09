import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/states/privacy_policy_link.dart';
import '../../../shared/widgets/primitives/display/app_brand_mark.dart';
import '../../../shared/widgets/primitives/buttons/app_pill_button.dart';
import '../domain/auth_failure.dart';
import 'bloc/auth_bloc.dart';
import 'bloc/auth_event.dart';
import 'bloc/auth_state.dart';
import 'widgets/auth_page_layout.dart';
import 'widgets/session_ended_notice.dart';
import 'widgets/social_sign_in_buttons.dart';

/// Gives signed-out visitors Google, Apple and email sign-in options.
class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) => BlocConsumer<AuthBloc, AuthState>(
    listenWhen: (previous, current) => current.failure != null,
    listener: (context, state) {
      final failure = state.failure;
      if (failure == null || failure.message.isEmpty) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failure.message)));
      context.read<AuthBloc>().add(const AuthFailureDismissed());
    },
    builder: (context, state) {
      final theme = Theme.of(context);
      final bloc = context.read<AuthBloc>();
      final busy = state.isSubmitting;
      final phone =
          AuthLook.of(MediaQuery.sizeOf(context).width) == AuthLook.phone;
      if (phone) {
        return _PhoneWelcome(state: state, bloc: bloc);
      }
      return AuthFrame(
        eyebrow: 'Zero distance',
        headline: 'Make ',
        accent: 'nearby',
        headlineTail: ' happen.',
        heroEyebrow: 'Good things start with a plan',
        heroHeadline: 'Your plans\ndeserve ',
        heroAccent: 'company',
        mark: const AppBrandMark(
          size: AppWelcomeLayout.markWide,
          radius: AppWelcomeLayout.markRadiusWide,
        ),
        actions: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SocialSignInButtons(
              stacked: true,
              isSubmitting: busy,
              googleBusy:
                  busy && state.submittingAction == AuthSubmitAction.google,
              appleBusy:
                  busy && state.submittingAction == AuthSubmitAction.apple,
              onGoogleTap: () => bloc.add(const AuthGoogleSignInRequested()),
              onAppleTap: () => bloc.add(const AuthAppleSignInRequested()),
            ),
            const AuthOrDivider(label: 'or keep it classic'),
            AppPillButton(
              label: 'Continue with Email',
              icon: Icons.mail_outline,
              size: AppButtonSize.large,
              onPressed: busy ? null : () => context.go(AppRouter.signInPath),
            ),
            const SizedBox(height: AppSpacing.sm),
            const Center(child: PrivacyPolicyLink()),
            const SiteLinksRow(),
            const SizedBox(height: AppSpacing.sm),
            const Divider(height: 1),
            AuthSwitchLine(
              prompt: 'New around here?',
              action: 'Find your people ↗',
              onPressed: busy ? null : () => context.go(AppRouter.signUpPath),
            ),
          ],
        ),
        children: [
          if (state.signedOutByDeviceRemoval ||
              state.signedOutAfterOwnRemoval) ...[
            SessionEndedNotice(afterOwnRemoval: state.signedOutAfterOwnRemoval),
            const SizedBox(height: AppSpacing.sm),
          ],
          Text(
            'Share what you want to do. Someone nearby wants that too.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      );
    },
  );
}

const _navy = AppPalette.navy;
const _teal = AppPalette.tealElectric;
const _muted = AppPalette.welcomeBody;
const _outline = BorderSide(color: AppPalette.uiBorderOnDark);

class _PhoneWelcome extends StatelessWidget {
  const _PhoneWelcome({required this.state, required this.bloc});

  final AuthState state;
  final AuthBloc bloc;

  @override
  Widget build(BuildContext context) {
    final signIn = state.isSubmitting
        ? null
        : () => context.go(AppRouter.signInPath);
    Widget link(String label, VoidCallback? onTap, TextStyle style) =>
        Semantics(
          link: true,
          child: InkWell(
            onTap: onTap,
            child: Text(label, style: style),
          ),
        );

    const legal = TextStyle(fontSize: 12, color: AppPalette.mutedOnDark);
    const legalLink = TextStyle(
      color: AppPalette.white,
      decoration: TextDecoration.underline,
      decorationColor: AppPalette.white,
    );
    return Theme(
      data: buildAppTheme(brightness: Brightness.dark),
      child: Scaffold(
        backgroundColor: _navy,
        body: Stack(
          children: [
            const Positioned(
              top: -150,
              left: -65,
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
                      style: const TextStyle(
                        fontFamily: 'Inter',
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
                              if (state.signedOutByDeviceRemoval ||
                                  state.signedOutAfterOwnRemoval) ...[
                                SessionEndedNotice(
                                  afterOwnRemoval:
                                      state.signedOutAfterOwnRemoval,
                                ),
                                const SizedBox(height: 8),
                              ],
                              const Text(
                                'ZERO DISTANCE',
                                style: TextStyle(
                                  color: AppPalette.welcomeEyebrow,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 2,
                                ),
                              ),
                              const SizedBox(height: 8),
                              const Text.rich(
                                TextSpan(
                                  text: 'Your plans\ndeserve ',
                                  children: [
                                    TextSpan(
                                      text: 'company.',
                                      style: TextStyle(color: _teal),
                                    ),
                                  ],
                                ),
                                style: TextStyle(
                                  fontSize: 38,
                                  height: 42 / 38,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -1.2,
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Share what you want to do. Someone nearby wants that too.',
                                style: TextStyle(
                                  color: _muted,
                                  fontSize: 16,
                                  height: 23 / 16,
                                ),
                              ),
                              const SizedBox(height: 22),
                              SocialSignInButtons(
                                stacked: true,
                                highlightGoogle: true,
                                welcomeStyle: true,
                                isSubmitting: state.isSubmitting,
                                googleBusy:
                                    state.isSubmitting &&
                                    state.submittingAction ==
                                        AuthSubmitAction.google,
                                appleBusy:
                                    state.isSubmitting &&
                                    state.submittingAction ==
                                        AuthSubmitAction.apple,
                                onGoogleTap: () =>
                                    bloc.add(const AuthGoogleSignInRequested()),
                                onAppleTap: () =>
                                    bloc.add(const AuthAppleSignInRequested()),
                              ),
                              const SizedBox(height: 10),
                              OutlinedButton(
                                onPressed: signIn,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(54),
                                  side: _outline,
                                  shape: const StadiumBorder(),
                                  foregroundColor: AppPalette.white,
                                  textStyle: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                child: const Text('Continue with Email'),
                              ),
                              const SizedBox(height: 16),
                              Wrap(
                                alignment: WrapAlignment.center,
                                children: [
                                  const Text(
                                    'Already have an account? ',
                                    style: TextStyle(
                                      color: _muted,
                                      fontSize: 14,
                                    ),
                                  ),
                                  link(
                                    'Sign in',
                                    signIn,
                                    const TextStyle(
                                      color: _teal,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              DefaultTextStyle.merge(
                                style: legal,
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
  Widget build(BuildContext context) => const Text(
    'DZEROTH',
    style: TextStyle(
      fontSize: 14,
      fontWeight: FontWeight.w800,
      letterSpacing: 5,
    ),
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
        borderRadius: BorderRadius.circular(20),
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
                      : 'Badminton \u00b7 Sat 7 AM',
                  style: TextStyle(
                    fontSize: 12,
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
            coffee ? 'Filter coffee & sketching' : 'Doubles, all levels',
            style: TextStyle(
              color: coffee ? AppPalette.white : _navy,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (coffee) ...[
            const SizedBox(height: 4),
            const Text(
              'Indiranagar \u00b7 2 spots left',
              style: TextStyle(color: AppPalette.welcomePlanMeta, fontSize: 13),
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
