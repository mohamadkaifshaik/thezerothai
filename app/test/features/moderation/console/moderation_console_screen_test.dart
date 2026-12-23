import 'package:bloc_test/bloc_test.dart';
import 'package:dzeroth/core/theme/app_theme.dart';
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

import 'package:dzeroth/shared/widgets/primitives/buttons/app_pill_button.dart';

import 'fake_admin_server.dart';

class _MockAuth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _MockOnboarding extends MockBloc<OnboardingEvent, OnboardingState>
    implements OnboardingBloc {}

void main() {
  late FakeAdminServer server;

  setUp(() {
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

  testWidgets('wide: queue beside the case; claim, then resolve', (
    tester,
  ) async {
    server.messageEdits = [
      pb.CaseMessageEdit(text: 'a threat', verified: true),
      pb.CaseMessageEdit(text: 'never mind'),
    ];
    await pump(tester);
    expect(find.text('Moderator'), findsOneWidget);
    expect(find.text('Pick a case to review it.'), findsOneWidget);
    await tester.tap(find.byKey(ValueKey('case-${caseIdOf(1)}')));
    await tester.pumpAndSettle();
    expect(find.text('Link shortener'), findsOneWidget);
    expect(find.text('win bit.ly/x'), findsOneWidget);
    // Each edit of the message with its own verdict.
    expect(find.text('edit 1 (verified)'), findsOneWidget);
    expect(find.text('a threat'), findsOneWidget);
    expect(find.text('edit 2 (NOT verified)'), findsOneWidget);
    // Not claimed: only Claim.
    expect(find.byKey(const ValueKey('case-resolve')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('case-claim')));
    await tester.pumpAndSettle();
    expect(find.text('Case claimed for 15 minutes'), findsOneWidget);
    // The claimed case left the Pending list.
    expect(find.byKey(ValueKey('case-${caseIdOf(1)}')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('case-resolve')));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('resolve-confirm'));
    expect(tester.widget<AppPillButton>(confirm).onPressed, isNull);
    await tester.enterText(
      find.byKey(const ValueKey('console-rule-code')),
      'bad code',
    );
    await tester.pump();
    expect(tester.widget<AppPillButton>(confirm).onPressed, isNull);
    await tester.enterText(
      find.byKey(const ValueKey('console-rule-code')),
      'SCAM_LINKS',
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('resolve-takedown')));
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    final r = server.requests.whereType<pb.ResolveCaseRequest>().single;
    expect(r.action, pb.CaseAction.CASE_ACTION_TAKEDOWN_CONTENT);
    expect(r.ruleCode, 'SCAM_LINKS');
    expect(r.expectedVersion.toInt(), 2);
    expect(find.text('Case resolved'), findsOneWidget);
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
    await tester.tap(find.byKey(const ValueKey('case-state-2')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('case-${caseIdOf(1)}')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Claimed by another moderator'), findsOneWidget);
    expect(find.byKey(const ValueKey('case-claim')), findsNothing);
    expect(find.byKey(const ValueKey('case-resolve')), findsNothing);
  });

  testWidgets('appeals: overturn removes the row', (tester) async {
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
    await tester.tap(find.text('Appeals'));
    await tester.pumpAndSettle();
    expect(find.text('I was quoting them'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('appeal-overturn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('appeal-decision-confirm')));
    await tester.pumpAndSettle();
    final r = server.requests.whereType<pb.ResolveAppealRequest>().single;
    expect(r.decision, pb.AppealDecision.APPEAL_DECISION_OVERTURN);
    expect(find.text('No appeals waiting.'), findsOneWidget);
  });
}
