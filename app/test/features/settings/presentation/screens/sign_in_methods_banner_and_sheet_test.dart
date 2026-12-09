import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/feature_flags/sign_in_methods_feature_flag.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:dzeroth/core/theme/theme_mode_cubit.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/messages/domain/e2ee/pipeline/encrypted_messaging.dart';
import 'package:dzeroth/features/messages/domain/e2ee/device/encryption_device.dart';
import 'package:dzeroth/features/messages/domain/messaging_feature_flag.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_copy.dart';
import 'package:dzeroth/features/messages/presentation/e2ee/encryption_status.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/settings/presentation/encryption_settings_screen.dart';
import 'package:dzeroth/features/settings/presentation/settings_screen.dart';
import 'package:dzeroth/features/settings/presentation/widgets/post_removal_sign_in_methods_sheet.dart';
import 'package:dzeroth/features/settings/presentation/widgets/sign_in_methods_review_banner.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import '../../../../support/fakes/fake_encrypted_messaging.dart';
import '../../../../support/fakes/fake_encryption_device.dart';

class _MemoryThemeStore implements ThemeModeStore {
  @override
  Future<String?> read() async => null;

  @override
  Future<void> write(String value) async {}
}

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockAuthRepository extends Mock implements AuthRepository {}

const _user = AppUser(
  uid: 'u1',
  email: 'owner@example.com',
  emailVerified: true,
  isPasswordProvider: true,
);

void main() {
  setUpAll(() {
    Future<String?> noPassword() async => null;
    registerFallbackValue(noPassword);
    registerFallbackValue(SignInProbe.unknown);
  });

  group('Settings sign_in_methods_need_review banner', () {
    late _MockAuthBloc authBloc;
    late _MockOnboardingBloc onboardingBloc;

    setUp(() {
      authBloc = _MockAuthBloc();
      onboardingBloc = _MockOnboardingBloc();
      whenListen(
        authBloc,
        const Stream<AuthState>.empty(),
        initialState: const AuthState(
          status: AuthStatus.authenticated,
          user: _user,
        ),
      );
    });

    Future<void> pumpSettings(
      WidgetTester tester, {
      required bool flagOn,
      required bool needReview,
      GoRouter? router,
    }) async {
      whenListen(
        onboardingBloc,
        const Stream<OnboardingState>.empty(),
        initialState: OnboardingState(
          status: OnboardingStatus.ready,
          enabledFeatures: {if (flagOn) kFeatureSignInMethods},
          signInMethodsNeedReview: needReview,
        ),
      );
      final app = router != null
          ? MaterialApp.router(routerConfig: router)
          : const MaterialApp(home: SettingsScreen());
      await tester.pumpWidget(
        MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<ThemeModeCubit>(
              create: (_) => ThemeModeCubit(_MemoryThemeStore()),
            ),
            BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
          ],
          child: app,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'shows banner when sign_in_methods is on and signInMethodsNeedReview is '
      'true, and navigates to /settings/sign-in-methods',
      (tester) async {
        final router = GoRouter(
          initialLocation: AppRouter.settingsPath,
          routes: [
            GoRoute(
              path: AppRouter.settingsPath,
              builder: (context, state) => const SettingsScreen(),
            ),
            GoRoute(
              path: AppRouter.signInMethodsPath,
              builder: (context, state) =>
                  const Scaffold(body: Text('sign-in-methods-dest')),
            ),
          ],
        );

        await pumpSettings(
          tester,
          flagOn: true,
          needReview: true,
          router: router,
        );

        expect(find.byType(SignInMethodsReviewBanner), findsOneWidget);
        expect(find.text('Review your sign-in methods'), findsWidgets);

        await tester.tap(find.text('Review sign-in methods'));
        await tester.pumpAndSettle();

        expect(find.text('sign-in-methods-dest'), findsOneWidget);
      },
    );

    testWidgets('hides banner when sign_in_methods is off', (tester) async {
      await pumpSettings(tester, flagOn: false, needReview: true);
      expect(find.byType(SignInMethodsReviewBanner), findsNothing);
    });

    testWidgets('hides banner when signInMethodsNeedReview is false', (
      tester,
    ) async {
      await pumpSettings(tester, flagOn: true, needReview: false);
      expect(find.byType(SignInMethodsReviewBanner), findsNothing);
    });
  });

  group('Post-removal sign-in methods sheet', () {
    late FakeEncryptionDevice device;
    late FakeEncryptedMessaging port;
    late _MockAuthRepository authRepo;
    late _MockOnboardingBloc onboardingBloc;

    final now = DateTime.now().toUtc();
    final mine = OwnDevice(
      ref: 'ref-mine',
      thisDevice: true,
      inDirectory: true,
      addedAt: now.subtract(const Duration(days: 10)),
    );
    final other = OwnDevice(
      ref: 'ref-other',
      thisDevice: false,
      inDirectory: true,
      addedAt: now.subtract(const Duration(days: 2)),
    );

    setUp(() {
      device = FakeEncryptionDevice();
      port = FakeEncryptedMessaging()
        ..setOwnDevices(OwnDeviceList(devices: [mine, other]));
      authRepo = _MockAuthRepository();
      onboardingBloc = _MockOnboardingBloc();
      when(() => authRepo.currentUser).thenReturn(_user);
      when(() => authRepo.reauthUsesPassword).thenReturn(true);
      when(() => authRepo.linkedSignInProviders).thenReturn(const ['password']);
      when(
        () => authRepo.reauthenticate(
          promptPassword: any(named: 'promptPassword'),
        ),
      ).thenAnswer((_) async => const ReauthResult());
      when(
        () => authRepo.checkOwnRemoval(any()),
      ).thenAnswer((_) async => SignInProbe.alive);
    });

    Future<void> pumpDevices(
      WidgetTester tester, {
      required bool signInMethodsOn,
    }) async {
      whenListen(
        onboardingBloc,
        const Stream<OnboardingState>.empty(),
        initialState: OnboardingState(
          status: OnboardingStatus.ready,
          enabledFeatures: {
            kFeatureE2eeDm,
            if (signInMethodsOn) kFeatureSignInMethods,
          },
        ),
      );
      final router = GoRouter(
        initialLocation: AppRouter.encryptionSettingsPath,
        routes: [
          GoRoute(
            path: AppRouter.encryptionSettingsPath,
            builder: (context, state) => const EncryptionSettingsScreen(),
          ),
          GoRoute(
            path: AppRouter.signInMethodsPath,
            builder: (context, state) =>
                const Scaffold(body: Text('sign-in-methods-dest')),
          ),
        ],
      );
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<EncryptionDevice>.value(value: device),
            RepositoryProvider<EncryptedMessaging>.value(value: port),
            RepositoryProvider<AuthRepository>.value(value: authRepo),
          ],
          child: MultiBlocProvider(
            providers: [
              BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
              BlocProvider<EncryptionStatusCubit>(
                create: (_) => EncryptionStatusCubit(
                  device: device,
                  messaging: port,
                  flagOn: () => true,
                ),
              ),
            ],
            child: MaterialApp.router(routerConfig: router),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'shows post-removal sheet after REMOTE removal when sign_in_methods is '
      'enabled and links to Settings > Sign-in methods',
      (tester) async {
        await pumpDevices(tester, signInMethodsOn: true);

        await tester.tap(find.text(kDeviceRemoveAction));
        await tester.pumpAndSettle();

        // Confirm removal in alert dialog.
        final dialogRemove = find.descendant(
          of: find.byType(Dialog),
          matching: find.text(kDeviceRemoveAction),
        );
        await tester.tap(dialogRemove);
        await tester.pumpAndSettle();

        expect(find.text(kPostRemovalSignInMethodsTitle), findsOneWidget);
        expect(find.text(kPostRemovalSignInMethodsBody), findsOneWidget);

        await tester.tap(find.text(kPostRemovalSignInMethodsAction));
        await tester.pumpAndSettle();

        expect(find.text('sign-in-methods-dest'), findsOneWidget);
      },
    );

    testWidgets(
      'does not show post-removal sheet when sign_in_methods is off',
      (tester) async {
        await pumpDevices(tester, signInMethodsOn: false);

        await tester.tap(find.text(kDeviceRemoveAction));
        await tester.pumpAndSettle();

        final dialogRemove = find.descendant(
          of: find.byType(Dialog),
          matching: find.text(kDeviceRemoveAction),
        );
        await tester.tap(dialogRemove);
        await tester.pumpAndSettle();

        expect(find.text(kPostRemovalSignInMethodsTitle), findsNothing);
      },
    );
  });
}
