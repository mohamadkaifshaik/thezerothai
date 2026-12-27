import 'package:connectrpc/connect.dart' as connect;
import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
import 'package:dzeroth/features/auth/data/auth_repository.dart';
import 'package:dzeroth/features/auth/domain/app_user.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_event.dart';
import 'package:dzeroth/features/auth/presentation/bloc/auth_state.dart';
import 'package:dzeroth/features/moderation/data/moderation_admin_repository.dart';
import 'package:dzeroth/features/moderation/presentation/console/moderation_console_screen.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_bloc.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_event.dart';
import 'package:dzeroth/features/onboarding/presentation/bloc/onboarding_state.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

import 'fake_admin_server.dart';

class _MockAuth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late FakeAdminServer server;
  late _MockAuthRepository signIn;

  setUp(() {
    signIn = _MockAuthRepository();
    when(() => signIn.linkedSignInProviders).thenReturn(['google.com']);
    when(() => signIn.reauthUsesPassword).thenReturn(false);
    when(
      () => signIn.reauthenticate(promptPassword: any(named: 'promptPassword')),
    ).thenAnswer((_) async => const ReauthResult());
    server = FakeAdminServer();
    server.cases[caseIdOf(1)] = sampleCase(1);
  });

  Future<void> pump(WidgetTester tester, {double width = 1300}) async {
    tester.view.physicalSize = Size(width, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final auth = _MockAuth();
    whenListen(
      auth,
      const Stream<AuthState>.empty(),
      initialState: const AuthState(
        status: AuthStatus.authenticated,
        user: AppUser(
          uid: 'firebase-me',
          email: 'me@example.com',
          emailVerified: true,
          isPasswordProvider: true,
        ),
      ),
    );
    final onboarding = _MockOnboarding();
    whenListen(
      onboarding,
      const Stream<OnboardingState>.empty(),
      initialState: OnboardingState(
        profile: identity.Profile(userId: server.me, handle: 'me'),
      ),
    );
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<AuthBloc>.value(value: auth),
          BlocProvider<OnboardingBloc>.value(value: onboarding),
          RepositoryProvider<AuthRepository>.value(value: signIn),
          RepositoryProvider(
            create: (_) => ModerationAdminRepository(apiClient: server.client),
          ),
        ],
        child: MaterialApp(
          theme: appLightTheme,
          home: const ModerationConsoleScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a non-staff account sees no queue and sends no queue call', (
    tester,
  ) async {
    server.role = pb.StaffRole.STAFF_ROLE_NONE;
    await pump(tester);
    expect(find.text('This page is for moderators.'), findsOneWidget);
    expect(server.procedures, ['GetStaffRole']);
  });

  Finder tile(int n) => find.byKey(ValueKey('case-${caseIdOf(n)}'));
  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  testWidgets('wide: the summary, then the case with its evidence and what was '
      'decided before', (tester) async {
    server
      ..messageEdits = [
        pb.CaseMessageEdit(text: 'a threat', verified: true),
        pb.CaseMessageEdit(text: 'never mind'),
      ]
      ..history = [
        pb.AccountHistoryEntry(
          enforcementKind: pb.EnforcementKind.ENFORCEMENT_KIND_WARN,
          ruleCode: 'SPAM',
          decidedByYou: true,
        ),
        pb.AccountHistoryEntry(ruleCode: 'NONE'),
      ];
    await pump(tester);
    expect(find.text('Your queue'), findsOneWidget);
    expect(find.text('Cases, 1'), findsOneWidget);
    expect(find.text('Next up'), findsOneWidget);

    await tester.tap(tile(1));
    await tester.pumpAndSettle();
    expect(find.text('Link shortener'), findsOneWidget);
    expect(find.text('win bit.ly/x'), findsOneWidget);
    // Each edit of the message with its own verdict.
    expect(find.text('Edit 1 (verified)'), findsOneWidget);
    expect(find.text('a threat'), findsOneWidget);
    expect(find.text('Edit 2 (NOT verified)'), findsOneWidget);
    expect(find.text('Warning, spam'), findsOneWidget);
    expect(find.text('by you'), findsOneWidget);
    expect(find.text('Report dismissed'), findsOneWidget);
    // Nobody holds it: it can only be claimed.
    expect(find.text('Decision'), findsNothing);
    expect(find.byKey(const ValueKey('case-claim')), findsOneWidget);
  });

  testWidgets('claim the next case, decide, and each text goes where it says', (
    tester,
  ) async {
    await pump(tester);
    await tap(tester, 'next-claim');
    expect(find.text('Claimed by you, 15 min left'), findsOneWidget);
    // It is open while it is worked on: the row stays.
    expect(tile(1), findsOneWidget);

    // Removing alone tells nobody, so there is no field that says it does.
    expect(find.text('Note for the author'), findsNothing);
    await tap(tester, 'decision-Remove and pause posting, 7 days');
    await tester.enterText(
      find.byKey(const ValueKey('field-Note for the author')),
      'Please stop posting these links.',
    );
    await tester.enterText(
      find.byKey(const ValueKey('field-Note for moderators')),
      'Same link as last week',
    );
    await tap(tester, 'case-apply');
    final e = server.requests.whereType<pb.EnforceAccountRequest>().single;
    expect(e.messageToAuthor, 'Please stop posting these links.');
    expect(e.note, 'Same link as last week');
    expect((e.durationDays, e.ruleCode), (7, 'FRAUD'));
    final r = server.requests.whereType<pb.ResolveCaseRequest>().single;
    expect(r.action, pb.CaseAction.CASE_ACTION_TAKEDOWN_CONTENT);
    expect(r.note, 'Same link as last week');
    expect(r.expectedVersion.toInt(), 2);
    expect(find.text('Decision applied'), findsOneWidget);
    expect(tile(1), findsNothing);
  });

  testWidgets('a message written for a decision that reaches nobody is not '
      'sent', (tester) async {
    await pump(tester);
    await tap(tester, 'next-claim');
    await tap(tester, 'decision-Remove and warn');
    await tester.enterText(
      find.byKey(const ValueKey('field-Note for the author')),
      'You are warned.',
    );
    await tap(tester, 'decision-No rule broken');
    expect(find.text('Rule'), findsNothing);
    await tap(tester, 'case-apply');
    expect(server.requests.whereType<pb.EnforceAccountRequest>(), isEmpty);
    expect(
      server.requests.whereType<pb.ResolveCaseRequest>().single.action,
      pb.CaseAction.CASE_ACTION_DISMISS,
    );
  });

  testWidgets('another measure: every kind and length the server takes', (
    tester,
  ) async {
    await pump(tester);
    await tap(tester, 'next-claim');
    await tap(tester, 'decision-other');
    await tap(tester, 'decision-measure');
    expect(find.text('Suspend the account'), findsOneWidget);
    await tester.tap(find.text('Take off the leaderboards'));
    await tester.pumpAndSettle();
    await tap(tester, 'decision-days-90');
    await tester.ensureVisible(find.text('Remove the post too'));
    await tester.tap(find.text('Remove the post too'));
    await tester.pumpAndSettle();
    await tap(tester, 'case-apply');
    final e = server.requests.whereType<pb.EnforceAccountRequest>().single;
    expect(e.kind, pb.EnforcementKind.ENFORCEMENT_KIND_LEADERBOARD_DISQUALIFY);
    expect(e.durationDays, 90);
    // The post stays: the record says the account was acted on.
    expect(
      server.requests.whereType<pb.ResolveCaseRequest>().single.action,
      pb.CaseAction.CASE_ACTION_ACCOUNT_ENFORCED,
    );
  });

  testWidgets('a message case offers no removal', (tester) async {
    server.cases[caseIdOf(1)] = sampleCase(
      1,
      type: pb.ReportTargetType.REPORT_TARGET_TYPE_MESSAGE,
    );
    await pump(tester);
    await tap(tester, 'next-claim');
    expect(find.textContaining('Remove'), findsNothing);
    expect(find.text('Pause messages, 7 days'), findsOneWidget);
    await tap(tester, 'decision-other');
    expect(find.text('Remove the post too'), findsNothing);
  });

  testWidgets('another moderator\'s live claim offers no action', (
    tester,
  ) async {
    server.cases[caseIdOf(1)] = sampleCase(
      1,
      state: pb.CaseState.CASE_STATE_IN_REVIEW,
      claimedBy: 'someone-else',
      claimUntil: DateTime.now().add(const Duration(minutes: 10)),
    );
    await pump(tester);
    await tap(tester, 'case-filter-state');
    await tester.tap(find.text('In review').last);
    await tester.pumpAndSettle();
    await tester.tap(tile(1));
    await tester.pumpAndSettle();
    expect(find.textContaining('Claimed by another moderator'), findsOneWidget);
    expect(find.byKey(const ValueKey('case-claim')), findsNothing);
    expect(find.byKey(const ValueKey('case-apply')), findsNothing);
  });

  testWidgets('the case menu keeps the reports and the audit trail', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(tile(1));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Case options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();
    expect(find.text('\u201Cthey asked for my password\u201D'), findsOneWidget);
    expect(find.text('Established account'), findsOneWidget);
    expect(
      find.text('3 reports, weighted 2.5 by account age.'),
      findsOneWidget,
    );
  });

  testWidgets('appeals: lifting one removes the row', (tester) async {
    server.appeals.add(
      pb.StaffEnforcement(
        enforcement: pb.Enforcement(
          enforcementId: 'e9',
          kind: pb.EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY,
          ruleCode: 'HARASSMENT',
        ),
        userId: 'u-1',
        appealText: 'I was quoting them',
      ),
    );
    await pump(tester, width: 500);
    await tester.tap(find.text('Appeals, 1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('I was quoting them'), findsOneWidget);
    await tap(tester, 'appeal-overturn');
    await tap(tester, 'appeal-decision-confirm');
    final r = server.requests.whereType<pb.ResolveAppealRequest>().single;
    expect(r.decision, pb.AppealDecision.APPEAL_DECISION_OVERTURN);
    expect(find.text('No appeals waiting.'), findsOneWidget);
    expect(find.text('Appeals, 0'), findsOneWidget);
  });

  /// Applies the decision; its button spins behind the question.
  Future<void> applyIt(WidgetTester tester) async {
    final apply = find.byKey(const ValueKey('case-apply'));
    await tester.ensureVisible(apply);
    await tester.tap(apply);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> confirmIt(WidgetTester tester) async {
    expect(find.text("Confirm it's you"), findsOneWidget);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
  }

  testWidgets('a decision after a long shift asks for the sign-in, then goes '
      'through', (tester) async {
    await pump(tester);
    await tap(tester, 'next-claim');
    server.failNext['EnforceAccount'] = reauthError();
    await tap(tester, 'decision-Remove and warn');
    await applyIt(tester);
    await confirmIt(tester);
    final sent = server.requests.whereType<pb.EnforceAccountRequest>().toList();
    expect(sent, hasLength(2));
    expect(sent.map((r) => r.idempotencyKey).toSet(), hasLength(1));
    expect(find.text('Decision applied'), findsOneWidget);
  });

  testWidgets(
    'a decision whose sign-in was not confirmed says what is missing',
    (tester) async {
      await pump(tester);
      await tap(tester, 'next-claim');
      server.failNext['EnforceAccount'] = reauthError();
      await tap(tester, 'decision-Remove and warn');
      await applyIt(tester);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        find.text("Not applied. Confirm it's you to decide."),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('case-apply')), findsOneWidget);
    },
  );

  testWidgets('an appeal asks for the sign-in too', (tester) async {
    server
      ..appeals.add(
        pb.StaffEnforcement(
          enforcement: pb.Enforcement(
            enforcementId: 'e9',
            kind: pb.EnforcementKind.ENFORCEMENT_KIND_SUSPEND_TEMPORARY,
            ruleCode: 'HARASSMENT',
          ),
          userId: 'u-1',
        ),
      )
      ..failNext['ResolveAppeal'] = reauthError();
    await pump(tester, width: 500);
    await tester.tap(find.text('Appeals, 1'));
    await tester.pumpAndSettle();
    await tap(tester, 'appeal-overturn');
    await tap(tester, 'appeal-decision-confirm');
    await confirmIt(tester);
    expect(find.text('No appeals waiting.'), findsOneWidget);
  });

  testWidgets('appeals: a page that did not load says so', (tester) async {
    server.appeals.add(
      pb.StaffEnforcement(enforcement: pb.Enforcement(enforcementId: '7')),
    );
    server.appealsNext = 'more';
    await pump(tester, width: 500);
    await tester.tap(find.textContaining('Appeals, '));
    await tester.pumpAndSettle();
    server.failNext['ListAppeals'] = connect.ConnectException(
      connect.Code.unavailable,
      'offline',
    );
    await tap(tester, 'console-load-more');
    expect(find.text('Retry'), findsOneWidget);
  });
}
