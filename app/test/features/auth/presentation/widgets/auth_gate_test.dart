import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/account/presentation/widgets/account_restricted_view.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/auth/presentation/widgets/auth_gate.dart';
import 'package:dzeroth/features/auth/presentation/widgets/sign_in_method_unconfirmed_view.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

void main() {
  late MockAuthBloc authBloc;
  late MockOnboardingBloc onboardingBloc;

  setUpAll(() {
    registerFallbackValue(const AuthSignOutRequested());
  });

  setUp(() {
    authBloc = MockAuthBloc();
    onboardingBloc = MockOnboardingBloc();
    whenListen(
      authBloc,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(status: AuthStatus.authenticated),
    );
  });

  Widget wrap({bool withOnboarding = true}) {
    return MaterialApp(
      home: MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: authBloc),
          if (withOnboarding)
            BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
        ],
        child: const AuthGate(child: Text('protected child')),
      ),
    );
  }

  testWidgets('a restricted account sees AccountRestrictedView, not the '
      'child', (tester) async {
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(
        status: OnboardingStatus.ready,
        accountRestricted: true,
      ),
    );

    await tester.pumpWidget(wrap());

    expect(find.byType(AccountRestrictedView), findsOneWidget);
    // A deletion in progress lands here too, so the view says so.
    expect(find.text(kAccountDeletionInProgressNote), findsOneWidget);
    // R4 (States-Account.dc.html): Sign out is the gradient pill.
    expect(
      tester
          .widget<AppPillButton>(find.widgetWithText(AppPillButton, 'Sign out'))
          .variant,
      AppButtonVariant.primary,
    );
    expect(find.text('protected child'), findsNothing);

    await tester.tap(find.text('Sign out'));
    verify(() => authBloc.add(const AuthSignOutRequested())).called(1);
  });

  testWidgets('an unrestricted account sees the child', (tester) async {
    whenListen(
      onboardingBloc,
      const Stream<OnboardingState>.empty(),
      initialState: const OnboardingState(status: OnboardingStatus.ready),
    );

    await tester.pumpWidget(wrap());

    expect(find.text('protected child'), findsOneWidget);
    expect(find.byType(AccountRestrictedView), findsNothing);
  });

  testWidgets('the view swaps in when a later GetMe reports the suspension', (
    tester,
  ) async {
    whenListen(
      onboardingBloc,
      Stream.value(
        const OnboardingState(
          status: OnboardingStatus.ready,
          accountRestricted: true,
        ),
      ),
      initialState: const OnboardingState(status: OnboardingStatus.ready),
    );

    await tester.pumpWidget(wrap());
    await tester.pump();

    expect(find.byType(AccountRestrictedView), findsOneWidget);
    // A deletion in progress lands here too, so the view says so.
    expect(find.text(kAccountDeletionInProgressNote), findsOneWidget);
    // R4 (States-Account.dc.html): Sign out is the gradient pill.
    expect(
      tester
          .widget<AppPillButton>(find.widgetWithText(AppPillButton, 'Sign out'))
          .variant,
      AppButtonVariant.primary,
    );
  });

  testWidgets('without an OnboardingBloc in scope the child shows (no throw)', (
    tester,
  ) async {
    await tester.pumpWidget(wrap(withOnboarding: false));

    expect(find.text('protected child'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'an unconfirmed sign-in method sees SignInMethodUnconfirmedView with no '
    'auto-sign-out loop',
    (tester) async {
      whenListen(
        onboardingBloc,
        const Stream<OnboardingState>.empty(),
        initialState: const OnboardingState(
          status: OnboardingStatus.ready,
          signInMethodUnconfirmed: true,
        ),
      );

      await tester.pumpWidget(wrap());

      expect(find.byType(SignInMethodUnconfirmedView), findsOneWidget);
      expect(
        find.text(SignInMethodUnconfirmedException.userMessage),
        findsOneWidget,
      );
      expect(find.text('protected child'), findsNothing);
      // No auto-sign-out until the user explicitly taps Sign out.
      verifyNever(() => authBloc.add(const AuthSignOutRequested()));

      await tester.tap(find.text('Sign out'));
      verify(() => authBloc.add(const AuthSignOutRequested())).called(1);
    },
  );
}
