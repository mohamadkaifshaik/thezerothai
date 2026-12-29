import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/feature_flags/device_sign_out_feature_flag.dart';
import 'package:dzeroth/core/feature_flags/sign_in_methods_feature_flag.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/account/data/account_repository.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/domain/auth_failure.dart';
import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/settings/presentation/sign_in_methods_screen.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'package:dzeroth/shared/format/calendar_day.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:dzeroth/shared/widgets/primitives/layout/settings_group.dart';

class _MockIdentityRepository extends Mock implements IdentityRepository {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockAccountRepository extends Mock implements AccountRepository {}

class _MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

identity.SignInMethod _method({
  required String providerId,
  String email = '',
  required identity.SignInMethodState state,
  bool current = false,
  required String methodRef,
}) => identity.SignInMethod(
  providerId: providerId,
  email: email,
  state: state,
  current: current,
  methodRef: methodRef,
);

void main() {
  late _MockIdentityRepository identityRepo;
  late _MockAuthRepository authRepo;
  late _MockAccountRepository accounts;
  late _MockOnboardingBloc onboardingBloc;
  AppException? refusal;

  setUpAll(() {
    registerFallbackValue(
      const OnboardingSignInMethodsNeedReviewChanged(false),
    );
  });

  setUp(() {
    identityRepo = _MockIdentityRepository();
    authRepo = _MockAuthRepository();
    accounts = _MockAccountRepository();
    onboardingBloc = _MockOnboardingBloc();
    refusal = null;
    when(() => authRepo.currentUser).thenReturn(
      const AppUser(
        uid: 'uid-1',
        email: 'owner@example.com',
        emailVerified: true,
        isPasswordProvider: true,
      ),
    );
    when(accounts.listSessions).thenAnswer((_) async => const []);
    when(() => onboardingBloc.add(any())).thenReturn(null);
    when(() => authRepo.reauthUsesPassword).thenReturn(false);
    when(() => authRepo.linkedSignInProviders).thenReturn(const ['password']);
  });

  Future<void> pumpScreen(
    WidgetTester tester, {
    bool flagOn = true,
    bool deviceSignOut = false,
  }) async {
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        status: OnboardingStatus.ready,
        enabledFeatures: {
          if (flagOn) kFeatureSignInMethods,
          if (deviceSignOut) kFeatureDeviceSignOut,
        },
      ),
    );
    await tester.pumpWidget(
      MultiRepositoryProvider(
        providers: [
          RepositoryProvider<IdentityRepository>.value(value: identityRepo),
          RepositoryProvider<AuthRepository>.value(value: authRepo),
          RepositoryProvider<AccountRepository>.value(value: accounts),
        ],
        child: BlocProvider<OnboardingBloc>.value(
          value: onboardingBloc,
          child: const MaterialApp(home: SignInMethodsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('flag off shows unavailable message and makes no RPC call', (
    tester,
  ) async {
    await pumpScreen(tester, flagOn: false);

    expect(find.text("Sign-in methods aren't available"), findsOneWidget);
    verifyNever(() => identityRepo.listSignInMethods());
  });

  testWidgets(
    'lists Google, Apple, and Email and password with full emails, status, and '
    'current session indicator',
    (tester) async {
      when(() => identityRepo.listSignInMethods()).thenAnswer(
        (_) async => [
          _method(
            providerId: 'password',
            email: 'owner@example.com',
            state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED,
            current: true,
            methodRef: 'password',
          ),
          _method(
            providerId: 'google.com',
            email: 'owner.google@gmail.com',
            state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_UNCONFIRMED,
            current: false,
            methodRef: 'google.com:abcdef1234567890',
          ),
          _method(
            providerId: 'apple.com',
            email: 'relay@privaterelay.appleid.com',
            state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED,
            current: false,
            methodRef: 'apple.com:1234567890abcdef',
          ),
        ],
      );

      await pumpScreen(tester);

      expect(find.text('Email and password'), findsOneWidget);
      expect(find.text('owner@example.com'), findsOneWidget);
      expect(find.text('Google'), findsOneWidget);
      expect(find.text('owner.google@gmail.com'), findsOneWidget);
      expect(find.text('Apple'), findsOneWidget);
      expect(find.text('relay@privaterelay.appleid.com'), findsOneWidget);

      expect(find.text('Confirmed'), findsNWidgets(2));
      expect(find.text('This tablet'), findsOneWidget);
      expect(find.text('Active now'), findsOneWidget);

      // Confirm only on the 1 unconfirmed method.
      expect(find.widgetWithText(AppPillButton, 'Confirm'), findsOneWidget);
      // Remove only on the 2 methods this session did not sign in with.
      expect(find.byTooltip('Google options'), findsOneWidget);
      expect(find.byTooltip('Apple options'), findsOneWidget);
      expect(find.byTooltip('Email and password options'), findsNothing);
    },
  );

  testWidgets('single method hides Remove button (last-method guard)', (
    tester,
  ) async {
    when(() => identityRepo.listSignInMethods()).thenAnswer(
      (_) async => [
        _method(
          providerId: 'google.com',
          email: 'solo@gmail.com',
          state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED,
          current: true,
          methodRef: 'google.com:1111222233334444',
        ),
      ],
    );

    await pumpScreen(tester);

    expect(find.text('Google'), findsOneWidget);
    expect(find.text('solo@gmail.com'), findsOneWidget);
    expect(find.text('This tablet'), findsOneWidget);
    expect(find.byTooltip('Google options'), findsNothing);
    expect(find.widgetWithText(AppPillButton, 'Confirm'), findsNothing);
  });

  testWidgets(
    'confirming an unconfirmed method re-auths on REAUTH_REQUIRED and retries '
    'with the same idempotency key',
    (tester) async {
      final initial = [
        _method(
          providerId: 'password',
          email: 'owner@example.com',
          state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED,
          current: true,
          methodRef: 'password',
        ),
        _method(
          providerId: 'google.com',
          email: 'owner@gmail.com',
          state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_UNCONFIRMED,
          current: false,
          methodRef: 'google.com:aaaa1111bbbb2222',
        ),
      ];
      final afterConfirm = [
        initial[0],
        _method(
          providerId: 'google.com',
          email: 'owner@gmail.com',
          state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED,
          current: false,
          methodRef: 'google.com:aaaa1111bbbb2222',
        ),
      ];

      when(() => identityRepo.listSignInMethods())
          .thenAnswer((_) async => initial);

      final seenKeys = <String>[];
      var attempts = 0;
      when(
        () => identityRepo.confirmSignInMethods(
          idempotencyKey: any(named: 'idempotencyKey'),
          methodRefs: any(named: 'methodRefs'),
        ),
      ).thenAnswer((invocation) async {
        seenKeys.add(invocation.namedArguments[#idempotencyKey] as String);
        attempts++;
        if (attempts == 1) {
          throw const ReauthRequiredException('Reauth required');
        }
        return afterConfirm;
      });

      when(
        () => authRepo.reauthenticateWithProvider(
          'password',
          promptPassword: any(named: 'promptPassword'),
        ),
      ).thenAnswer((_) async => const ReauthResult());

      await pumpScreen(tester);

      await tester.tap(find.widgetWithText(AppPillButton, 'Confirm'));
      await tester.pumpAndSettle();

      expect(attempts, 2);
      expect(seenKeys, hasLength(2));
      expect(seenKeys[0], seenKeys[1]);
      expect(find.widgetWithText(AppPillButton, 'Confirm'), findsNothing);
      expect(find.text('Confirmed'), findsNWidgets(2));
      expect(find.text('Sign-in method confirmed.'), findsOneWidget);
      verify(
        () => authRepo.reauthenticateWithProvider(
          'password',
          promptPassword: any(named: 'promptPassword'),
        ),
      ).called(1);
    },
  );

  /// Removes Apple from an account that signed in here with a password; the
  /// server ended every other session.
  Future<void> removeApple(WidgetTester tester) async {
    final initial = [
      _method(
        providerId: 'password',
        email: 'owner@example.com',
        state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED,
        current: true,
        methodRef: 'password',
      ),
      _method(
        providerId: 'apple.com',
        email: 'thief@privaterelay.appleid.com',
        state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_UNCONFIRMED,
        current: false,
        methodRef: 'apple.com:deadbeef12345678',
      ),
    ];

    when(() => identityRepo.listSignInMethods())
        .thenAnswer((_) async => initial);
    when(
      () => identityRepo.removeSignInMethod(
        idempotencyKey: any(named: 'idempotencyKey'),
        methodRef: 'apple.com:deadbeef12345678',
      ),
    ).thenAnswer((_) async {
      if (refusal case final error?) throw error;
      return identity.RemoveSignInMethodResponse(
        methods: [initial[0]],
        otherSessionsEnded: true,
      );
    });

    await pumpScreen(tester);

    await tester.tap(find.byTooltip('Apple options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();

    expect(find.text('Remove Apple?'), findsOneWidget);
    expect(find.text(kSignInMethodRemoveMessage), findsOneWidget);

    // Confirm removal in alert dialog.
    final dialogRemove = find.descendant(
      of: find.byType(Dialog),
      matching: find.text('Remove'),
    );
    await tester.tap(dialogRemove);
    await tester.pumpAndSettle();
  }

  testWidgets('a removal that leaves this device signed in says the others '
      'were signed out', (tester) async {
    when(() => authRepo.checkOwnRemoval('uid-1'))
        .thenAnswer((_) async => SignInProbe.alive);
    await removeApple(tester);

    expect(find.text('Apple'), findsNothing);
    expect(find.text('thief@privaterelay.appleid.com'), findsNothing);
    expect(
      find.text('Sign-in method removed. Your other devices were signed out.'),
      findsOneWidget,
    );
    verifyNever(
      () => authRepo.reportRemovalSignedOutAll(
        any(),
        probed: any(named: 'probed'),
      ),
    );
  });

  testWidgets('a removal that ended this sign-in too says so, then signs out '
      'once', (tester) async {
    when(() => authRepo.checkOwnRemoval('uid-1'))
        .thenAnswer((_) async => SignInProbe.dead);
    await removeApple(tester);

    expect(find.text('All your devices were signed out'), findsOneWidget);
    expect(
      find.textContaining('This device was signed out too'),
      findsOneWidget,
    );
    await tester.tap(find.text('Sign in again'));
    await tester.pumpAndSettle();
    verify(
      () =>
          authRepo.reportRemovalSignedOutAll('uid-1', probed: SignInProbe.dead),
    ).called(1);
  });

  testWidgets('a removal the server refuses says why', (tester) async {
    refusal = const StateConflictException('current_method');
    await removeApple(tester);
    expect(
      find.text("You can't remove the method you signed in with here."),
      findsOneWidget,
    );
  });

  testWidgets(
    'change password asks for the current password, then the new one twice',
    (tester) async {
      when(() => identityRepo.listSignInMethods()).thenAnswer(
        (_) async => [
          _method(
            providerId: 'password',
            email: 'owner@example.com',
            state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED,
            current: true,
            methodRef: 'password',
          ),
        ],
      );
      when(
        () => authRepo.reauthenticateWithProvider(
          'password',
          promptPassword: any(named: 'promptPassword'),
        ),
      ).thenAnswer((_) async => const ReauthResult());
      when(() => authRepo.updatePassword(any())).thenAnswer((_) async {});

      await pumpScreen(tester);
      await tester.tap(find.widgetWithText(SettingsRow, 'Change password'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('field-New password')),
        'short',
      );
      await tester.enterText(
        find.byKey(const ValueKey('field-Repeat new password')),
        'short',
      );
      await tester.tap(find.widgetWithText(AppPillButton, 'Change'));
      await tester.pumpAndSettle();
      expect(find.text('Use at least 15 characters.'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('field-New password')),
        'correct horse battery',
      );
      await tester.enterText(
        find.byKey(const ValueKey('field-Repeat new password')),
        'correct house battery',
      );
      await tester.tap(find.widgetWithText(AppPillButton, 'Change'));
      await tester.pumpAndSettle();
      expect(find.text("The passwords don't match."), findsOneWidget);
      verifyNever(() => authRepo.updatePassword(any()));

      await tester.enterText(
        find.byKey(const ValueKey('field-Repeat new password')),
        'correct horse battery',
      );
      await tester.tap(find.widgetWithText(AppPillButton, 'Change'));
      await tester.pumpAndSettle();

      verify(
        () => authRepo.reauthenticateWithProvider(
          'password',
          promptPassword: any(named: 'promptPassword'),
        ),
      ).called(1);
      verify(() => authRepo.updatePassword('correct horse battery')).called(1);
      expect(find.text(kPasswordChangedMessage), findsOneWidget);
    },
  );

  testWidgets('a password change under way cannot be started again', (
    tester,
  ) async {
    when(() => identityRepo.listSignInMethods()).thenAnswer(
      (_) async => [
        _method(
          providerId: 'password',
          email: 'owner@example.com',
          state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED,
          current: true,
          methodRef: 'password',
        ),
      ],
    );
    when(
      () => authRepo.reauthenticateWithProvider(
        'password',
        promptPassword: any(named: 'promptPassword'),
      ),
    ).thenAnswer((_) async => const ReauthResult());
    final answer = Completer<void>();
    when(() => authRepo.updatePassword(any())).thenAnswer((_) => answer.future);
    final row = find.widgetWithText(SettingsRow, 'Change password');

    await pumpScreen(tester);
    await tester.tap(row);
    await tester.pumpAndSettle();
    for (final field in ['New password', 'Repeat new password']) {
      await tester.enterText(
        find.byKey(ValueKey('field-$field')),
        'correct horse battery',
      );
    }
    await tester.tap(find.widgetWithText(AppPillButton, 'Change'));
    await tester.pumpAndSettle();
    expect(tester.widget<SettingsRow>(row).onTap, isNull);
    answer.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<SettingsRow>(row).onTap, isNotNull);
    expect(find.text(kPasswordChangedMessage), findsOneWidget);
  });

  testWidgets('a weak password refused by Firebase shows its message', (
    tester,
  ) async {
    when(() => identityRepo.listSignInMethods()).thenAnswer(
      (_) async => [
        _method(
          providerId: 'password',
          email: 'owner@example.com',
          state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED,
          current: true,
          methodRef: 'password',
        ),
      ],
    );
    when(
      () => authRepo.reauthenticateWithProvider(
        'password',
        promptPassword: any(named: 'promptPassword'),
      ),
    ).thenAnswer((_) async => const ReauthResult());
    when(() => authRepo.updatePassword(any()))
        .thenThrow(const AuthFailure.weakPassword());

    await pumpScreen(tester);
    await tester.tap(find.widgetWithText(SettingsRow, 'Change password'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('field-New password')),
      'password1 long enough',
    );
    await tester.enterText(
      find.byKey(const ValueKey('field-Repeat new password')),
      'password1 long enough',
    );
    await tester.tap(find.widgetWithText(AppPillButton, 'Change'));
    await tester.pumpAndSettle();

    expect(
      find.text('Choose a stronger password (at least 15 characters).'),
      findsOneWidget,
    );
  });

  testWidgets('no change password on an unconfirmed or a non-password method', (
    tester,
  ) async {
    when(() => identityRepo.listSignInMethods()).thenAnswer(
      (_) async => [
        _method(
          providerId: 'password',
          email: 'owner@example.com',
          state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_UNCONFIRMED,
          current: false,
          methodRef: 'password',
        ),
        _method(
          providerId: 'google.com',
          email: 'owner@gmail.com',
          state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED,
          current: true,
          methodRef: 'google.com:abcdef1234567890',
        ),
      ],
    );

    await pumpScreen(tester);

    expect(find.text('Change password'), findsNothing);
  });

  group('Sign out everywhere else', () {
    const reason =
        identity.EndSessionsReason.END_SESSIONS_REASON_USER_REQUESTED;

    setUp(() {
      when(() => identityRepo.listSignInMethods()).thenAnswer(
        (_) async => [
          _method(
            providerId: 'google.com',
            email: 'solo@gmail.com',
            state: identity.SignInMethodState.SIGN_IN_METHOD_STATE_CONFIRMED,
            current: true,
            methodRef: 'google.com:1111222233334444',
          ),
        ],
      );
    });

    Future<void> ask(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Sign-in options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(kSignOutElsewhereTitle));
      await tester.pumpAndSettle();
      expect(find.text(kSignOutElsewhereMessage), findsOneWidget);
    }

    testWidgets('not offered while device_sign_out is off', (tester) async {
      await pumpScreen(tester);
      expect(find.byTooltip('Sign-in options'), findsNothing);
      expect(find.text('This tablet'), findsOneWidget);
      verifyNever(accounts.listSessions);
    });

    testWidgets('asks first; Cancel sends nothing', (tester) async {
      await pumpScreen(tester, deviceSignOut: true);
      await ask(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      verifyNever(() => accounts.endOtherSessions(reason: reason));
    });

    testWidgets('signs in again when the server wants it, then says so', (
      tester,
    ) async {
      var calls = 0;
      when(() => accounts.endOtherSessions(reason: reason))
          .thenAnswer((_) async {
            if (calls++ == 0) throw const ReauthRequiredException('again');
          });
      when(
        () => authRepo.reauthenticateWithProvider(
          'google.com',
          promptPassword: any(named: 'promptPassword'),
        ),
      ).thenAnswer((_) async => const ReauthResult());

      await pumpScreen(tester, deviceSignOut: true);
      await ask(tester);
      await tester.tap(find.widgetWithText(AppPillButton, 'Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(AppPillButton, 'Continue'));
      await tester.pumpAndSettle();

      expect(calls, 2);
      expect(find.text(kSignedOutElsewhere), findsOneWidget);
    });

    testWidgets('a failure says so and the row can be tapped again', (
      tester,
    ) async {
      when(() => accounts.endOtherSessions(reason: reason))
          .thenThrow(const NetworkException('offline'));
      await pumpScreen(tester, deviceSignOut: true);
      await ask(tester);
      await tester.tap(find.widgetWithText(AppPillButton, 'Sign out'));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text(kSignedOutElsewhere), findsNothing);
      await ask(tester);
    });

    testWidgets('lists the devices; one is signed out on its own', (
      tester,
    ) async {
      final now = DateTime.now().toUtc();
      identity.AccountSession session(
        String id,
        identity.SessionPlatform platform, {
        int daysAgo = 0,
        bool current = false,
      }) => identity.AccountSession(
        id: id,
        platform: platform,
        current: current,
        signedInAt: Timestamp.fromDateTime(now),
        lastSeenAt: Timestamp.fromDateTime(
          now.subtract(Duration(days: daysAgo)),
        ),
      );
      when(accounts.listSessions).thenAnswer(
        (_) async => [
          session(
            '1',
            identity.SessionPlatform.SESSION_PLATFORM_ANDROID,
            current: true,
          ),
          session(
            '2',
            identity.SessionPlatform.SESSION_PLATFORM_WEB,
            daysAgo: 1,
          ),
          session('3', identity.SessionPlatform.SESSION_PLATFORM_IOS),
        ],
      );
      when(() => accounts.endSession('2')).thenAnswer((_) async {});

      await pumpScreen(tester, deviceSignOut: true);
      expect(find.text('This tablet'), findsOneWidget);
      expect(find.text('Active now'), findsOneWidget);
      expect(find.text('iPhone or iPad'), findsOneWidget);
      expect(
        find.text('Signed in ${formatDayNear(now, now)}, active yesterday'),
        findsOneWidget,
      );

      await tester.tap(find.widgetWithText(AppPillButton, 'Sign out').first);
      await tester.pumpAndSettle();
      expect(find.text(kSignOutSessionTitle), findsOneWidget);
      await tester.tap(find.widgetWithText(AppPillButton, 'Sign out').last);
      await tester.pumpAndSettle();

      verify(() => accounts.endSession('2')).called(1);
      expect(find.text('Web browser'), findsNothing);
      expect(find.text('iPhone or iPad'), findsOneWidget);
      expect(find.text(kSignedOutSession), findsOneWidget);
    });
  });
}
