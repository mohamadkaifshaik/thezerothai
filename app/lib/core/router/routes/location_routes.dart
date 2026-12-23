import 'package:go_router/go_router.dart';

import '../../../features/auth/presentation/widgets/auth_gate.dart';
import '../../../features/location/presentation/area_picker_screen.dart';
import '../../../features/location/presentation/onboarding_area_screen.dart';
import '../app_router.dart';

/// Root-level location routes: the area picker, which pops the chosen
/// `AreaRef`, and the area step of the sign-up. Needs `location` (`_locationFlagRedirect`).
List<RouteBase> locationRootRoutes() => [
  GoRoute(
    path: AppRouter.onboardingAreaPath,
    builder: (_, _) => const AuthGate(child: OnboardingAreaScreen()),
  ),
  GoRoute(
    path: AppRouter.areaPickerPath,
    pageBuilder: (context, state) => AreaPickerPage.of(state),
  ),
];
