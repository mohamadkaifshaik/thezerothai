import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../../features/account/presentation/account_deleted_screen.dart';
import '../../../features/account/presentation/delete_account_screen.dart';
import '../../../features/auth/presentation/auth_screen.dart';
import '../../../features/auth/presentation/welcome_screen.dart';
import '../../../features/auth/presentation/widgets/auth_gate.dart';
import '../../../features/onboarding/presentation/create_profile_screen.dart';
import '../../../features/onboarding/presentation/onboarding_communities_screen.dart';
import '../../../features/onboarding/presentation/profile_photo_step_screen.dart';
import '../../../features/onboarding/presentation/session_error_screen.dart';
import '../../widgets/states/splash_screen.dart';
import '../app_router.dart';

/// Splash, welcome, sign-in, sign-up, onboarding, session-error and the
/// onboarding delete-account routes (all outside the shell).
List<RouteBase> authRoutes() => [
  GoRoute(path: '/', builder: (context, state) => const SplashScreen()),
  GoRoute(
    path: AppRouter.welcomePath,
    builder: (context, state) => const WelcomeScreen(),
  ),
  // One page under two addresses: switching between them keeps what was typed.
  for (final signUp in [false, true])
    GoRoute(
      path: signUp ? AppRouter.signUpPath : AppRouter.signInPath,
      pageBuilder: (context, state) => MaterialPage<void>(
        key: const ValueKey('auth'),
        name: state.uri.path,
        child: AuthScreen(signUp: signUp),
      ),
    ),
  GoRoute(
    path: AppRouter.onboardingPath,
    builder: (context, state) => const AuthGate(child: CreateProfileScreen()),
  ),
  GoRoute(
    path: AppRouter.onboardingPhotoPath,
    builder: (context, state) =>
        const AuthGate(child: ProfilePhotoStepScreen()),
  ),
  GoRoute(
    path: AppRouter.onboardingCommunitiesPath,
    builder: (context, state) =>
        const AuthGate(child: OnboardingCommunitiesScreen()),
  ),
  GoRoute(
    path: AppRouter.sessionErrorPath,
    builder: (context, state) => const AuthGate(child: SessionErrorScreen()),
  ),
  // No AuthGate: unverified callers must reach it too (the gate would
  // swap in the verification prompt).
  GoRoute(
    path: AppRouter.onboardingDeletePath,
    // In the shell the bottom inset is the floating bar's; out here it is
    // the home indicator, which the setup page asks for by itself.
    builder: (context, state) => MediaQuery.removePadding(
      context: context,
      removeBottom: true,
      child: DeleteAccountScreen(
        homeIndicator: MediaQuery.paddingOf(context).bottom,
      ),
    ),
  ),
];

/// Shown after an account was deleted. The deletion screen passes the
/// deleted uid as `extra` (absent after a reload).
GoRoute accountDeletedRoute() => GoRoute(
  path: AppRouter.accountDeletedPath,
  builder: (context, state) => AccountDeletedScreen(
    deletedUid: state.extra is String ? state.extra! as String : null,
  ),
);
