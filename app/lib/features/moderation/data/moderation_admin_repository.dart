import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';

/// One page of a moderator list.
class ModerationPage<T> {
  const ModerationPage(this.items, this.nextPageToken);
  final List<T> items;
  final String nextPageToken;
  bool get hasMore => nextPageToken.isNotEmpty;
}

/// `ModerationAdminService` client: the moderator console.
///
/// The server checks the caller's staff role on every call, so nothing here
/// is a security boundary: [staffRole] only decides whether the console entry
/// shows. Writes are never retried automatically; the caller owns the
/// idempotency keys (one per intent, reused on retry) and the case version it
/// last read (a stale one is a [ModerationConflictException]).
class ModerationAdminRepository {
  ModerationAdminRepository({
    required ApiClient apiClient,
    void Function(Object error, StackTrace stack)? onUnexpectedError,
  }) : _apiClient = apiClient,
       _onUnexpectedError = onUnexpectedError;

  final ApiClient _apiClient;
  final void Function(Object error, StackTrace stack)? _onUnexpectedError;

  String? _roleUid;
  Future<StaffRole>? _role;

  Future<T> _call<T>(Future<T> Function() call) async {
    try {
      return await guardApiCall(call);
    } on UnknownApiException catch (error, stack) {
      _onUnexpectedError?.call(error, stack);
      rethrow;
    }
  }

  /// The caller's role, read once per signed-in [uid] (a failed read is not
  /// remembered). [refresh] reads it again.
  Future<StaffRole> staffRole(String uid, {bool refresh = false}) {
    final cached = _role;
    if (!refresh && cached != null && _roleUid == uid) return cached;
    _roleUid = uid;
    late final Future<StaffRole> read;
    read =
        _call(
          () =>
              _apiClient.moderationAdmin.getStaffRole(pb.GetStaffRoleRequest()),
        ).then((r) => r.role).catchError((Object error, StackTrace stack) {
          if (identical(_role, read)) _role = null;
          Error.throwWithStackTrace(error, stack);
        });
    _role = read;
    return read;
  }

  Future<ModerationPage<pb.ModerationCase>> listCases({
    required CaseState state,
    ReportTargetType? targetType,
    CaseSeverity? severity,
    String pageToken = '',
  }) async {
    final r = await _call(
      () => _apiClient.moderationAdmin.listCases(
        pb.ListCasesRequest(
          state: state,
          targetType: targetType,
          severity: severity,
          pageToken: pageToken,
        ),
      ),
    );
    return ModerationPage(r.cases, r.nextPageToken);
  }

  Future<pb.GetCaseResponse> getCase(String caseId) => _call(
    () => _apiClient.moderationAdmin.getCase(pb.GetCaseRequest(caseId: caseId)),
  );

  Future<pb.ModerationCase> claim(pb.ModerationCase c) async {
    final r = await _call(
      () => _apiClient.moderationAdmin.claimCase(
        pb.ClaimCaseRequest(caseId: c.caseId, expectedVersion: c.version),
      ),
    );
    return r.case_1;
  }

  Future<pb.ModerationCase> release(pb.ModerationCase c) async {
    final r = await _call(
      () => _apiClient.moderationAdmin.releaseCase(
        pb.ReleaseCaseRequest(caseId: c.caseId, expectedVersion: c.version),
      ),
    );
    return r.case_1;
  }

  Future<pb.ResolveCaseResponse> resolve(
    pb.ModerationCase c, {
    required CaseAction action,
    required String ruleCode,
    required String note,
    required String idempotencyKey,
  }) => _call(
    () => _apiClient.moderationAdmin.resolveCase(
      pb.ResolveCaseRequest(
        caseId: c.caseId,
        expectedVersion: c.version,
        action: action,
        ruleCode: ruleCode,
        note: note,
        idempotencyKey: idempotencyKey,
      ),
    ),
  );

  Future<pb.StaffEnforcement> enforce(
    String caseId, {
    required EnforcementKind kind,
    required int durationDays,
    required String ruleCode,
    required String note,
    required String message,
    required String idempotencyKey,
  }) async {
    final r = await _call(
      () => _apiClient.moderationAdmin.enforceAccount(
        pb.EnforceAccountRequest(
          caseId: caseId,
          kind: kind,
          durationDays: durationDays,
          ruleCode: ruleCode,
          note: note,
          messageToAuthor: message,
          idempotencyKey: idempotencyKey,
        ),
      ),
    );
    return r.enforcement;
  }

  Future<ModerationPage<pb.StaffEnforcement>> listAppeals({
    String pageToken = '',
  }) async {
    final r = await _call(
      () => _apiClient.moderationAdmin.listAppeals(
        pb.ListAppealsRequest(pageToken: pageToken),
      ),
    );
    return ModerationPage(r.appeals, r.nextPageToken);
  }

  Future<pb.StaffEnforcement> resolveAppeal(
    String enforcementId, {
    required AppealDecision decision,
    required String note,
  }) async {
    final r = await _call(
      () => _apiClient.moderationAdmin.resolveAppeal(
        pb.ResolveAppealRequest(
          enforcementId: enforcementId,
          decision: decision,
          note: note,
        ),
      ),
    );
    return r.enforcement;
  }
}
