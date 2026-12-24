import 'dart:typed_data';

import '../../../core/feature_flags/service_feature_gate.dart';
import '../../../core/network/api_client.dart';
import '../../../gen/dzeroth/moderation/v1/challenges.pb.dart';
import '../../../gen/dzeroth/moderation/v1/moderation.pb.dart' as pb;
import '../../../gen/dzeroth/moderation/v1/moderation.pbenum.dart';

/// What the server answered to a report.
class ReportReceipt {
  const ReportReceipt({required this.reportId, required this.alreadyReported});
  final String reportId;

  /// The same reporter already reported this target (a free no-op):
  /// the UI says so instead of "thanks".
  final bool alreadyReported;
}

/// `ModerationService` client. Reports go through the `reports`
/// [ServiceFeatureGate]: with the flag off no report RPC is sent. The caller's
/// own enforcements and their appeal are never behind it (the server answers
/// them even for a suspended account: they explain the restriction).
///
/// Reports are never cached and never retried automatically; the caller owns
/// the idempotency key (one per intent, reused on retry).
class ModerationRepository {
  ModerationRepository({
    required ApiClient apiClient,
    required ServiceFeatureGate gate,
  }) : _apiClient = apiClient,
       _gate = gate;

  final ApiClient _apiClient;
  final ServiceFeatureGate _gate;

  /// The gate, so UI can listen for the flag turning off mid-session.
  ServiceFeatureGate get gate => _gate;

  /// Whether Report entries may be offered at all.
  bool get enabled => _gate.enabled;

  Future<ReportReceipt> report({
    required String idempotencyKey,
    required ReportTargetType targetType,
    required String targetId,
    required ReportReason reason,
    String note = '',
    Uint8List? messagePayload,
    List<pb.ReportedMessageEdit> messageEdits = const [],
  }) async {
    if (messagePayload != null &&
        (messagePayload.isEmpty || messagePayload.length > 8192)) {
      throw ArgumentError.value(
        messagePayload.length,
        'messagePayload.length',
        'must be 1 to 8192 bytes',
      );
    }
    final response = await _gate.run(
      () => _apiClient.moderation.reportContent(
        pb.ReportContentRequest(
          idempotencyKey: idempotencyKey,
          targetType: targetType,
          targetId: targetId,
          reason: reason,
          note: note,
          messagePayload: messagePayload,
          messageEdits: messageEdits,
        ),
      ),
    );
    return ReportReceipt(
      reportId: response.reportId,
      alreadyReported: response.alreadyReported,
    );
  }

  /// The caller's enforcements, newest first (at most 50). Never cached: the
  /// Account status page reads it each time it opens.
  Future<List<pb.Enforcement>> myEnforcements() async {
    final response = await _gate.runUnrecorded(
      () => _apiClient.moderation.getMyEnforcements(
        pb.GetMyEnforcementsRequest(),
      ),
    );
    return response.enforcements;
  }

  /// Appeals [enforcementId] once with [text]. The caller owns the
  /// idempotency key (one per text, reused on retry); never retried here.
  Future<pb.Enforcement> submitAppeal({
    required String enforcementId,
    required String text,
    required String idempotencyKey,
  }) async {
    final response = await _gate.runUnrecorded(
      () => _apiClient.moderation.submitAppeal(
        pb.SubmitAppealRequest(
          enforcementId: enforcementId,
          text: text,
          idempotencyKey: idempotencyKey,
        ),
      ),
    );
    return response.enforcement;
  }

  /// What happened to a post's label, newest first, with the challenge still
  /// open. One read per call, only when somebody asks (`content_challenges`).
  Future<GetPostModLogResponse> postLog(String postId) => _gate.runUnrecorded(
    () => _apiClient.challenges.getPostModLog(
      GetPostModLogRequest(postId: postId),
    ),
  );
}
