import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/auth_failure.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/auth/presentation/sign_in_screen.dart';
import 'package:dzeroth/features/auth/presentation/sign_up_screen.dart';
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
        GoRoute(path: '/sign-in', builder: (_, _) => const SignInScreen()),
        GoRoute(path: '/sign-up', builder: (_, _) => const SignUpScreen()),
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

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'user@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'password1');
      await tester.enterText(find.byType(TextFormField).at(2), 'password2');
      await tester.ensureVisible(find.widgetWithText(AppPillButton, 'Sign up'));
      await tester.tap(find.widgetWithText(AppPillButton, 'Sign up'));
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
          password: 'password1',
        ),
      ).thenAnswer((_) async {});

      await tester.pumpWidget(wrap(authBloc));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byType(TextFormField).at(0),
        'user@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'password1');
      await tester.enterText(find.byType(TextFormField).at(2), 'password1');
      await tester.ensureVisible(find.widgetWithText(AppPillButton, 'Sign up'));
      await tester.tap(find.widgetWithText(AppPillButton, 'Sign up'));
      await tester.pumpAndSettle();

      verify(
        () => authRepository.signUpWithEmail(
          email: 'user@example.com',
          password: 'password1',
        ),
      ).called(1);
    });

    testWidgets('an existing account shows an inline note that stays, with a '
        'way to log in', (tester) async {
      when(
        () => authRepository.signUpWithEmail(
          email: 'user@example.com',
          password: 'password1',
        ),
      ).thenThrow(const AuthFailure.emailAlreadyInUse());
      // Built inside the test's fake-async zone so its events are pumped.
      final bloc = AuthBloc(authRepository: authRepository);
      addTearDown(bloc.close);

      await tester.pumpWidget(wrap(bloc));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'user@example.com',
      );
      await tester.enterText(find.byType(TextFormField).at(1), 'password1');
      await tester.enterText(find.byType(TextFormField).at(2), 'password1');
      await tester.ensureVisible(find.widgetWithText(AppPillButton, 'Sign up'));
      await tester.tap(find.widgetWithText(AppPillButton, 'Sign up'));
      await tester.pumpAndSettle();

      expect(
        find.text('An account with this email already exists.'),
        findsOneWidget,
      );
      final logIn = find.widgetWithText(TextButton, 'Log in instead');
      await tester.ensureVisible(logIn);
      await tester.tap(logIn);
      await tester.pumpAndSettle();
      expect(find.text('Good to see you.'), findsOneWidget);
    });

    testWidgets('navigates back to sign-in', (tester) async {
      await tester.pumpWidget(wrap(authBloc));

      final signInLink = find.widgetWithText(TextButton, 'Log in');
      await tester.ensureVisible(signInLink);
      await tester.tap(signInLink);
      await tester.pumpAndSettle();

      expect(find.text('Good to see you.'), findsOneWidget);
    });

    testWidgets('shows the 13+/privacy notice with a Privacy Policy link', (
      tester,
    ) async {
      await tester.pumpWidget(wrap(authBloc));

      expect(
        find.text(
          "By signing up you confirm you're 13 or older and agree to our ",
        ),
        findsOneWidget,
      );
      // The consent line and the tablet footer (the default 800x600 view).
      expect(find.text('Privacy Policy'), findsNWidgets(2));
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
