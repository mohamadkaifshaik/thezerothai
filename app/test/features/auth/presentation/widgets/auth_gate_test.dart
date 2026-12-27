import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:drift/native.dart';
import 'package:dzeroth/app/session_wiring.dart';
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/core/storage/app_database.dart';
import 'package:dzeroth/features/account/data/account_repository.dart';
import 'package:dzeroth/features/account/presentation/data_export_screen.dart';
import 'package:dzeroth/features/account/presentation/delete_account_screen.dart';
import 'package:dzeroth/features/account/presentation/widgets/account_restricted_view.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/notifications/data/push_opt_in_store.dart';
import 'package:dzeroth/features/posts/data/drafts_repository.dart';
import 'package:dzeroth/features/moderation/data/moderation_repository.dart';
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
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

import '../../../../support/fakes/fake_drafts_repository.dart';
import '../../../../support/fakes/fake_push_opt_in_store.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockOnboardingBloc extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockModeration extends Mock implements ModerationRepository {}

class _MockAccounts extends Mock implements AccountRepository {}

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
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>.value(value: authBloc),
        if (withOnboarding)
          BlocProvider<OnboardingBloc>.value(value: onboardingBloc),
      ],
      child: const MaterialApp(home: AuthGate(child: Text('protected child'))),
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
    // The decision and its appeal come first, then the way out.
    AppButtonVariant variant(String label) => tester
        .widget<AppPillButton>(find.widgetWithText(AppPillButton, label))
        .variant;
    expect(variant('See the decision and appeal'), AppButtonVariant.primary);
    expect(variant('Sign out'), AppButtonVariant.text);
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
    // The decision and its appeal come first, then the way out.
    AppButtonVariant variant(String label) => tester
        .widget<AppPillButton>(find.widgetWithText(AppPillButton, label))
        .variant;
    expect(variant('See the decision and appeal'), AppButtonVariant.primary);
    expect(variant('Sign out'), AppButtonVariant.text);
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

      await tester.ensureVisible(find.text('Sign out and switch'));
      await tester.tap(find.text('Sign out and switch'));
      verify(() => authBloc.add(const AuthSignOutRequested())).called(1);
    },
  );

  group('what the page can say', () {
    late _MockAuthRepository repository;
    late _MockModeration moderation;
    late AppDatabase database;

    setUp(() {
      repository = _MockAuthRepository();
      moderation = _MockModeration();
      database = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(database.close);
      whenListen(
        authBloc,
        const Stream<AuthState>.empty(),
        initialState: const AuthState(
          status: AuthStatus.authenticated,
          user: AppUser(
            uid: 'uid-1',
            email: 'a@example.com',
            emailVerified: true,
            isPasswordProvider: true,
          ),
        ),
      );
    });

    Future<void> open(
      WidgetTester tester,
      OnboardingState state, {
      bool settle = true,
    }) async {
      whenListen(
        onboardingBloc,
        const Stream<OnboardingState>.empty(),
        initialState: state,
      );
      await tester.pumpWidget(
        MultiRepositoryProvider(
          providers: [
            RepositoryProvider<AuthRepository>.value(value: repository),
            RepositoryProvider<ModerationRepository>.value(value: moderation),
            RepositoryProvider<AccountRepository>.value(value: _MockAccounts()),
            RepositoryProvider<AppDatabase>.value(value: database),
            RepositoryProvider<UnexpectedErrorReporter>.value(value: (_, _) {}),
            RepositoryProvider<PushOptInStore>.value(
              value: FakePushOptInStore(),
            ),
            RepositoryProvider<DraftsRepository>.value(
              value: FakeDraftsRepository(),
            ),
          ],
          child: wrap(),
        ),
      );
      await (settle ? tester.pumpAndSettle() : tester.pump());
    }

    const unconfirmed = OnboardingState(
      status: OnboardingStatus.ready,
      signInMethodUnconfirmed: true,
    );
    const restricted = OnboardingState(
      status: OnboardingStatus.ready,
      accountRestricted: true,
    );

    testWidgets('names the method this session used', (tester) async {
      when(repository.sessionSignInProvider)
          .thenAnswer((_) async => 'google.com');
      await open(tester, unconfirmed);
      expect(find.text('Google'), findsOneWidget);
      expect(find.textContaining('not confirmed'), findsOneWidget);
    });

    testWidgets('an unknown method is not guessed', (tester) async {
      when(repository.sessionSignInProvider).thenAnswer((_) async => null);
      await open(tester, unconfirmed);
      expect(find.textContaining('not confirmed'), findsNothing);
      expect(find.text('Sign out and switch'), findsOneWidget);
    });

    testWidgets('the suspension in force, not a lesser decision', (
      tester,
    ) async {
      when(moderation.myEnforcements).thenAnswer(
        (_) async => [
          pb.Enforcement(
            enforcementId: '1',
            kind: pb.EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING,
            active: true,
          ),
          pb.Enforcement(
            enforcementId: '2',
            kind: pb.EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY,
            ruleCode: 'HARASSMENT',
            active: true,
          ),
        ],
      );
      await open(tester, restricted);
      expect(find.text('Account suspended'), findsOneWidget);
      expect(find.textContaining('Rule: Harassment.'), findsOneWidget);
      expect(find.text('Posting restricted'), findsNothing);
      expect(find.text(kAccountDeletionInProgressNote), findsNothing);
      // A suspended person can still take a copy of their data.
      await tester.ensureVisible(find.text('Download my data'));
      await tester.tap(find.text('Download my data'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DataExportScreen>(find.byType(DataExportScreen))
            .suspended,
        isTrue,
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Account suspended'), findsOneWidget);
    });

    testWidgets('a suspended person can delete their account', (tester) async {
      when(() => repository.reauthUsesPassword).thenReturn(true);
      when(moderation.myEnforcements).thenAnswer(
        (_) async => [
          pb.Enforcement(
            enforcementId: '1',
            kind: pb.EnforcementKind.ENFORCEMENT_KIND_BAN,
            active: true,
          ),
        ],
      );
      await open(tester, restricted);
      await tester.ensureVisible(find.text('Delete my account'));
      await tester.tap(find.text('Delete my account'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DeleteAccountScreen>(find.byType(DeleteAccountScreen))
            .suspended,
        isTrue,
      );
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountRestrictedView), findsOneWidget);
    });

    testWidgets('without such a decision it may be a deletion', (tester) async {
      when(moderation.myEnforcements).thenAnswer((_) async => []);
      await open(tester, restricted);
      expect(find.text(kAccountDeletionInProgressNote), findsOneWidget);
      expect(find.text('Download my data'), findsNothing);
      expect(find.text('Delete my account'), findsNothing);
    });

    testWidgets('nothing about a deletion before the reason is known', (
      tester,
    ) async {
      var calls = 0;
      final first = Completer<List<pb.Enforcement>>();
      when(moderation.myEnforcements)
          .thenAnswer((_) => calls++ == 0 ? first.future : Future.value([]));
      await open(tester, restricted, settle: false);
      expect(find.text(kAccountDeletionInProgressNote), findsNothing);
      first.completeError(const NetworkException('offline'));
      await tester.pumpAndSettle();
      expect(find.text(kAccountDeletionInProgressNote), findsNothing);
      await tester.ensureVisible(find.text('Try again'));
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text(kAccountDeletionInProgressNote), findsOneWidget);
    });

    testWidgets('decisions that could not load leave the way to them', (
      tester,
    ) async {
      when(moderation.myEnforcements)
          .thenThrow(const NetworkException('offline'));
      await open(tester, restricted);
      expect(find.text('See the decision and appeal'), findsOneWidget);
      expect(find.text('Sign out'), findsOneWidget);
    });
  });
}
