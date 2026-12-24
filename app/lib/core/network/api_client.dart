import 'package:connectrpc/connect.dart' as connect;
import 'package:connectrpc/protobuf.dart' show ProtoCodec;
import 'package:connectrpc/protocol/connect.dart' as protocol_connect;

import '../../gen/dzeroth/communities/v1/communities.connect.client.dart';
import '../../gen/dzeroth/articles/v1/articles.connect.client.dart';
import '../../gen/dzeroth/engagement/v1/engagement.connect.client.dart';
import '../../gen/dzeroth/graph/v1/graph.connect.client.dart';
import '../../gen/dzeroth/identity/v1/identity.connect.client.dart';
import '../../gen/dzeroth/media/v1/media.connect.client.dart';
import '../../gen/dzeroth/messaging/v1/messaging.connect.client.dart';
import '../../gen/dzeroth/moderation/v1/challenges.connect.client.dart';
import '../../gen/dzeroth/moderation/v1/moderation.connect.client.dart';
import '../../gen/dzeroth/notifications/v1/notifications.connect.client.dart';
import '../../gen/dzeroth/posts/v1/posts.connect.client.dart';
import '../../gen/dzeroth/search/v1/search.connect.client.dart';
import '../../gen/dzeroth/lists/v1/lists.connect.client.dart';
import '../../gen/dzeroth/timeline/v1/timeline.connect.client.dart';
import '../../gen/dzeroth/beacons/v1/beacons.connect.client.dart';
import '../../gen/dzeroth/billing/v1/billing.connect.client.dart';
import '../../gen/dzeroth/location/v1/location.connect.client.dart';
import '../../gen/dzeroth/keys/v1/keys.connect.client.dart';
import '../../gen/dzeroth/rankings/v1/rankings.connect.client.dart';
import '../../gen/dzeroth/stories/v1/stories.connect.client.dart';
import 'app_exception.dart';
import 'auth_token_provider.dart';
import 'connect_error_mapper.dart';
import 'http_client_factory.dart';
import 'interceptors.dart';
import 'request_session.dart';
import 'session_ended.dart';

/// Single Connect-RPC client for the whole app (project rule: "one `ApiClient`
/// with Firebase ID token + App Check token, retry with backoff, request
/// IDs"). Feature repositories depend on this, never on `connectrpc` or
/// `dart:io`/`fetch` directly.
///
/// [sessionUid] (required) binds every call at transport entry to the account
/// signed in when the request enters the interceptor chain: a call whose
/// account changed before it was sent is refused, never sent under the next
/// account (see [AuthHeadersInterceptor]). Awaits before the RPC is issued
/// are the screens' to bind (#788).
class ApiClient {
  ApiClient({
    required String baseUrl,
    required AuthTokenProvider authTokens,
    required AppCheckTokenProvider appCheckTokens,
    void Function()? onServicePaused,
    required SessionUidReader sessionUid,
    connect.HttpClient? httpClient,
  }) : _transport = protocol_connect.Transport(
         baseUrl: baseUrl,
         codec: const ProtoCodec(),
         httpClient: httpClient ?? createPlatformHttpClient(),
         interceptors: [
           if (onServicePaused != null)
             ServicePausedInterceptor(onServicePaused).call,
           const RequestMetadataInterceptor().call,
           // Outside the session retry and RetryInterceptor: one deadline
           // covers every attempt of a call.
           const DeadlineInterceptor().call,
           // Outside AuthHeadersInterceptor: its one retry of a
           // SESSION_ENDED call fetches the refreshed token again.
           SessionEndedInterceptor(authTokens, sessionUid).call,
           AuthHeadersInterceptor(
             authTokens,
             appCheckTokens,
             sessionUid: sessionUid,
           ).call,
           const RetryInterceptor().call,
           // Innermost: re-checks the session binding before every attempt.
           RequestSessionGuard(sessionUid).call,
         ],
       );

  /// Test-only constructor that injects a pre-built transport (e.g. a fake
  /// or a transport pointed at the Firebase emulator/local API) instead of
  /// building the platform HTTP client.
  ApiClient.withTransport(connect.Transport transport) : _transport = transport;

  final connect.Transport _transport;

  late final identity = IdentityServiceClient(_transport);
  late final graph = GraphServiceClient(_transport);
  late final media = MediaServiceClient(_transport);
  late final posts = PostServiceClient(_transport);
  late final articles = ArticleServiceClient(_transport);
  late final timeline = TimelineServiceClient(_transport);
  late final notifications = NotificationServiceClient(_transport);
  late final moderation = ModerationServiceClient(_transport);
  late final challenges = ChallengeServiceClient(_transport);

  /// The moderator console. Only `ModerationAdminRepository` calls it; the
  /// server checks the caller's staff role on every call.
  late final moderationAdmin = ModerationAdminServiceClient(_transport);
  late final engagement = EngagementServiceClient(_transport);

  /// Direct messages. Only `MessagingRepository` calls it.
  late final messaging = MessagingServiceClient(_transport);

  /// Search, hashtag results and trends. Only `SearchRepository`
  /// calls it.
  late final search = SearchServiceClient(_transport);

  /// Lists. Only `ListsRepository` calls it.
  late final lists = ListServiceClient(_transport);

  /// Communities. Only `CommunitiesRepository` calls it.
  late final communities = CommunityServiceClient(_transport);

  /// Beacons ("Plans"). Only `BeaconsRepository` calls it.
  late final beacons = BeaconServiceClient(_transport);
  late final billing = BillingServiceClient(_transport);

  /// Chosen area and consent. Only `LocationRepository` calls it.
  late final location = LocationServiceClient(_transport);

  /// E2EE key directory. Only the encryption key repository calls it.
  late final keys = KeyServiceClient(_transport);

  /// Regional influencer rankings. Only `RankingsRepository` calls it.
  late final rankings = RankingServiceClient(_transport);

  /// Full Story context timelines. Only `StoriesRepository` calls it.
  late final stories = StoryServiceClient(_transport);
}

/// Runs [call], converting any thrown error into a typed [AppException].
/// Every repository method that talks to the API should be wrapped in this.
Future<T> guardApiCall<T>(Future<T> Function() call) async {
  try {
    return await call();
  } on AppException {
    rethrow;
  } catch (error) {
    throw mapConnectError(error);
  }
}
