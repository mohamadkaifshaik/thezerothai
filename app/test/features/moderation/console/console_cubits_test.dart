import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/moderation/data/moderation_admin_repository.dart';
import 'package:dzeroth/features/moderation/domain/case_decision.dart';
import 'package:dzeroth/features/moderation/domain/community_rules.dart';
import 'package:dzeroth/features/moderation/presentation/console/console_cubits.dart';
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';

import 'fake_admin_server.dart';

void main() {
  late FakeAdminServer server;
  late ModerationAdminRepository repo;

  setUp(() {
    server = FakeAdminServer();
    repo = ModerationAdminRepository(apiClient: server.client);
  });

  group('staffRole', () {
    test('is read once per uid and again on refresh', () async {
      expect(
        await repo.staffRole('a'),
        pb.StaffRole.STAFF_ROLE_PLATFORM_MODERATOR,
      );
      await repo.staffRole('a');
      expect(server.procedures, ['GetStaffRole']);
      await repo.staffRole('b');
      await repo.staffRole('b', refresh: true);
      expect(server.procedures, hasLength(3));
    });

    test('a failed read is not remembered', () async {
      server.failNext['GetStaffRole'] = connect.ConnectException(
        connect.Code.unavailable,
        'down',
      );
      await expectLater(repo.staffRole('a'), throwsA(isA<AppException>()));
      expect(
        await repo.staffRole('a'),
        pb.StaffRole.STAFF_ROLE_PLATFORM_MODERATOR,
      );
    });

    test('StaffRoleCubit: a failure is UNSPECIFIED, never staff', () async {
      server.failNext['GetStaffRole'] = connect.ConnectException(
        connect.Code.unavailable,
        'down',
      );
      final cubit = StaffRoleCubit(repository: repo, uid: 'a');
      await cubit.load();
      expect(cubit.state, pb.StaffRole.STAFF_ROLE_UNSPECIFIED);
      expect(StaffRoleCubit.isStaff(cubit.state), isFalse);
      server.role = pb.StaffRole.STAFF_ROLE_NONE;
      await cubit.load();
      expect(StaffRoleCubit.isStaff(cubit.state), isFalse);
      await cubit.close();
    });
  });

  group('CaseQueueCubit', () {
    test('lists the selected state and sends the filters', () async {
      server.cases[caseIdOf(1)] = sampleCase(1);
      server.cases[caseIdOf(2)] = sampleCase(
        2,
        state: pb.CaseState.CASE_STATE_DISMISSED,
      );
      final cubit = CaseQueueCubit(repository: repo);
      await cubit.load();
      expect(cubit.state.items.map((c) => c.caseId), [caseIdOf(1)]);
      await cubit.load(
        cubit.state.filter.copyWith(
          state: pb.CaseState.CASE_STATE_DISMISSED,
          severity: () => pb.CaseSeverity.CASE_SEVERITY_URGENT,
        ),
      );
      final last = server.requests.last as pb.ListCasesRequest;
      expect(last.state, pb.CaseState.CASE_STATE_DISMISSED);
      expect(last.severity, pb.CaseSeverity.CASE_SEVERITY_URGENT);
      expect(last.hasTargetType(), isFalse);
      expect(cubit.state.items.map((c) => c.caseId), [caseIdOf(2)]);
      await cubit.close();
    });

    test('a case that leaves the selected state leaves the list', () async {
      server.cases[caseIdOf(1)] = sampleCase(1);
      final cubit = CaseQueueCubit(repository: repo);
      await cubit.load();
      // Claimed, it is still open: the row stays while it is worked on.
      cubit.caseChanged(
        sampleCase(1, state: pb.CaseState.CASE_STATE_IN_REVIEW),
      );
      expect(cubit.state.items, hasLength(1));
      cubit.caseChanged(sampleCase(1, state: pb.CaseState.CASE_STATE_ACTIONED));
      expect(cubit.state.items, isEmpty);
      await cubit.close();
    });
  });

  group('CaseDetailCubit', () {
    test('claim sends the version read, then reloads', () async {
      server.cases[caseIdOf(1)] = sampleCase(1, version: 7);
      final changed = <pb.ModerationCase>[];
      final cubit = CaseDetailCubit(
        repository: repo,
        caseId: caseIdOf(1),
        onCaseChanged: changed.add,
      );
      await cubit.load();
      await cubit.claim();
      final claim = server.requests.whereType<pb.ClaimCaseRequest>().single;
      expect(claim.expectedVersion.toInt(), 7);
      expect(cubit.state.notice, CaseNotice.claimed);
      expect(
        cubit.state.moderationCase!.state,
        pb.CaseState.CASE_STATE_IN_REVIEW,
      );
      expect(changed.last.version.toInt(), 8);
      await cubit.close();
    });

    test('a conflict reloads the case and keeps the conflict', () async {
      server.cases[caseIdOf(1)] = sampleCase(1);
      final cubit = CaseDetailCubit(repository: repo, caseId: caseIdOf(1));
      await cubit.load();
      server.failNext['ClaimCase'] = conflictError('claimed');
      await cubit.claim();
      expect(
        cubit.state.error,
        isA<ModerationConflictException>().having(
          (e) => e.conflict,
          'conflict',
          ModerationConflict.claimed,
        ),
      );
      expect(server.procedures.where((p) => p == 'GetCase'), hasLength(2));
      expect(cubit.state.busy, isFalse);
      await cubit.close();
    });

    const warnAndRemove = CaseDecision(
      remove: true,
      kind: pb.EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING,
      days: 7,
    );

    test('a decision acts on the account first, then closes the case; the two '
        'texts go apart', () async {
      server.cases[caseIdOf(1)] = sampleCase(1);
      final cubit = CaseDetailCubit(repository: repo, caseId: caseIdOf(1));
      await cubit.load();
      await cubit.decide(
        warnAndRemove,
        ruleCode: 'SPAM',
        note: 'third time',
        message: 'Please stop.',
      );
      expect(
        server.procedures.where(
          (p) => p.endsWith('Account') || p == 'ResolveCase',
        ),
        ['EnforceAccount', 'ResolveCase'],
      );
      final e = server.requests.whereType<pb.EnforceAccountRequest>().single;
      expect(
        (e.caseId, e.durationDays, e.ruleCode, e.note, e.messageToAuthor),
        (caseIdOf(1), 7, 'SPAM', 'third time', 'Please stop.'),
      );
      final r = server.requests.whereType<pb.ResolveCaseRequest>().single;
      expect(r.action, pb.CaseAction.CASE_ACTION_TAKEDOWN_CONTENT);
      expect((r.ruleCode, r.note), ('SPAM', 'third time'));
      expect(cubit.state.notice, CaseNotice.decided);
      await cubit.close();
    });

    test(
      'no rule broken: nobody is acted on, and the record says so',
      () async {
        server.cases[caseIdOf(1)] = sampleCase(1);
        final cubit = CaseDetailCubit(repository: repo, caseId: caseIdOf(1));
        await cubit.load();
        await cubit.decide(
          CaseDecision.none,
          ruleCode: 'SPAM',
          note: '',
          message: '',
        );
        expect(server.procedures, isNot(contains('EnforceAccount')));
        final r = server.requests.whereType<pb.ResolveCaseRequest>().single;
        expect(r.action, pb.CaseAction.CASE_ACTION_DISMISS);
        expect(r.ruleCode, kNoRuleBroken);
        await cubit.close();
      },
    );

    test('a failure between the two steps says so; trying again repeats '
        'neither', () async {
      server.cases[caseIdOf(1)] = sampleCase(1);
      final cubit = CaseDetailCubit(repository: repo, caseId: caseIdOf(1));
      await cubit.load();
      server.failNext['ResolveCase'] = connect.ConnectException(
        connect.Code.unavailable,
        'down',
      );
      Future<void> decide(String rule) =>
          cubit.decide(warnAndRemove, ruleCode: rule, note: '', message: '');
      await decide('SPAM');
      expect(cubit.state.notice, CaseNotice.halfDecided);
      expect(cubit.state.error, isNotNull);
      await decide('SPAM');
      expect(cubit.state.notice, CaseNotice.decided);
      final enforced = server.requests
          .whereType<pb.EnforceAccountRequest>()
          .map((r) => r.idempotencyKey)
          .toSet();
      final resolved = server.requests
          .whereType<pb.ResolveCaseRequest>()
          .map((r) => r.idempotencyKey)
          .toList();
      expect(enforced, hasLength(1));
      expect(resolved.toSet(), hasLength(1));

      // Another decision is another intent.
      server.cases[caseIdOf(1)] = sampleCase(1);
      await cubit.load();
      await decide('FRAUD');
      expect(
        server.requests.whereType<pb.ResolveCaseRequest>().last.idempotencyKey,
        isNot(resolved.first),
      );
      await cubit.close();
    });

    test('a failure before anything happened is only a failure', () async {
      server.cases[caseIdOf(1)] = sampleCase(1);
      final cubit = CaseDetailCubit(repository: repo, caseId: caseIdOf(1));
      await cubit.load();
      server.failNext['EnforceAccount'] = connect.ConnectException(
        connect.Code.unavailable,
        'down',
      );
      await cubit.decide(
        warnAndRemove,
        ruleCode: 'SPAM',
        note: '',
        message: '',
      );
      expect(cubit.state.notice, isNull);
      expect(server.procedures, isNot(contains('ResolveCase')));
      await cubit.close();
    });
  });

  test('every decision names what the server records', () {
    for (final target in pb.ReportTargetType.values) {
      for (final (decision, label) in usualDecisions(target)) {
        expect(label, isNotEmpty);
        expect(
          decision.remove,
          decision.action == pb.CaseAction.CASE_ACTION_TAKEDOWN_CONTENT,
        );
        // Only a post can be taken down from here.
        if (target != pb.ReportTargetType.REPORT_TARGET_TYPE_POST) {
          expect(decision.remove, isFalse, reason: '$target $label');
        }
        final days = measureDays(
          decision.kind ?? pb.EnforcementKind.ENFORCEMENT_KIND_WARN,
        );
        expect(
          days.isEmpty ? decision.days == 0 : days.contains(decision.days),
          isTrue,
          reason: label,
        );
      }
      expect(usualDecisions(target).last.$1, CaseDecision.none);
    }
  });

  group('AppealQueueCubit', () {
    test('a decided appeal leaves the list; a failure keeps it', () async {
      server.appeals.addAll([
        pb.StaffEnforcement(enforcement: pb.Enforcement(enforcementId: 'a')),
        pb.StaffEnforcement(enforcement: pb.Enforcement(enforcementId: 'b')),
      ]);
      final cubit = AppealQueueCubit(repository: repo);
      await cubit.load();
      expect(
        await cubit.decide('a', pb.AppealDecision.APPEAL_DECISION_UPHOLD, ''),
        isTrue,
      );
      expect(cubit.state.items.map((a) => a.enforcement.enforcementId), ['b']);
      server.failNext['ResolveAppeal'] = connect.ConnectException(
        connect.Code.permissionDenied,
        'own decision',
      );
      expect(
        await cubit.decide('b', pb.AppealDecision.APPEAL_DECISION_OVERTURN, ''),
        isFalse,
      );
      expect(cubit.state.items, hasLength(1));
      expect(cubit.state.error, isNotNull);
      expect(cubit.state.busyId, isNull);
      await cubit.close();
    });
  });
}
