import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/account/data/account_repository.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/location/data/location_repository.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fakes/fake_location_repository.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockAccountRepository extends Mock implements AccountRepository {}

class MockAuthRepository extends Mock implements AuthRepository {}

class MockIdentityRepository extends Mock implements IdentityRepository {}

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _NoThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

/// After the profile the router goes on to the area step, and an old link to
/// the photo step, which is part of the profile now, leads nowhere.
void main() {
  late MockAuthBloc authBloc;
  late MockOnboardingBloc onboardingBloc;

  const user = AppUser(
    uid: 'uid-1',
    email: 'a@example.com',
    emailVerified: true,
    isPasswordProvider: true,
  );

  setUp(() {
    authBloc = MockAuthBloc();
    onboardingBloc = MockOnboardingBloc();
  });

  Future<String> openUserRoute(
    WidgetTester tester, {
    required AuthState auth,
    required OnboardingState onboarding,
    String? path,
    List<RepositoryProvider<dynamic>>? repositories,
  }) async {
    whenListen(authBloc, const Stream<AuthState>.empty(), initialState: auth);
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: onboarding,
    );
    final appRouter = AppRouter(
      authBloc: authBloc,
      onboardingBloc: onboardingBloc,
    );
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: repositories ?? [RepositoryProvider<int>.value(value: 0)],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
            // Settings (reached by some redirects) shows the Appearance row.
            BlocProvider<ThemeModeCubit>(
              create: (_) => ThemeModeCubit(_NoThemeStore()),
            ),
          ],
          child: MaterialApp.router(routerConfig: appRouter.router),
        ),
      ),
    );
    appRouter.router.go(path ?? AppRouter.profileByIdPath('someone'));
    await tester.pump();
    await tester.pump();
    return appRouter.router.routeInformationProvider.value.uri.path;
  }

  const auth = AuthState(status: AuthStatus.authenticated, user: user);

  testWidgets('a profile just made offers the area step with location on', (
    tester,
  ) async {
    final result = await openUserRoute(
      tester,
      auth: auth,
      onboarding: const OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {'location'},
      ),
      path: AppRouter.onboardingPath,
      repositories: [
        RepositoryProvider<LocationRepository>.value(
          value: FakeLocationRepository(),
        ),
      ],
    );

    expect(result, AppRouter.onboardingAreaPath);
    expect(find.text('Where to?'), findsOneWidget);
  });

  group('leaving the account', () {
    const signedOut = AuthState(status: AuthStatus.unauthenticated);

    testWidgets('opens Welcome', (tester) async {
      expect(
        await openUserRoute(
          tester,
          auth: signedOut,
          onboarding: const OnboardingState(),
        ),
        AppRouter.welcomePath,
      );
    });

    testWidgets('to use another email opens Create account', (tester) async {
      when(() => authBloc.replacedEmail).thenReturn('ira@exmaple.com');
      when(authBloc.takeReplacedEmail).thenReturn('ira@exmaple.com');
      expect(
        await openUserRoute(
          tester,
          auth: signedOut,
          onboarding: const OnboardingState(),
        ),
        AppRouter.signUpPath,
      );
      expect(find.text('ira@exmaple.com'), findsOneWidget);
    });
  });

  testWidgets('a restart in the middle of sign-up opens the area step again', (
    tester,
  ) async {
    final result = await openUserRoute(
      tester,
      auth: auth,
      onboarding: const OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {'location'},
        areaStepPending: true,
      ),
      path: AppRouter.homePath,
      repositories: [
        RepositoryProvider<LocationRepository>.value(
          value: FakeLocationRepository(),
        ),
      ],
    );
    expect(result, AppRouter.onboardingAreaPath);
  });

  testWidgets('a remembered area step stays away with location off', (
    tester,
  ) async {
    final result = await openUserRoute(
      tester,
      auth: auth,
      onboarding: const OnboardingState(
        status: OnboardingStatus.ready,
        areaStepPending: true,
      ),
      path: AppRouter.homePath,
    );
    expect(result, AppRouter.homePath);
  });
}
