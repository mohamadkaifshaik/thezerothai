import 'package:connectrpc/connect.dart' as connect;

import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    show Timestamp;

import '../../../core/feature_flags/service_feature_gate.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/network/connect_error_mapper.dart';
import '../../../gen/dzeroth/beacons/v1/beacons.pb.dart' as pb;
import '../../../gen/dzeroth/location/v1/location.pb.dart'
    show AreaKind, AreaSummary;
import '../../location/domain/location_feature_flag.dart';
import '../../location/domain/location_models.dart';
import '../domain/beacons_feature_flag.dart';

/// The area on a plan or a Nearby answer; null for an empty one.
AreaRef? planAreaRef(AreaSummary area) => area.areaId.isEmpty
    ? null
    : AreaRef(
        id: area.areaId,
        name: area.name,
        type: area.kind == AreaKind.AREA_KIND_CITY
            ? AreaType.city
            : AreaType.area,
        cityId: area.cityId,
        cityName: area.cityName,
      );

/// What [BeaconsRepository.listHosted] answers.
class HostedPlans {
  const HostedPlans({required this.views, this.hosted = 0});

  final List<pb.BeaconView> views;
  final int hosted;
}

/// One page of [BeaconsRepository.listBeacons].
class BeaconsPage {
  const BeaconsPage({required this.views, this.nextPageToken = ''});

  final List<pb.BeaconView> views;
  final String nextPageToken;
  bool get hasMore => nextPageToken.isNotEmpty;
}

/// One page of [BeaconsRepository.listNearby]: the plans with where each sits
/// relative to the area, the resolved [area] and, on the first page only, the
/// K-anonymous [count].
class NearbyPage {
  const NearbyPage({
    required this.items,
    this.nextPageToken = '',
    this.area,
    this.count,
  });

  final List<pb.NearbyBeacon> items;
  final String nextPageToken;
  final AreaRef? area;
  final pb.NearbyCount? count;
  bool get hasMore => nextPageToken.isNotEmpty;
}

/// One page of [BeaconsRepository.listParticipants].
class ParticipantsPage {
  const ParticipantsPage({required this.participants, this.nextPageToken = ''});

  final List<pb.Participant> participants;
  final String nextPageToken;
  bool get hasMore => nextPageToken.isNotEmpty;
}

/// The only caller of `BeaconService` (docs/beacons-plan.md PR 6, PR 7).
///
/// - **Flag.** Every RPC needs `beacons` in `GetMe.enabled_features`
///   ([ServiceFeatureGate]): with it off no request is sent and a
///   [FeatureDisabledException] (`feature=beacons`) is thrown. A server
///   FEATURE_DISABLED is remembered by the gate until the next `GetMe`.
/// - **UNIMPLEMENTED** (an RPC the deployed server does not have) is read as
///   [FeatureDisabledException] `feature=beacons` ("not available yet"): not
///   reported, gate not tripped.
/// - **Errors are typed** by the shared mapper: [NotFoundException] (one
///   message for every cause: missing, hidden, blocked, not visible),
///   [CommunityForbiddenException] (FORBIDDEN by reason), [StateConflictException]
///   (FAILED_PRECONDITION by reason: full, ended, cancelled, ...),
///   [LimitReachedException] (`quota` = `beacons_open`), [RateLimitedException].
/// - **Mutations** take an `idempotencyKey` made once per user action by the
///   caller and reused on a retry (rule 4). Nothing is retried here.
/// - **Roles** and viewer actions are the server's (`BeaconView.viewer`);
///   this class derives none, and ENDED is never computed from the clock.
class BeaconsRepository {
  BeaconsRepository({
    required ApiClient apiClient,
    required ServiceFeatureGate gate,
  }) : _apiClient = apiClient,
       _gate = gate;

  final ApiClient _apiClient;
  final ServiceFeatureGate _gate;

  /// Whether the flag is on for the caller (and the server has not said
  /// otherwise since the last `GetMe`).
  bool get enabled => _gate.enabled;

  /// Upcoming OPEN and FULL plans of one audience, soonest first: the public
  /// audience when [communityId] is empty, else that community's. [limit] 0
  /// means the server default (20); max 50.
  ///
  /// [activity] keeps one activity (F29, filtered on the server, so a page
  /// is never emptied here); UNSPECIFIED is every activity and sends no
  /// filter, so that request is byte for byte the unfiltered one. A server
  /// from before F29 ignores the field: the caller drops other activities.
  /// [from] and [before] keep one window (`from <= start < before`), with the
  /// same caveat.
  Future<BeaconsPage> listBeacons({
    String communityId = '',
    int limit = 0,
    String pageToken = '',
    pb.BeaconActivity activity = pb.BeaconActivity.BEACON_ACTIVITY_UNSPECIFIED,
    DateTime? from,
    DateTime? before,
  }) async {
    final request = pb.ListBeaconsRequest(
      limit: limit,
      pageToken: pageToken,
      from: _stamp(from),
      before: _stamp(before),
    );
    if (communityId.isEmpty) {
      request.public = true;
    } else {
      request.communityId = communityId;
    }
    if (activity != pb.BeaconActivity.BEACON_ACTIVITY_UNSPECIFIED) {
      request.activity = activity;
    }
    final r = await _call(() => _apiClient.beacons.listBeacons(request));
    return BeaconsPage(views: r.views.toList(), nextPageToken: r.nextPageToken);
  }

  /// Public plans in one area (Explore Nearby): [areaId] empty is the
  /// caller's stored area (FAILED_PRECONDITION `area_not_set` when none, as a
  /// [StateConflictException]); [scope] UNSPECIFIED sends none (the server
  /// reads it as AREA). [activity], [from] and [before] as in [listBeacons];
  /// with an activity a page may be short while more follow. Needs `location` for the caller on the server (a
  /// [FeatureDisabledException] otherwise).
  Future<NearbyPage> listNearby({
    String areaId = '',
    pb.NearbyScope scope = pb.NearbyScope.NEARBY_SCOPE_UNSPECIFIED,
    int limit = 0,
    String pageToken = '',
    pb.BeaconActivity activity = pb.BeaconActivity.BEACON_ACTIVITY_UNSPECIFIED,
    DateTime? from,
    DateTime? before,
  }) async {
    final r = await _call(
      () => _apiClient.beacons.listNearbyBeacons(
        pb.ListNearbyBeaconsRequest(
          activity: activity == pb.BeaconActivity.BEACON_ACTIVITY_UNSPECIFIED
              ? null
              : activity,
          from: _stamp(from),
          before: _stamp(before),
          areaId: areaId,
          scope: scope,
          limit: limit,
          pageToken: pageToken,
        ),
      ),
    );
    return NearbyPage(
      items: r.items.toList(),
      nextPageToken: r.nextPageToken,
      area: r.hasArea() ? planAreaRef(r.area) : null,
      count: r.hasCount() ? r.count : null,
    );
  }

  Future<pb.BeaconView> getBeacon(String beaconId) async {
    final r = await _call(
      () =>
          _apiClient.beacons.getBeacon(pb.GetBeaconRequest(beaconId: beaconId)),
    );
    return r.view;
  }

  /// Sends [request] with [idempotencyKey] set (the cubit builds every other
  /// field). The server validates after trim and NFC.
  Future<pb.BeaconView> createBeacon({
    required String idempotencyKey,
    required pb.CreateBeaconRequest request,
  }) async {
    final sent = request.deepCopy()..idempotencyKey = idempotencyKey;
    final r = await _call(() => _apiClient.beacons.createBeacon(sent));
    return r.view;
  }

  /// Cancels one of the caller's OPEN or FULL plans; already cancelled is
  /// success on the server.
  Future<void> cancelBeacon({
    required String idempotencyKey,
    required String beaconId,
  }) {
    return _call(
      () => _apiClient.beacons.cancelBeacon(
        pb.CancelBeaconRequest(
          idempotencyKey: idempotencyKey,
          beaconId: beaconId,
        ),
      ),
    );
  }

  /// Saves a plan for the caller alone, or takes it off their list.
  Future<void> setSaved({
    required String idempotencyKey,
    required String beaconId,
    required bool saved,
  }) => _call(
    () => _apiClient.beacons.setBeaconSaved(
      pb.SetBeaconSavedRequest(
        idempotencyKey: idempotencyKey,
        beaconId: beaconId,
        saved: saved,
      ),
    ),
  );

  /// The caller's saved plans that have not ended, soonest first.
  Future<List<pb.BeaconView>> listSaved() async {
    final r = await _call(
      () => _apiClient.beacons.listSavedBeacons(pb.ListSavedBeaconsRequest()),
    );
    return r.views.toList();
  }

  /// The public plans [userId] hosts, to come or [past], and (to come only)
  /// how many they have hosted to the end.
  Future<HostedPlans> listHosted(String userId, {bool past = false}) async {
    final r = await _call(
      () => _apiClient.beacons.listHostedBeacons(
        pb.ListHostedBeaconsRequest(
          userId: userId,
          window: past
              ? pb.MyBeaconsWindow.MY_BEACONS_WINDOW_PAST
              : pb.MyBeaconsWindow.MY_BEACONS_WINDOW_UPCOMING,
        ),
      ),
    );
    return HostedPlans(views: r.views.toList(), hosted: r.hostedCount);
  }

  /// The caller's own plans: organised, requested or accepted (role), UPCOMING
  /// or PAST (window), as the server orders them. [limit] 0 means 20; max 50.
  Future<BeaconsPage> listMyBeacons({
    pb.MyBeaconsRole role = pb.MyBeaconsRole.MY_BEACONS_ROLE_ALL,
    pb.MyBeaconsWindow window = pb.MyBeaconsWindow.MY_BEACONS_WINDOW_UPCOMING,
    int limit = 0,
    String pageToken = '',
  }) async {
    final r = await _call(
      () => _apiClient.beacons.listMyBeacons(
        pb.ListMyBeaconsRequest(
          role: role,
          window: window,
          limit: limit,
          pageToken: pageToken,
        ),
      ),
    );
    return BeaconsPage(views: r.views.toList(), nextPageToken: r.nextPageToken);
  }

  /// ACCEPTED rows (organiser and accepted participants) or, for the organiser
  /// only, REQUESTED rows with their notes; oldest first.
  Future<ParticipantsPage> listParticipants({
    required String beaconId,
    required pb.ParticipantFilter filter,
    int limit = 0,
    String pageToken = '',
  }) async {
    final r = await _call(
      () => _apiClient.beacons.listParticipants(
        pb.ListParticipantsRequest(
          beaconId: beaconId,
          filter: filter,
          limit: limit,
          pageToken: pageToken,
        ),
      ),
    );
    return ParticipantsPage(
      participants: r.participants.toList(),
      nextPageToken: r.nextPageToken,
    );
  }

  /// Sends [request] with [idempotencyKey] set; the cubit sets only the
  /// optional fields that changed (presence is the server's diff).
  Future<pb.BeaconView> updateBeacon({
    required String idempotencyKey,
    required pb.UpdateBeaconRequest request,
  }) async {
    final sent = request.deepCopy()..idempotencyKey = idempotencyKey;
    final r = await _call(() => _apiClient.beacons.updateBeacon(sent));
    return r.view;
  }

  /// Ask to join an OPEN plan; the answer is the caller's new viewer state.
  Future<pb.ViewerState> requestToJoin({
    required String idempotencyKey,
    required String beaconId,
    String note = '',
  }) async {
    final r = await _call(
      () => _apiClient.beacons.requestToJoin(
        pb.RequestToJoinRequest(
          idempotencyKey: idempotencyKey,
          beaconId: beaconId,
          note: note,
        ),
      ),
    );
    return r.viewer;
  }

  Future<void> withdrawJoinRequest({
    required String idempotencyKey,
    required String beaconId,
  }) {
    return _call(
      () => _apiClient.beacons.withdrawJoinRequest(
        pb.WithdrawJoinRequestRequest(
          idempotencyKey: idempotencyKey,
          beaconId: beaconId,
        ),
      ),
    );
  }

  /// The organiser accepts or declines one REQUESTED row.
  Future<pb.BeaconView> respondToJoinRequest({
    required String idempotencyKey,
    required String beaconId,
    required String userId,
    required bool accept,
  }) async {
    final r = await _call(
      () => _apiClient.beacons.respondToJoinRequest(
        pb.RespondToJoinRequestRequest(
          idempotencyKey: idempotencyKey,
          beaconId: beaconId,
          userId: userId,
          response: accept
              ? pb.JoinResponse.JOIN_RESPONSE_ACCEPT
              : pb.JoinResponse.JOIN_RESPONSE_DECLINE,
        ),
      ),
    );
    return r.view;
  }

  Future<void> checkInBeacon({
    required String idempotencyKey,
    required String beaconId,
  }) async {
    await _call(
      () => _apiClient.beacons.checkInBeacon(
        pb.CheckInBeaconRequest(
          idempotencyKey: idempotencyKey,
          beaconId: beaconId,
        ),
      ),
    );
  }

  Future<void> leaveBeacon({
    required String idempotencyKey,
    required String beaconId,
  }) {
    return _call(
      () => _apiClient.beacons.leaveBeacon(
        pb.LeaveBeaconRequest(
          idempotencyKey: idempotencyKey,
          beaconId: beaconId,
        ),
      ),
    );
  }

  /// The organiser removes an ACCEPTED participant.
  Future<pb.BeaconView> removeParticipant({
    required String idempotencyKey,
    required String beaconId,
    required String userId,
  }) async {
    final r = await _call(
      () => _apiClient.beacons.removeParticipant(
        pb.RemoveParticipantRequest(
          idempotencyKey: idempotencyKey,
          beaconId: beaconId,
          userId: userId,
        ),
      ),
    );
    return r.view;
  }

  /// The plans the caller and [peerUserId] share (the desktop chat's "Shared
  /// plan" box; `chat_shared_plans`): each view carries the caller's own
  /// viewer state. [limit] 0 is the server's 3, above 10 is 10. The server
  /// may return fewer rows than [limit], or none, with a token set.
  Future<BeaconsPage> listSharedBeacons({
    required String peerUserId,
    int limit = 0,
    String pageToken = '',
  }) async {
    final r = await _call(
      () => _apiClient.beacons.listSharedBeacons(
        pb.ListSharedBeaconsRequest(
          peerUserId: peerUserId,
          limit: limit,
          pageToken: pageToken,
        ),
      ),
    );
    return BeaconsPage(views: r.views.toList(), nextPageToken: r.nextPageToken);
  }

  static Timestamp? _stamp(DateTime? time) =>
      time == null ? null : Timestamp.fromDateTime(time.toUtc());

  Future<T> _call<T>(Future<T> Function() call) async {
    final out = await _gate.run<_Out<T>>(() async {
      try {
        return _Out<T>(await call());
      } on connect.ConnectException catch (error) {
        if (error.code == connect.Code.unimplemented) return _Out<T>.notYet();
        // The `location` flag of the area RPCs is not the plans service's:
        // it must not switch Plans off for the session.
        final mapped = mapConnectError(error);
        if (mapped is FeatureDisabledException &&
            mapped.feature == kFeatureLocation) {
          return _Out<T>.locationOff(mapped);
        }
        rethrow;
      }
    });
    final off = out.locationOff;
    if (off != null) throw off;
    if (out.notYet) {
      throw const FeatureDisabledException(
        "Plans aren't available yet.",
        feature: kFeatureBeacons,
      );
    }
    return out.value as T;
  }
}

/// A call's answer, or "the server does not have this RPC yet".
class _Out<T> {
  _Out(this.value) : notYet = false, locationOff = null;
  _Out.notYet() : value = null, notYet = true, locationOff = null;
  _Out.locationOff(this.locationOff) : value = null, notYet = false;

  final T? value;
  final bool notYet;
  final FeatureDisabledException? locationOff;
}
