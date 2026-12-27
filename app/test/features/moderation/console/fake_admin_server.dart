import 'package:connectrpc/connect.dart' as connect;
import 'package:dzeroth/core/network/api_client.dart';
import 'package:dzeroth/gen/dzeroth/common/v1/common.pb.dart' as common;
import 'package:dzeroth/gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import 'package:fixnum/fixnum.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../support/fakes/fake_transport.dart';

/// A 32-hex case id.
String caseIdOf(int n) => n.toRadixString(16).padLeft(32, '0');

pb.ModerationCase sampleCase(
  int n, {
  pb.CaseState state = pb.CaseState.CASE_STATE_PENDING,
  int version = 1,
  String claimedBy = '',
  DateTime? claimUntil,
  pb.ReportTargetType type = pb.ReportTargetType.REPORT_TARGET_TYPE_POST,
}) => pb.ModerationCase(
  caseId: caseIdOf(n),
  targetType: type,
  targetId: '1234567890123456789',
  state: state,
  severity: pb.CaseSeverity.CASE_SEVERITY_HIGH,
  reporterCount: 3,
  weightedReporters: 2.5,
  reasons: [
    pb.ReasonCount(reason: pb.ReportReason.REPORT_REASON_SCAM, count: 2),
  ],
  version: Int64(version),
  claimedBy: claimedBy,
  claimExpiresAt: claimUntil == null
      ? null
      : Timestamp.fromDateTime(claimUntil.toUtc()),
  linkFlags: ['SHORTENER'],
);

/// A conflict as the server sends it.
connect.ConnectException conflictError(String kind) => connect.ConnectException(
  connect.Code.failedPrecondition,
  'conflict',
  details: [
    connect.ErrorDetail(
      'type.googleapis.com/dzeroth.common.v1.ErrorDetail',
      common.ErrorDetail(
        reason: common.ErrorReason.ERROR_REASON_MODERATION_CONFLICT,
        message: 'conflict',
        metadata: {'conflict': kind}.entries,
      ).writeToBuffer(),
    ),
  ],
);

/// The answer to a decision once the sign-in is too old.
connect.ConnectException reauthError() => connect.ConnectException(
  connect.Code.failedPrecondition,
  'sign in again',
  details: [
    connect.ErrorDetail(
      'type.googleapis.com/dzeroth.common.v1.ErrorDetail',
      common.ErrorDetail(
        reason: common.ErrorReason.ERROR_REASON_REAUTH_REQUIRED,
        message: 'sign in again',
      ).writeToBuffer(),
    ),
  ],
);

/// An in-memory `ModerationAdminService`: answers by procedure name from its
/// fields and records every request.
class FakeAdminServer {
  pb.StaffRole role = pb.StaffRole.STAFF_ROLE_PLATFORM_MODERATOR;
  final Map<String, pb.ModerationCase> cases = {};
  final List<pb.StaffEnforcement> appeals = [];
  final List<Object> requests = [];
  final List<String> procedures = [];

  /// Thrown once by the next call whose procedure name ends with the key.
  final Map<String, Object> failNext = {};

  /// The token of the next page of appeals.
  String appealsNext = '';

  /// The disclosed edits of every case's message.
  List<pb.CaseMessageEdit> messageEdits = const [];

  /// The evidence of every case.
  Map<String, String> fields = const {'text': 'win bit.ly/x'};

  /// What was decided about every case's account before.
  List<pb.AccountHistoryEntry> history = const [];

  /// The server's clock, for a claim's end.
  DateTime Function() now = DateTime.now;

  /// The uid the fake treats as the caller.
  String me = 'me';

  late final ApiClient client = ApiClient.withTransport(FakeTransport(_handle));

  Future<Object> _handle(String procedure, Object input) async {
    final name = procedure.split('/').last;
    procedures.add(name);
    requests.add(input);
    final fail = failNext.remove(name);
    if (fail != null) throw fail;
    switch (input) {
      case pb.GetStaffRoleRequest():
        return pb.GetStaffRoleResponse(role: role);
      case pb.ListCasesRequest(:final state):
        return pb.ListCasesResponse(
          cases: [
            for (final c in cases.values)
              if (c.state == state) c,
          ],
        );
      case pb.GetCaseRequest(:final caseId):
        final c = cases[caseId];
        if (c == null) {
          throw connect.ConnectException(connect.Code.notFound, 'missing');
        }
        return pb.GetCaseResponse(
          case_1: c,
          reports: [
            pb.CaseReport(
              reportId: 'r1',
              reason: pb.ReportReason.REPORT_REASON_SCAM,
              note: 'they asked for my password',
              reporterAge: pb.ReporterAge.REPORTER_AGE_OLDER,
              open: true,
            ),
          ],
          evidence: pb.CaseEvidence(
            fields: [
              for (final MapEntry(:key, :value) in fields.entries)
                pb.EvidenceField(label: key, value: value),
            ],
            messageEdits: messageEdits,
          ),
          accountHistory: history,
        );
      case pb.ClaimCaseRequest(:final caseId):
        final c = cases[caseId]!;
        cases[caseId] = c.deepCopy()
          ..state = pb.CaseState.CASE_STATE_IN_REVIEW
          ..claimedBy = me
          ..claimExpiresAt = Timestamp.fromDateTime(
            now().toUtc().add(const Duration(minutes: 15)),
          )
          ..version = c.version + 1;
        return pb.ClaimCaseResponse(case_1: cases[caseId]);
      case pb.ReleaseCaseRequest(:final caseId):
        final c = cases[caseId]!;
        cases[caseId] = c.deepCopy()
          ..state = pb.CaseState.CASE_STATE_PENDING
          ..claimedBy = ''
          ..clearClaimExpiresAt()
          ..version = c.version + 1;
        return pb.ReleaseCaseResponse(case_1: cases[caseId]);
      case pb.ResolveCaseRequest(:final caseId, :final action):
        final c = cases[caseId]!;
        cases[caseId] = c.deepCopy()
          ..state = action == pb.CaseAction.CASE_ACTION_DISMISS
              ? pb.CaseState.CASE_STATE_DISMISSED
              : pb.CaseState.CASE_STATE_ACTIONED
          ..version = c.version + 1;
        return pb.ResolveCaseResponse(
          case_1: cases[caseId],
          reportsResolved: 1,
        );
      case pb.EnforceAccountRequest(:final kind):
        return pb.EnforceAccountResponse(
          enforcement: pb.StaffEnforcement(
            enforcement: pb.Enforcement(enforcementId: 'e1', kind: kind),
          ),
        );
      case pb.ListAppealsRequest():
        return pb.ListAppealsResponse(
          appeals: appeals,
          nextPageToken: appealsNext,
        );
      case pb.ResolveAppealRequest(:final enforcementId):
        return pb.ResolveAppealResponse(
          enforcement: appeals.firstWhere(
            (a) => a.enforcement.enforcementId == enforcementId,
          ),
        );
    }
    throw StateError('unexpected $procedure');
  }
}
