import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/domain/auth_failure.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/auth/presentation/bloc/verification_delivery_cubit.dart';
import 'package:dzeroth/features/auth/presentation/widgets/verify_email_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

void main() {
  setUpAll(() {
    registerFallbackValue(const AuthEmailVerificationCheckRequested());
    registerFallbackValue(const AuthEmailVerificationResendRequested());
  });

  late MockAuthBloc authBloc;

  setUp(() {
    authBloc = MockAuthBloc();
    final delivery = VerificationDeliveryCubit();
    addTearDown(delivery.close);
    when(() => authBloc.verificationDelivery).thenReturn(delivery);
    when(() => authBloc.add(any())).thenReturn(null);
  });

  Widget wrap() {
    return BlocProvider<AuthBloc>.value(
      value: authBloc,
      child: const MaterialApp(home: VerifyEmailView()),
    );
  }

  const user = AppUser(
    uid: 'uid-1',
    email: 'a@example.com',
    emailVerified: false,
    isPasswordProvider: true,
  );

  testWidgets(
    'announces request outcomes and disables resend during a request',
    (tester) async {
      whenListen(
        authBloc,
        Stream<AuthState>.empty(),
        initialState: const AuthState(
          status: AuthStatus.needsEmailVerification,
          user: user,
        ),
      );
      await tester.pumpWidget(wrap());
      expect(find.textContaining('We sent'), findsNothing);
      final delivery = authBloc.verificationDelivery;
      final pending = Completer<void>();
      final request = delivery.resend(() => pending.future);
      await tester.pump();
      expect(
        tester
            .widget<AppPillButton>(
              find.widgetWithText(AppPillButton, 'Send it again'),
            )
            .onPressed,
        isNull,
      );
      pending.completeError(Exception('provider details'));
      await request;
      await tester.pump();
      void expectAnnouncement(String message) {
        expect(
          find.ancestor(
            of: find.textContaining(message),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics && widget.properties.liveRegion == true,
            ),
          ),
          findsOneWidget,
        );
      }

      expectAnnouncement('We couldn’t request');
      expect(find.textContaining('provider details'), findsNothing);
      expect(
        tester
            .widget<AppPillButton>(
              find.widgetWithText(AppPillButton, 'Send it again'),
            )
            .onPressed,
        isNotNull,
      );
      await delivery.resend(
        () async => throw const AuthFailure.tooManyRequests(),
      );
      await tester.pump();
      expectAnnouncement('Too many attempts');
      await delivery.resend(() async {});
      await tester.pump();
      expectAnnouncement('Verification email requested');
      expect(find.textContaining('We sent'), findsNothing);
    },
  );

  testWidgets('shows the pending email and a failure message', (tester) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.needsEmailVerification,
        user: user,
        failure: AuthFailure.tooManyRequests(),
      ),
    );

    await tester.pumpWidget(wrap());

    expect(find.text('a@example.com'), findsOneWidget);
    expect(
      find.text('Too many attempts. Please wait and try again.'),
      findsOneWidget,
    );
  });

  testWidgets("tapping I opened the link dispatches the check event", (
    tester,
  ) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.needsEmailVerification,
        user: user,
      ),
    );

    await tester.pumpWidget(wrap());
    await tester.tap(find.text('I opened the link'));

    verify(() => authBloc.add(const AuthEmailVerificationCheckRequested()))
        .called(1);
  });

  testWidgets('a wrong address has a way out: it signs out', (tester) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.needsEmailVerification,
        user: user,
      ),
    );

    await tester.pumpWidget(wrap());
    final other = find.text('Use a different email');
    await tester.ensureVisible(other);
    await tester.tap(other);
    await tester.pump();

    verify(() => authBloc.add(any(that: isA<AuthSignOutRequested>())))
        .called(1);
  });

  testWidgets('tapping Send it again dispatches the resend event', (
    tester,
  ) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.needsEmailVerification,
        user: user,
      ),
    );

    await tester.pumpWidget(wrap());
    await tester.ensureVisible(find.text('Send it again'));
    await tester.tap(find.text('Send it again'));

    verify(() => authBloc.add(const AuthEmailVerificationResendRequested()))
        .called(1);
  });

  group('resend (audit P3-11)', () {
    const idle = AuthState(
      status: AuthStatus.needsEmailVerification,
      user: user,
    );
    const resending = AuthState(
      status: AuthStatus.needsEmailVerification,
      user: user,
      isSubmitting: true,
      submittingAction: AuthSubmitAction.verification,
    );

    AppPillButton resendButton(WidgetTester tester, String label) {
      return tester.widget<AppPillButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(AppPillButton),
        ),
      );
    }

    testWidgets('a resend that went through is confirmed, then waits 60s', (
      tester,
    ) async {
      whenListen(authBloc, const Stream<AuthState>.empty(), initialState: idle);
      await tester.pumpWidget(wrap());
      await authBloc.verificationDelivery.resend(() async {});
      await tester.pump();

      expect(find.textContaining('email requested'), findsOneWidget);
      expect(find.text('Send it again in 60s'), findsOneWidget);
      expect(resendButton(tester, 'Send it again in 60s').onPressed, isNull);

      await tester.pump(const Duration(seconds: 59));
      expect(find.text('Send it again in 1s'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      expect(resendButton(tester, 'Send it again').onPressed, isNotNull);
    });

    testWidgets('a resend that failed does not wait', (tester) async {
      whenListen(authBloc, const Stream<AuthState>.empty(), initialState: idle);
      await tester.pumpWidget(wrap());
      await authBloc.verificationDelivery.resend(
        () async => throw const AuthFailure.tooManyRequests(),
      );
      await tester.pump();

      expect(
        find.text('Too many attempts. Please wait and try again.'),
        findsOneWidget,
      );
      expect(resendButton(tester, 'Send it again').onPressed, isNotNull);
    });

    testWidgets('an "I opened the link" check that finds nothing says so, and '
        'sends no one to wait', (tester) async {
      final states = StreamController<AuthState>();
      addTearDown(states.close);
      whenListen(authBloc, states.stream, initialState: idle);

      await tester.pumpWidget(wrap());
      // A tap on Resend that the bloc dropped must not count for the check.
      await tester.tap(find.text('Send it again'));
      await tester.tap(find.text('I opened the link'));
      states.add(resending);
      await tester.pump();
      states.add(idle);
      authBloc.verificationDelivery.notVerified();
      await tester.pump();

      expect(find.textContaining("isn't verified yet"), findsOneWidget);
      expect(find.text('Send it again'), findsOneWidget);
    });
  });

  testWidgets('has no back button and no banner by default', (tester) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.needsEmailVerification,
        user: user,
      ),
    );

    await tester.pumpWidget(wrap());

    expect(find.text('Go back'), findsNothing);
  });

  testWidgets('shows the banner and a back button when provided', (
    tester,
  ) async {
    whenListen(
      authBloc,
      Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.needsEmailVerification,
        user: user,
      ),
    );
    var backTapped = false;

    await tester.pumpWidget(
      BlocProvider<AuthBloc>.value(
        value: authBloc,
        child: MaterialApp(
          home: VerifyEmailView(
            banner: 'Verify your email to finish creating your profile.',
            onBack: () => backTapped = true,
          ),
        ),
      ),
    );

    expect(
      find.text('Verify your email to finish creating your profile.'),
      findsOneWidget,
    );
    await tester.ensureVisible(find.text('Go back'));
    await tester.tap(find.text('Go back'));
    expect(backTapped, isTrue);
  });

  group('moves on by itself', () {
    void listen([AuthStatus status = AuthStatus.needsEmailVerification]) =>
        whenListen(
          authBloc,
          const Stream<AuthState>.empty(),
          initialState: AuthState(status: status, user: user),
        );
    int looks() => verify(
      () =>
          authBloc.add(const AuthEmailVerificationCheckRequested(silent: true)),
    ).callCount;
    void noLook() => verifyNever(
      () =>
          authBloc.add(const AuthEmailVerificationCheckRequested(silent: true)),
    );

    testWidgets('it looks every few seconds, and stops after a while', (
      tester,
    ) async {
      listen();
      await tester.pumpWidget(wrap());
      await tester.pump(kVerificationPollEvery * 3);
      expect(looks(), 3);
      await tester.pump(kVerificationPollFor);
      expect(
        looks(),
        kVerificationPollFor.inSeconds ~/ kVerificationPollEvery.inSeconds - 3,
      );
      await tester.pump(kVerificationPollFor);
      noLook();
    });

    testWidgets('not while the app is away, and at once when it is back', (
      tester,
    ) async {
      listen();
      await tester.pumpWidget(wrap());
      final binding = tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(kVerificationPollEvery * 3);
      noLook();
      binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden)
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(looks(), 1);
    });

    testWidgets('not for an account that is not waiting for its email', (
      tester,
    ) async {
      listen(AuthStatus.authenticated);
      await tester.pumpWidget(wrap());
      await tester.pump(kVerificationPollEvery * 2);
      noLook();
    });
  });
}
