import 'package:connectrpc/connect.dart' as connect;

import '../../../core/feature_flags/service_feature_gate.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as pb;

/// How long one GetCreatorInsights call may take before it fails as a
/// [NetworkException] (a stalled connection would otherwise leave the
/// skeleton up for good).
const kInsightsRequestTimeout = Duration(seconds: 15);

/// The only caller of `IdentityService.GetCreatorInsights`, behind the
/// `creator_insights` gate: with the flag off no request is sent and a
/// `FeatureDisabledException` is thrown. Errors are typed by the shared
/// mapper; nothing is retried here. A call that has not answered after
/// [timeout] fails as a [NetworkException], so the screen never waits forever.
class CreatorInsightsRepository {
  CreatorInsightsRepository({
    required ApiClient apiClient,
    required ServiceFeatureGate gate,
    this.timeout = kInsightsRequestTimeout,
  }) : _apiClient = apiClient,
       _gate = gate;

  final ApiClient _apiClient;
  final ServiceFeatureGate _gate;

  /// How long [load] waits for an answer, retries included.
  final Duration timeout;

  bool get enabled => _gate.enabled;

  /// The request header of a manual refresh: the server then skips an answer
  /// it cached for up to a minute (backend `identity.InsightsRefreshHeader`).
  static const refreshHeader = 'x-dz-refresh';

  /// The caller's insights over [windowDays] (1 to 28) and the same number of
  /// days before. [refresh] marks a manual refresh (pull to refresh, Retry),
  /// so the answer is not one the server kept from the last minute.
  Future<pb.GetCreatorInsightsResponse> load({
    int windowDays = 28,
    bool refresh = false,
  }) {
    return _gate.run(() {
      // Cancelled at the deadline, so a request still in the HTTP client is
      // dropped instead of finishing in the background.
      final signal = connect.CancelableSignal();
      return _apiClient.identity
          .getCreatorInsights(
            pb.GetCreatorInsightsRequest(windowDays: windowDays),
            signal: signal,
            headers: refresh
                ? (connect.Headers()..[refreshHeader] = '1')
                : null,
          )
          .timeout(
            timeout,
            onTimeout: () {
              signal.cancel();
              throw const NetworkException(
                'Creator insights did not answer in time.',
              );
            },
          );
    });
  }
}
