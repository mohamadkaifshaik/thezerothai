import 'package:connectrpc/connect.dart' as connect;

import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;

/// Talks to the account-lifecycle RPCs of `IdentityService`
/// (DeleteAccount, RequestAccountExport, GetAccountExport, EndOtherSessions,
/// ListSessions, EndSession).
///
/// Errors are converted to typed `AppException`s by [guardApiCall]
/// (`ReauthRequiredException`, `QuotaExceededException`,
/// `RateLimitedException`, `FeatureDisabledException`,
/// `DegradedModeException`, ...). The caller owns the idempotency key: one
/// key per user intent, reused on every retry of that intent.
///
/// Budget: exactly one RPC per call; this class never retries on its own.
class AccountRepository {
  AccountRepository({required ApiClient apiClient}) : _apiClient = apiClient;

  final ApiClient _apiClient;

  /// Marks the account for deletion. Returns when the server recorded
  /// `deletion_requested_at`.
  Future<DateTime?> deleteAccount({required String idempotencyKey}) async {
    final response = await guardApiCall(
      () => _apiClient.identity.deleteAccount(
        identity.DeleteAccountRequest(idempotencyKey: idempotencyKey),
      ),
    );
    return response.hasDeletionRequestedAt()
        ? response.deletionRequestedAt.toDateTime()
        : null;
  }

  /// Ends every other session of the account (the server's session cut,
  /// EndOtherSessions): after a password change. Needs a recent sign-in
  /// (`ReauthRequiredException` otherwise); `FeatureDisabledException` while
  /// `device_sign_out` is off for the caller.
  Future<void> endOtherSessions({
    identity.EndSessionsReason reason =
        identity.EndSessionsReason.END_SESSIONS_REASON_PASSWORD_CHANGED,
  }) async {
    await guardApiCall(
      () => _apiClient.identity.endOtherSessions(
        identity.EndOtherSessionsRequest(reason: reason),
      ),
    );
  }

  /// The request header [continueSession] sends (backend
  /// `identity.SessionWasHeader`).
  static const sessionWasHeader = 'x-dz-session-was';

  /// Tells the server that this device's session, just confirmed with a new
  /// sign-in, is the one that signed in at [signedInAt], so the device is not
  /// listed twice. Best effort: a failure only leaves the older line in the
  /// list until it is signed out or 90 days old.
  Future<void> continueSession(DateTime signedInAt) async {
    final was = signedInAt.millisecondsSinceEpoch ~/ 1000;
    final headers = connect.Headers()..[sessionWasHeader] = '$was';
    try {
      await guardApiCall(
        () => _apiClient.identity.getMe(
          identity.GetMeRequest(),
          headers: headers,
        ),
      );
    } on AppException {
      // Best effort.
    }
  }

  /// Where the account is signed in, this session first.
  Future<List<identity.AccountSession>> listSessions() async {
    final response = await guardApiCall(
      () => _apiClient.identity.listSessions(identity.ListSessionsRequest()),
    );
    return response.sessions;
  }

  /// Ends the other session [id]. Needs a recent sign-in, as
  /// [endOtherSessions].
  Future<void> endSession(String id) async {
    await guardApiCall(
      () => _apiClient.identity.endSession(
        identity.EndSessionRequest(sessionId: id),
      ),
    );
  }

  /// Starts a data export, or returns the one already running: the same key
  /// re-joins its export, and a new key gets the user's PENDING export if there
  /// is one, so the returned id may come from an earlier request.
  ///
  /// [zip] asks for the ZIP archive; the server serves JSON when the flag is
  /// off for the caller, and the response's format says which one it is.
  Future<AccountExport> requestExport({
    required String idempotencyKey,
    bool zip = false,
  }) async {
    final response = await guardApiCall(
      () => _apiClient.identity.requestAccountExport(
        identity.RequestAccountExportRequest(
          idempotencyKey: idempotencyKey,
          format: zip
              ? identity.ExportFormat.EXPORT_FORMAT_ZIP
              : identity.ExportFormat.EXPORT_FORMAT_JSON,
        ),
      ),
    );
    return AccountExport(
      exportId: response.exportId,
      status: response.status,
      isZip: response.format == identity.ExportFormat.EXPORT_FORMAT_ZIP,
    );
  }

  /// Polls one export. NOT_FOUND (unknown or expired id) surfaces as
  /// `NotFoundException`. The returned [AccountExport.downloadUrl] is a
  /// short-lived signed URL: never log it.
  Future<AccountExport> getExport({required String exportId}) async {
    final response = await guardApiCall(
      () => _apiClient.identity.getAccountExport(
        identity.GetAccountExportRequest(exportId: exportId),
      ),
    );
    return AccountExport(
      exportId: response.exportId,
      status: response.status,
      isZip: response.format == identity.ExportFormat.EXPORT_FORMAT_ZIP,
      downloadUrl: response.downloadUrl.isEmpty ? null : response.downloadUrl,
      downloadUrlExpiresAt: response.hasDownloadUrlExpiresAt()
          ? response.downloadUrlExpiresAt.toDateTime()
          : null,
      expiresAt: response.hasExpiresAt()
          ? response.expiresAt.toDateTime()
          : null,
    );
  }
}

/// Client view of an account export.
class AccountExport {
  const AccountExport({
    required this.exportId,
    required this.status,
    this.isZip = false,
    this.downloadUrl,
    this.downloadUrlExpiresAt,
    this.expiresAt,
  });

  final String exportId;
  final identity.ExportStatus status;

  /// The format accepted by the server, including when it reuses a saved job.
  final bool isZip;

  /// Signed, short-lived. Never log it.
  final String? downloadUrl;
  final DateTime? downloadUrlExpiresAt;
  final DateTime? expiresAt;

  @override
  String toString() => 'AccountExport($exportId, ${status.name})';
}
