import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/network/app_exception.dart';
import 'package:dzeroth/features/moderation/data/moderation_admin_repository.dart';
import 'package:dzeroth/features/moderation/presentation/console/console_cubits.dart';
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import 'package:flutter_test/flutter_test.dart';
import 'package:uuid/uuid.dart';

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
      cubit.caseChanged(
        sampleCase(1, state: pb.CaseState.CASE_STATE_IN_REVIEW),
      );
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

    test(
      'a retried resolve reuses its key; another intent gets a new one',
      () async {
        server.cases[caseIdOf(1)] = sampleCase(1);
        final cubit = CaseDetailCubit(
          repository: repo,
          caseId: caseIdOf(1),
          uuid: const Uuid(),
        );
        await cubit.load();
        server.failNext['ResolveCase'] = connect.ConnectException(
          connect.Code.unavailable,
          'down',
        );
        Future<void> resolve(String rule) => cubit.resolve(
          action: pb.CaseAction.CASE_ACTION_DISMISS,
          ruleCode: rule,
          note: '',
        );
        await resolve('SPAM');
        await resolve('SPAM');
        final keys = server.requests
            .whereType<pb.ResolveCaseRequest>()
            .map((r) => r.idempotencyKey)
            .toList();
        expect(keys, hasLength(2));
        expect(keys[0], keys[1]);
        expect(cubit.state.notice, CaseNotice.resolved);
        server.cases[caseIdOf(1)] = sampleCase(1);
        await cubit.load();
        await resolve('SCAM');
        final third = server.requests.whereType<pb.ResolveCaseRequest>().last;
        expect(third.idempotencyKey, isNot(keys[0]));
        await cubit.close();
      },
    );

    test('enforce sends kind, duration and rule', () async {
      server.cases[caseIdOf(1)] = sampleCase(1);
      final cubit = CaseDetailCubit(repository: repo, caseId: caseIdOf(1));
      await cubit.load();
      await cubit.enforce(
        kind: pb.EnforcementKind.ENFORCEMENT_KIND_RESTRICT_POSTING,
        durationDays: 7,
        ruleCode: 'SPAM_LINKS',
        note: 'repeat',
      );
      final r = server.requests.whereType<pb.EnforceAccountRequest>().single;
      expect(r.caseId, caseIdOf(1));
      expect(r.durationDays, 7);
      expect(r.ruleCode, 'SPAM_LINKS');
      expect(cubit.state.lastEnforcement?.enforcement.enforcementId, 'e1');
      await cubit.close();
    });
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
