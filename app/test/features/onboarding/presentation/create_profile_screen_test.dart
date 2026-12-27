import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/router/app_router.dart';
import 'package:go_router/go_router.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/auth/presentation/bloc/verification_delivery_cubit.dart';
import 'package:dzeroth/features/auth/domain/auth_failure.dart'
    show kAuthUnknownMessage;
import 'package:dzeroth/features/onboarding/domain/handle_rules.dart'
    show HandleCheckStatus, kHandleFormatMessage, kMaxHandleLength;
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/features/onboarding/presentation/create_profile_screen.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

void main() {
  setUpAll(() {
    registerFallbackValue(const OnboardingHandleChanged(''));
    registerFallbackValue(const AuthSignOutRequested());
  });

  late MockOnboardingBloc onboardingBloc;
  late MockAuthBloc authBloc;

  setUp(() {
    onboardingBloc = MockOnboardingBloc();
    authBloc = MockAuthBloc();
    final delivery = VerificationDeliveryCubit();
    addTearDown(delivery.close);
    when(() => authBloc.verificationDelivery).thenReturn(delivery);
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(),
    );
    when(() => authBloc.add(any())).thenReturn(null);
  });

  Widget wrap() {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>.value(value: authBloc),
        BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
      ],
      child: const MaterialApp(home: CreateProfileScreen()),
    );
  }

  testWidgets('disables Continue until a handle is available and named', (
    tester,
  ) async {
    whenListen(
      onboardingBloc,
      Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(),
    );

    await tester.pumpWidget(wrap());

    final continueButton = tester.widget<AppPillButton>(
      find.widgetWithText(AppPillButton, 'Continue'),
    );
    expect(continueButton.onPressed, isNull);
  });

  testWidgets('offers Delete account, which opens the delete page (L-5)', (
    tester,
  ) async {
    whenListen(
      onboardingBloc,
      Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        status: OnboardingStatus.profileRequired,
      ),
    );
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const CreateProfileScreen()),
        GoRoute(
          path: AppRouter.onboardingDeletePath,
          builder: (_, _) => const Scaffold(body: Text('delete stub')),
        ),
      ],
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: authBloc),
          BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    final link = find.widgetWithText(AppPillButton, 'Delete account');
    expect(link, findsOneWidget);
    expect(tester.getSize(link).height, greaterThanOrEqualTo(48));
    await tester.ensureVisible(link);
    await tester.tap(link);
    await tester.pumpAndSettle();

    expect(find.text('delete stub'), findsOneWidget);
  });

  testWidgets('enables Continue once the handle is available', (tester) async {
    whenListen(
      onboardingBloc,
      Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        handle: 'kaif',
        displayName: 'Kaif',
        handleCheckStatus: HandleCheckStatus.available,
      ),
    );

    await tester.pumpWidget(wrap());

    final continueButton = tester.widget<AppPillButton>(
      find.widgetWithText(AppPillButton, 'Continue'),
    );
    expect(continueButton.onPressed, isNotNull);
  });

  testWidgets(
    'enables Continue and shows a neutral message when the handle check was '
    'rate limited (unknown)',
    (tester) async {
      whenListen(
        onboardingBloc,
        Stream<OnboardingState>.empty(),
        initialState: const OnboardingState(
          handle: 'kaif',
          displayName: 'Kaif',
          handleCheckStatus: HandleCheckStatus.unknown,
          handleCheckMessage: "Couldn't check this handle right now.",
        ),
      );

      await tester.pumpWidget(wrap());

      final continueButton = tester.widget<AppPillButton>(
        find.widgetWithText(AppPillButton, 'Continue'),
      );
      expect(continueButton.onPressed, isNotNull);
      expect(find.textContaining("Couldn't check this handle"), findsOneWidget);
      expect(find.text('That handle is taken.'), findsNothing);
    },
  );

  testWidgets('typing a handle dispatches OnboardingHandleChanged', (
    tester,
  ) async {
    whenListen(
      onboardingBloc,
      Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(),
    );
    when(() => onboardingBloc.add(any())).thenReturn(null);

    await tester.pumpWidget(wrap());
    await tester.enterText(find.byKey(const ValueKey('field-Handle')), 'kaif');

    final captured = verify(() => onboardingBloc.add(captureAny())).captured;
    expect(
      captured.whereType<OnboardingHandleChanged>().map((e) => e.handle),
      contains('kaif'),
    );
  });

  testWidgets('tapping sign out dispatches AuthSignOutRequested', (
    tester,
  ) async {
    whenListen(
      onboardingBloc,
      Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(),
    );

    await tester.pumpWidget(wrap());
    final signOut = find.text('Sign out');
    await tester.ensureVisible(signOut);
    await tester.tap(signOut);
    await tester.pump();

    verify(() => authBloc.add(const AuthSignOutRequested())).called(1);
  });

  testWidgets(
    'shows VerifyEmailView with a banner when CreateProfile found the '
    "caller's email unverified",
    (tester) async {
      whenListen(
        onboardingBloc,
        Stream<OnboardingState>.empty(),
        initialState: const OnboardingState(
          status: OnboardingStatus.emailVerificationRequired,
          handle: 'kaif',
          displayName: 'Kaif',
          error: EmailNotVerifiedException('please verify your email'),
        ),
      );

      await tester.pumpWidget(wrap());

      expect(find.text("I've verified"), findsOneWidget);
      expect(find.text('please verify your email'), findsOneWidget);
      // The create-profile form is gone, not just covered.
      expect(find.text('Create your profile'), findsNothing);
      expect(find.widgetWithText(AppPillButton, 'Continue'), findsNothing);
    },
  );

  testWidgets('tapping back on the email-verification prompt dispatches '
      'OnboardingEmailVerificationDismissed', (tester) async {
    whenListen(
      onboardingBloc,
      Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        status: OnboardingStatus.emailVerificationRequired,
      ),
    );

    await tester.pumpWidget(wrap());
    await tester.ensureVisible(find.text('Go back'));
    await tester.tap(find.text('Go back'));
    await tester.pump();

    verify(
      () => onboardingBloc.add(const OnboardingEmailVerificationDismissed()),
    ).called(1);
  });

  testWidgets('an error with no text shows the generic copy, not an empty '
      'snackbar (onboarding audit P3)', (tester) async {
    whenListen(
      onboardingBloc,
      Stream<OnboardingState>.fromIterable(const [
        OnboardingState(
          status: OnboardingStatus.profileRequired,
          error: UnknownApiException(''),
        ),
      ]),
      initialState: const OnboardingState(
        status: OnboardingStatus.profileRequired,
      ),
    );

    await tester.pumpWidget(wrap());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750));

    expect(find.text(kAuthUnknownMessage), findsOneWidget);
  });

  testWidgets('the handle stops at its longest', (tester) async {
    whenListen(
      onboardingBloc,
      Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(),
    );
    await tester.pumpWidget(wrap());
    final field = find.byKey(const ValueKey('field-Handle'));
    await tester.enterText(field, 'a_handle_that_is_too_long');
    await tester.pump();
    expect(
      tester.widget<TextField>(field).controller!.text,
      hasLength(kMaxHandleLength),
    );
  });

  for (final (handle, said) in [('ka', false), ('kaif!', true)]) {
    testWidgets('a character no handle can have is an error, a short handle '
        'is not ($handle)', (tester) async {
      whenListen(
        onboardingBloc,
        Stream<OnboardingState>.empty(),
        initialState: OnboardingState(
          handle: handle,
          handleCheckStatus: HandleCheckStatus.unavailable,
          handleCheckMessage: kHandleFormatMessage,
        ),
      );
      await tester.pumpWidget(wrap());
      expect(
        find.text(kHandleFormatMessage),
        said ? findsOneWidget : findsNothing,
      );
    });
  }
}
