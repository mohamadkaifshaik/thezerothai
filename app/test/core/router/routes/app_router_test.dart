import 'package:bloc_test/bloc_test.dart';
import 'package:drift/native.dart';
import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/posts/data/drafts_repository.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/account/data/account_repository.dart';
import 'package:dzeroth/features/account/domain/account_feature_flag.dart';
import 'package:dzeroth/features/account/presentation/data_export_screen.dart';
import 'package:dzeroth/features/account/presentation/delete_account_screen.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/notifications/data/push_opt_in_store.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/profile/domain/profile_edit_feature_flag.dart';
import 'package:dzeroth/features/profile/presentation/change_handle_screen.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../support/fakes/fake_push_opt_in_store.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockAccountRepository extends Mock implements AccountRepository {}

class MockAuthRepository extends Mock implements AuthRepository {}

/// An auth repository the delete screen can open with (it reads which
/// re-auth applies when it starts).
MockAuthRepository deleteScreenAuth() {
  final auth = MockAuthRepository();
  when(() => auth.reauthUsesPassword).thenReturn(false);
  when(() => auth.linkedSignInProviders).thenReturn(const ['google.com']);
  return auth;
}

class MockIdentityRepository extends Mock implements IdentityRepository {}

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _NoThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

void main() {
  test('composer paths (never torn down by a public_ids flip)', () {
    for (final path in [
      '/compose',
      '/compose/reply/123',
      '/compose/articles',
      '/compose/articles/edit/abc/focus',
    ]) {
      expect(AppRouter.isComposerPath(path), isTrue, reason: path);
    }
    for (final path in ['/home', '/composer', '/u/abc', '/articles/abc']) {
      expect(AppRouter.isComposerPath(path), isFalse, reason: path);
    }
  });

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

  testWidgets('/u/:userId redirects a signed-out visitor to welcome', (
    tester,
  ) async {
    final path = await openUserRoute(
      tester,
      auth: const AuthState(status: AuthStatus.unauthenticated),
      onboarding: const OnboardingState(),
    );

    expect(path, AppRouter.welcomePath);
  });

  testWidgets('/u/:userId redirects a user without a profile to onboarding', (
    tester,
  ) async {
    final path = await openUserRoute(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: const OnboardingState(
        status: OnboardingStatus.profileRequired,
      ),
    );

    expect(path, AppRouter.onboardingPath);
  });

  testWidgets('/settings/delete-account redirects to settings with the flag '
      'off', (tester) async {
    final path = await openUserRoute(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: const OnboardingState(status: OnboardingStatus.ready),
      path: AppRouter.deleteAccountPath,
    );

    expect(path, AppRouter.settingsPath);
  });

  testWidgets('/settings/delete-account stays with the flag on', (
    tester,
  ) async {
    final path = await openUserRoute(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: const OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {'account_lifecycle'},
      ),
      path: AppRouter.deleteAccountPath,
      repositories: [
        RepositoryProvider<AccountRepository>.value(
          value: MockAccountRepository(),
        ),
        RepositoryProvider<AuthRepository>.value(value: deleteScreenAuth()),
        RepositoryProvider<PushOptInStore>.value(value: FakePushOptInStore()),
        RepositoryProvider<DraftsRepository>.value(
          value: DraftsRepository(
            AppDatabase.forTesting(NativeDatabase.memory()),
          ),
        ),
        RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
      ],
    );

    expect(path, AppRouter.deleteAccountPath);
    expect(find.byType(DeleteAccountScreen), findsOneWidget);
  });

  testWidgets('/settings/delete-account stays with account_delete alone (the '
      'lifecycle flag off)', (tester) async {
    final path = await openUserRoute(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: const OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {kFeatureAccountDelete},
      ),
      path: AppRouter.deleteAccountPath,
      repositories: [
        RepositoryProvider<AccountRepository>.value(
          value: MockAccountRepository(),
        ),
        RepositoryProvider<AuthRepository>.value(value: deleteScreenAuth()),
        RepositoryProvider<PushOptInStore>.value(value: FakePushOptInStore()),
        RepositoryProvider<DraftsRepository>.value(
          value: DraftsRepository(
            AppDatabase.forTesting(NativeDatabase.memory()),
          ),
        ),
        RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
      ],
    );

    expect(path, AppRouter.deleteAccountPath);
    expect(find.byType(DeleteAccountScreen), findsOneWidget);
  });

  testWidgets('/settings/export still redirects with account_delete alone', (
    tester,
  ) async {
    final path = await openUserRoute(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: const OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {kFeatureAccountDelete},
      ),
      path: AppRouter.exportDataPath,
    );

    expect(path, AppRouter.settingsPath);
  });

  testWidgets('signed-out users go from /settings/delete-account and /home to '
      'welcome', (tester) async {
    for (final target in const [AppRouter.deleteAccountPath, '/home']) {
      final path = await openUserRoute(
        tester,
        auth: const AuthState(status: AuthStatus.unauthenticated),
        onboarding: const OnboardingState(),
        path: target,
      );
      expect(path, AppRouter.welcomePath, reason: target);
    }
  });

  testWidgets('the deleted page renders while auth is still unknown', (
    tester,
  ) async {
    final path = await openUserRoute(
      tester,
      auth: const AuthState(),
      onboarding: const OnboardingState(),
      path: AppRouter.accountDeletedPath,
    );

    expect(path, AppRouter.accountDeletedPath);
    expect(find.text('Your account is being deleted'), findsOneWidget);
  });

  testWidgets('/settings/export also redirects with the flag off', (
    tester,
  ) async {
    final path = await openUserRoute(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: const OnboardingState(status: OnboardingStatus.ready),
      path: AppRouter.exportDataPath,
    );

    expect(path, AppRouter.settingsPath);
  });

  testWidgets('the deleted page is reachable signed out', (tester) async {
    final path = await openUserRoute(
      tester,
      auth: const AuthState(status: AuthStatus.unauthenticated),
      onboarding: const OnboardingState(),
      path: AppRouter.accountDeletedPath,
    );

    expect(path, AppRouter.accountDeletedPath);
  });

  test('postPath builds the /post/:id deep link', () {
    expect(AppRouter.postPath('123'), '/post/123');
    expect(AppRouter.postPath('a/b'), '/post/a%2Fb');
  });

  testWidgets('/settings/export is reachable when the flag is on', (
    tester,
  ) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    final path = await openUserRoute(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: const OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {kFeatureAccountLifecycle},
      ),
      path: AppRouter.exportDataPath,
      repositories: [
        RepositoryProvider<AccountRepository>.value(
          value: MockAccountRepository(),
        ),
        RepositoryProvider<AuthRepository>.value(value: MockAuthRepository()),
        RepositoryProvider<AppDatabase>.value(value: db),
        RepositoryProvider<DraftsRepository>.value(value: DraftsRepository(db)),
        RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
      ],
    );

    expect(path, AppRouter.exportDataPath);
    expect(find.byType(DataExportScreen), findsOneWidget);
  });

  testWidgets('/settings/profile and /settings/handle redirect to settings '
      'with the profile_snapshot flag off', (tester) async {
    for (final target in const [
      AppRouter.editProfilePath,
      AppRouter.changeHandlePath,
    ]) {
      final path = await openUserRoute(
        tester,
        auth: const AuthState(status: AuthStatus.authenticated, user: user),
        onboarding: const OnboardingState(status: OnboardingStatus.ready),
        path: target,
      );
      expect(path, AppRouter.settingsPath, reason: target);
    }
  });

  testWidgets('/settings/handle is reachable with the profile_snapshot flag '
      'on', (tester) async {
    final path = await openUserRoute(
      tester,
      auth: const AuthState(status: AuthStatus.authenticated, user: user),
      onboarding: OnboardingState(
        status: OnboardingStatus.ready,
        profile: identity.Profile(userId: 'uid-1', handle: 'me'),
        enabledFeatures: const {kFeatureProfileSnapshot},
      ),
      path: AppRouter.changeHandlePath,
      repositories: [
        RepositoryProvider<IdentityRepository>.value(
          value: MockIdentityRepository(),
        ),
        RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
      ],
    );

    expect(path, AppRouter.changeHandlePath);
    expect(find.byType(ChangeHandleScreen), findsOneWidget);
  });

  testWidgets('/post/:id redirects a signed-out visitor to welcome', (
    tester,
  ) async {
    final path = await openUserRoute(
      tester,
      auth: const AuthState(status: AuthStatus.unauthenticated),
      onboarding: const OnboardingState(),
      path: AppRouter.postPath('123'),
    );

    expect(path, AppRouter.welcomePath);
  });
}
