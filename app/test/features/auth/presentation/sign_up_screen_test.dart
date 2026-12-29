import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/domain/auth_failure.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/auth/presentation/auth_screen.dart';
import 'package:dzeroth/features/auth/presentation/widgets/auth_gate.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

void main() {
  setUpAll(() {
    registerFallbackValue(
      const AuthEmailSignUpRequested(email: '', password: ''),
    );
  });

  Widget wrap(AuthBloc bloc) {
    final router = GoRouter(
      initialLocation: '/sign-up',
      routes: [
        GoRoute(
          path: '/sign-in',
          builder: (_, _) => const AuthScreen(signUp: false),
        ),
        GoRoute(
          path: '/sign-up',
          builder: (_, _) => const AuthScreen(signUp: true),
        ),
      ],
    );
    addTearDown(router.dispose);
    return BlocProvider<AuthBloc>.value(
      value: bloc,
      child: MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
      ),
    );
  }

  testWidgets('keyboard signup can retry mail without recreating the account', (
    tester,
  ) async {
    final authRepository = MockAuthRepository();
    final authBloc = AuthBloc(authRepository: authRepository);
    addTearDown(authBloc.close);
    const user = AppUser(
      uid: 'uid-1',
      email: 'user@example.com',
      emailVerified: false,
      isPasswordProvider: true,
    );
    when(
      () => authRepository.signUpWithEmail(
        email: 'user@example.com',
        password: 'password1 long enough',
      ),
    ).thenAnswer((_) async {
      authBloc.add(const AuthUserChanged(user));
      return (uid: user.uid, accepted: false);
    });
    when(authRepository.sendEmailVerification).thenAnswer((_) async {});

    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: authBloc,
        child: const MaterialApp(
          home: AuthGate(child: AuthScreen(signUp: true)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), 'user@example.com');
    await tester.enterText(fields.at(1), 'password1 long enough');
    await tester.enterText(fields.at(2), 'password1 long enough');
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.textContaining('We couldn’t request'), findsOneWidget);
    await tester.ensureVisible(find.text('Resend email'));
    await tester.tap(find.text('Resend email'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Verification email requested'), findsOneWidget);
    verify(
      () => authRepository.signUpWithEmail(
        email: 'user@example.com',
        password: 'password1 long enough',
      ),
    ).called(1);
    verify(authRepository.sendEmailVerification).called(1);
  });

  group('with a real AuthBloc (behavioral)', () {
    late MockAuthRepository authRepository;
    late AuthBloc authBloc;

    setUp(() {
      authRepository = MockAuthRepository();
      authBloc = AuthBloc(authRepository: authRepository);
    });

    tearDown(() => authBloc.close());

    testWidgets('rejects mismatched passwords without calling the repository', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(authBloc));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'user@example.com');
      await tester.enterText(
        find.byType(TextField).at(1),
        'password1 long enough',
      );
      await tester.enterText(
        find.byType(TextField).at(2),
        'password2 long enough',
      );
      await tester.ensureVisible(
        find.widgetWithText(AppPillButton, 'Create account'),
      );
      await tester.tap(find.widgetWithText(AppPillButton, 'Create account'));
      await tester.pump();

      expect(find.text('Passwords do not match'), findsOneWidget);
      verifyNever(
        () => authRepository.signUpWithEmail(
          email: any(named: 'email'),
          password: any(named: 'password'),
        ),
      );
    });

    testWidgets('submits matching credentials to the repository', (
      tester,
    ) async {
      when(
        () => authRepository.signUpWithEmail(
          email: 'user@example.com',
          password: 'password1 long enough',
        ),
      ).thenAnswer((_) async => (uid: 'uid-1', accepted: true));

      await tester.pumpWidget(wrap(authBloc));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'user@example.com');
      await tester.enterText(
        find.byType(TextField).at(1),
        'password1 long enough',
      );
      await tester.enterText(
        find.byType(TextField).at(2),
        'password1 long enough',
      );
      await tester.ensureVisible(
        find.widgetWithText(AppPillButton, 'Create account'),
      );
      await tester.tap(find.widgetWithText(AppPillButton, 'Create account'));
      await tester.pumpAndSettle();

      verify(
        () => authRepository.signUpWithEmail(
          email: 'user@example.com',
          password: 'password1 long enough',
        ),
      ).called(1);
    });

    testWidgets('an existing account shows an inline note that stays, with a '
        'way to log in', (tester) async {
      when(
        () => authRepository.signUpWithEmail(
          email: 'user@example.com',
          password: 'password1 long enough',
        ),
      ).thenThrow(const AuthFailure.emailAlreadyInUse());
      // Built inside the test's fake-async zone so its events are pumped.
      final bloc = AuthBloc(authRepository: authRepository);
      addTearDown(bloc.close);

      await tester.pumpWidget(wrap(bloc));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), 'user@example.com');
      await tester.enterText(
        find.byType(TextField).at(1),
        'password1 long enough',
      );
      await tester.enterText(
        find.byType(TextField).at(2),
        'password1 long enough',
      );
      await tester.ensureVisible(
        find.widgetWithText(AppPillButton, 'Create account'),
      );
      await tester.tap(find.widgetWithText(AppPillButton, 'Create account'));
      await tester.pumpAndSettle();

      expect(
        find.text('An account with this email already exists.'),
        findsOneWidget,
      );
      final logIn = find.widgetWithText(AppPillButton, 'Sign in instead');
      await tester.ensureVisible(logIn);
      await tester.tap(logIn);
      await tester.pumpAndSettle();
      expect(find.text('Good to see you again'), findsOneWidget);
    });

    testWidgets('navigates back to sign-in', (tester) async {
      await tester.pumpWidget(wrap(authBloc));

      final signInLink = find.widgetWithText(TextButton, 'Sign in');
      await tester.ensureVisible(signInLink);
      await tester.tap(signInLink);
      await tester.pumpAndSettle();

      expect(find.text('Good to see you again'), findsOneWidget);
    });

    testWidgets('shows the 13+/privacy notice with a Privacy Policy link', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(authBloc));

      // One consent line, with the Terms and the Privacy Policy as links.
      expect(
        find.textContaining(
          "By creating an account you confirm you're 13 or older and agree to "
          'our Terms and Privacy Policy.',
          findRichText: true,
        ),
        findsOneWidget,
      );
    });
  });

  group('with a seeded AuthBloc state (presentational)', () {
    late MockAuthBloc authBloc;

    setUp(() {
      authBloc = MockAuthBloc();
    });

    testWidgets('shows a failure message from a failed sign-up', (
      tester,
    ) async {
      const failureState = AuthState(failure: AuthFailure.emailAlreadyInUse());
      whenListen(
        authBloc,
        Stream.value(failureState),
        initialState: const AuthState(),
      );
      when(() => authBloc.add(any())).thenReturn(null);

      await tester.pumpWidget(wrap(authBloc));
      await tester.pump();

      expect(
        find.text('An account with this email already exists.'),
        findsOneWidget,
      );
    });
  });
}
