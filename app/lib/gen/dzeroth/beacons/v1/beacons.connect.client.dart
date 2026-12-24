//
//  Generated code. Do not modify.
//  source: dzeroth/beacons/v1/beacons.proto
//

import "package:connectrpc/connect.dart" as connect;
import "beacons.pb.dart" as dzerothbeaconsv1beacons;
import "beacons.connect.spec.dart" as specs;

extension type BeaconServiceClient (connect.Transport _transport) {
  /// Create a beacon organised by the caller. audience: community_id (the caller must be a JOINED member) or
  /// public = true; neither or both => VALIDATION "audience". activity != UNSPECIFIED; start_at in [now + 5 min,
  /// now + 30 d]; duration_minutes 15-240; open_spots 1..BEACONS_MAX_OPEN_SPOTS; cost and chat_preference !=
  /// UNSPECIFIED. Text rules in the header. One transaction: idempotency doc, a count() of the caller's OPEN/FULL
  /// beacons (LIMIT_REACHED "beacons_open" at 5), the beacon doc with a fresh Snowflake id (status OPEN,
  /// accepted_count 0, eligibility EVERYONE) and the caller's beaconMemberships row (role ORGANISER).
  Future<dzerothbeaconsv1beacons.CreateBeaconResponse> createBeacon(
    dzerothbeaconsv1beacons.CreateBeaconRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.createBeacon,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Change title, details, venue, open_spots, start_at, duration_minutes or cost of one of the caller's OPEN or FULL
  /// beacons (any other caller => FORBIDDEN "not_organiser"). open_spots may not go below accepted_count (VALIDATION
  /// "open_spots"); raising it turns FULL back into OPEN, lowering it to accepted_count turns OPEN into FULL.
  /// start_at, duration_minutes and cost follow the CreateBeacon rules (start_at in [now + 5 min, now + 30 d],
  /// duration_minutes 15-240, cost != UNSPECIFIED; else VALIDATION naming the field, before any lookup) and can only
  /// change before the beacon starts (now < the stored start_at, else FAILED_PRECONDITION "started"; resending the
  /// stored value is not a change). A new start_at or duration moves end, the TTL (expireAt) of the beacon and of every
  /// participant row, and start/end of every membership row, in the one transaction (at most 200 participant rows, else
  /// LIMIT_REACHED "beacon_edit_rows"). A change of any of the three keeps every participant as they are (accepted
  /// people stay and may LeaveBeacon) and notifies the ACCEPTED participants once per edit
  /// (NOTIFICATION_TYPE_BEACON_UPDATED). The audience may only be widened (F28b, widen only): the order is community <
  /// public, so the one move is a community beacon made public (public = true). Every community is PUBLIC to read (F6),
  /// so this exposes no community content, and everyone who could see the beacon (JOINED members, participants) still
  /// can. Resending the stored audience is not a change. Moving a public beacon into a community => VALIDATION "audience",
  /// metadata["reason"] = "audience_narrowing"; into another community => "audience_incompatible"; both against the stored
  /// audience in the transaction, nothing written. Widening needs the organiser to pass the community write gate of
  /// RequestToJoin on the stored community (FEATURE_COMMUNITIES not globally off, JOINED, else FORBIDDEN "not_member";
  /// SUSPENDED => NOT_FOUND; ARCHIVED => COMMUNITY_STATE "community_archived"), so a plan cannot leave a community that
  /// suspended, archived or banned its organiser (cancelling stays open to the organiser in every case). It is
  /// allowed while the beacon is OPEN or FULL, also after it started (people may still ask to join), rewrites the
  /// audience of every membership row in the same transaction (the "beacon_edit_rows" bound) and sends no notification:
  /// nobody loses access and nothing about the plan itself changes. A request that changes nothing writes only the
  /// idempotency doc.
  Future<dzerothbeaconsv1beacons.UpdateBeaconResponse> updateBeacon(
    dzerothbeaconsv1beacons.UpdateBeaconRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.updateBeacon,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Cancel one of the caller's OPEN or FULL beacons: status CANCELLED on the beacon only. Participant and membership
  /// rows are pointers and read the beacon's status (GetBeacon, ListMyBeacons), so nothing fans out. Participants are
  /// notified (NOTIFICATION_TYPE_BEACON_CANCELLED). Already CANCELLED => success with the idempotency doc only.
  Future<dzerothbeaconsv1beacons.CancelBeaconResponse> cancelBeacon(
    dzerothbeaconsv1beacons.CancelBeaconRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.cancelBeacon,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// One beacon as the caller may see it (audience, blocks and hidden applied; header). The organiser row is live
  /// (identity directory, 60 s); the viewer state is computed from the caller's participant row (1 read).
  Future<dzerothbeaconsv1beacons.GetBeaconResponse> getBeacon(
    dzerothbeaconsv1beacons.GetBeaconRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.getBeacon,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// OPEN and FULL beacons of one audience whose start_at >= max(from, now - 30 min) and that have not ended, soonest first, optionally of one
  /// activity (UNSPECIFIED = every activity; a value outside the enum => VALIDATION "activity", before any lookup).
  /// Hidden beacons and beacons across a block with the caller are dropped (the caller's graph snapshot, 60 s). A
  /// community audience needs the caller JOINED (FORBIDDEN "not_member"). limit is clamped (0 = 20, above 50 = 50);
  /// page_token is an opaque signed cursor bound to the caller, the audience and the activity filter, VALIDATION
  /// "page_token" when invalid, expired or issued for another filter.
  Future<dzerothbeaconsv1beacons.ListBeaconsResponse> listBeacons(
    dzerothbeaconsv1beacons.ListBeaconsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.listBeacons,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The caller's own beacons: organised, requested or accepted (role filter), UPCOMING (start_at + duration >= now,
  /// soonest first) or PAST (most recent first), from users/{uid}/beaconMemberships. A CANCELLED beacon keeps its window
  /// and renders status CANCELLED. Rows that ended in DECLINED, WITHDRAWN, LEFT or REMOVED, rows whose beacon is gone or
  /// hidden, and rows across a block with the organiser are left out (a page may be short while next_page_token is
  /// set). limit is clamped (0 = 20, above 50 = 50).
  Future<dzerothbeaconsv1beacons.ListMyBeaconsResponse> listMyBeacons(
    dzerothbeaconsv1beacons.ListMyBeaconsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.listMyBeacons,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Ask to join an OPEN beacon the caller may see. The organiser may not join their own beacon
  /// (FAILED_PRECONDITION "organiser"). note 0-140 code points; it is trimmed, so whitespace only is empty. With
  /// FEATURE_BEACON_QUICK_JOIN on for the caller an empty note is accepted only when the organiser follows the caller
  /// (ViewerState.quick_join_allowed); otherwise FAILED_PRECONDITION "note_required", checked after the idempotency
  /// lookup (a same-key retry replays its stored answer) and after the full, already_requested and accepted checks, only
  /// when a new request would be written. With the flag off the note stays optional. A REQUESTED row
  /// already there => FAILED_PRECONDITION "already_requested"; an ACCEPTED one => success with the idempotency doc
  /// only; a DECLINED, WITHDRAWN, LEFT or REMOVED row may request again. At
  /// BEACONS_MAX_PENDING_REQUESTS (10) REQUESTED rows for the caller => LIMIT_REACHED "beacon_requests_pending". A
  /// FULL beacon => FAILED_PRECONDITION "full". The organiser is notified (NOTIFICATION_TYPE_BEACON_REQUEST).
  Future<dzerothbeaconsv1beacons.RequestToJoinResponse> requestToJoin(
    dzerothbeaconsv1beacons.RequestToJoinRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.requestToJoin,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Withdraw the caller's REQUESTED row (state WITHDRAWN), on a live, ENDED or CANCELLED beacon alike, so a stale
  /// request can always be cleared (it stops counting toward beacon_requests_pending once its beacon ended anyway). The
  /// only gate is the caller's own row: a block, a hidden beacon or a community the caller left never prevents it. No
  /// row => NOT_FOUND (the one message above); any other state => FAILED_PRECONDITION "not_requested".
  Future<dzerothbeaconsv1beacons.WithdrawJoinRequestResponse> withdrawJoinRequest(
    dzerothbeaconsv1beacons.WithdrawJoinRequestRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.withdrawJoinRequest,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The organiser accepts or declines one REQUESTED row (any other caller => FORBIDDEN "not_organiser"; a row in any
  /// other state => FAILED_PRECONDITION "not_requested"). ACCEPT runs in one transaction with the beacon doc: when
  /// accepted_count == open_spots the answer is FAILED_PRECONDITION "full" and nothing is written; otherwise the row
  /// becomes ACCEPTED, accepted_count grows and the beacon turns FULL when it reaches open_spots. The requester is
  /// notified on ACCEPT only (NOTIFICATION_TYPE_BEACON_ACCEPTED).
  Future<dzerothbeaconsv1beacons.RespondToJoinRequestResponse> respondToJoinRequest(
    dzerothbeaconsv1beacons.RespondToJoinRequestRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.respondToJoinRequest,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Leave a beacon the caller is ACCEPTED on (state LEFT; accepted_count shrinks and a FULL beacon turns OPEN).
  /// Always allowed, never needs approval: the only gate is the caller's own row (a block, a hidden beacon or a
  /// community the caller left never prevents it). No row => NOT_FOUND (the one message above, even on an ENDED or
  /// CANCELLED beacon); ENDED or CANCELLED => "ended" | "cancelled"; not ACCEPTED => FAILED_PRECONDITION
  /// "not_participant".
  Future<dzerothbeaconsv1beacons.LeaveBeaconResponse> leaveBeacon(
    dzerothbeaconsv1beacons.LeaveBeaconRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.leaveBeacon,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The organiser removes an ACCEPTED participant (state REMOVED; same count rules as LeaveBeacon). Any other caller
  /// => FORBIDDEN "not_organiser"; not ACCEPTED => FAILED_PRECONDITION "not_participant".
  Future<dzerothbeaconsv1beacons.RemoveParticipantResponse> removeParticipant(
    dzerothbeaconsv1beacons.RemoveParticipantRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.removeParticipant,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// ACCEPTED participants (visible to the organiser and to ACCEPTED participants; anyone else => NOT_FOUND) or, for
  /// the organiser only, REQUESTED rows with their notes (anyone else => FORBIDDEN "not_organiser"). Live rows
  /// (identity directory, 60 s), oldest first. A participant does not see peers across a block in either direction
  /// (the organiser sees everyone), so a page may hold fewer rows than accepted_count. limit is clamped (0 = 20, above
  /// 50 = 50).
  Future<dzerothbeaconsv1beacons.ListParticipantsResponse> listParticipants(
    dzerothbeaconsv1beacons.ListParticipantsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.listParticipants,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The upcoming (OPEN or FULL, not yet ended) beacons that the caller and peer_user_id are both in (as organiser or
  /// ACCEPTED participant), soonest first, for the "plans you share" strip of a chat. Needs FEATURE_CHAT_SHARED_PLANS on
  /// for the caller (else FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = "chat_shared_plans", before any
  /// lookup) and FEATURE_BEACONS not globally off. A block in either direction with the peer, an unknown or non-ACTIVE
  /// peer, or no shared plan is an empty page (never an error, so nothing leaks). A beacon hidden by the platform and one
  /// whose organiser has a block with the caller are dropped as in ListMyBeacons; a community beacon is returned only
  /// while BOTH users are still JOINED members of its community (a viewer or peer who left or was banned drops it). The
  /// peer_user_id must be a valid user id and not the caller's (VALIDATION "peer_user_id"). limit is clamped (0 = 3, above
  /// 10 = 10). Each call examines at most 10 of the caller's upcoming memberships (soonest first) and answers the shared
  /// ones among them, so a page may hold fewer than limit rows, or none, while next_page_token is set; page_token is an
  /// opaque signed cursor bound to the caller and the peer, VALIDATION "page_token" when invalid or expired. Shares the
  /// RATE_LIMIT_BEACONS_READ_PER_MIN bucket.
  Future<dzerothbeaconsv1beacons.ListSharedBeaconsResponse> listSharedBeacons(
    dzerothbeaconsv1beacons.ListSharedBeaconsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.listSharedBeacons,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Public OPEN and FULL beacons whose start_at >= now - 30 min and that have not ended, in one area, soonest first (Explore Nearby; place-based: the
  /// match is on the plan's organiser-chosen area, never on a person).
  ///   - NEARBY_SCOPE_AREA (the default): the area's beacons plus those of its catalogue neighbours.
  ///   - NEARBY_SCOPE_CITY: every beacon in the area's city. A CITY-kind area always uses this scope, whatever was sent.
  /// A plan tagged with a city (not a neighbourhood) is in that city's results only, so a neighbourhood sees it under
  /// NEARBY_SCOPE_CITY. Community beacons are never listed (a widened one, F28b, is public and is).
  /// area_id: empty means the caller's stored area (LocationService; a retired one follows its successor chain;
  /// FAILED_PRECONDITION "area_not_set" when none, or when a retired one has no successor); otherwise a catalogue
  /// id, retired included as is (malformed or unknown => VALIDATION "area_id", the value never echoed), so
  /// a user may browse an area without storing it. A scope outside the enum => VALIDATION "scope".
  /// Blocks and hidden apply as in ListBeacons (dropped rows; a page may be short while next_page_token is set).
  /// Needs FEATURE_BEACONS not globally off and FEATURE_LOCATION on for the caller (FEATURE_DISABLED names the flag),
  /// before any lookup. limit is clamped (0 = 20, above 50 = 50). page_token is signed and bound to the caller, the
  /// resolved area and the scope (VALIDATION "page_token" otherwise). The first page carries count (K-anonymity: a number
  /// only at >= LOCATION_NEARBY_K_MIN, 5; "few" below). Read budget: about 46 reads at limit 20 (the stored area, the
  /// page, one count aggregation on a first page that does not hold the whole result, the viewer states and the cached
  /// graph); with an activity, up to 204 rows are read to fill the page. If the backing Firestore index is not ready the answer is an empty first page with no count, never an
  /// error. Rate limit: RATE_LIMIT_BEACONS_READ_PER_MIN.
  Future<dzerothbeaconsv1beacons.ListNearbyBeaconsResponse> listNearbyBeacons(
    dzerothbeaconsv1beacons.ListNearbyBeaconsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.listNearbyBeacons,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// How many public plans every place of the area catalogue has, for the area picker: a CITY's own whole city, an AREA with
  /// its neighbours, the same plans ListNearbyBeacons finds with no filter. Needs FEATURE_LOCATION on for the caller, as
  /// ListNearbyBeacons. K-anonymous (NearbyCount); a number of 20 or more is rounded to tens (render as "about"). The answer
  /// is the same for everyone and up to 10 minutes old: it is counted before blocks and hidden plans are applied, so an area
  /// that reads "a few" can list nothing for this caller.
  Future<dzerothbeaconsv1beacons.ListAreaPlanCountsResponse> listAreaPlanCounts(
    dzerothbeaconsv1beacons.ListAreaPlanCountsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.listAreaPlanCounts,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The public plans one user hosts, for their profile and for the host of a plan: UPCOMING (soonest first) with how many
  /// they have hosted, or PAST (most recent first, the last 30 days: older plans are deleted). Community plans are never
  /// listed or counted here, not even for their members or for the host. user_id may be the caller. A user who is missing,
  /// not ACTIVE, or across a block with the caller => NOT_FOUND; a muted host is listed (this is their own page). A
  /// cancelled or hidden plan is neither listed nor counted.
  Future<dzerothbeaconsv1beacons.ListHostedBeaconsResponse> listHostedBeacons(
    dzerothbeaconsv1beacons.ListHostedBeaconsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.listHostedBeacons,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Accepted participant checks in during the plan window ([start_at - 15m, end_at + 60m]).
  /// Idempotent per attendee per beacon; awards verified check-in points to the organiser's ranking score.
  Future<dzerothbeaconsv1beacons.CheckInBeaconResponse> checkInBeacon(
    dzerothbeaconsv1beacons.CheckInBeaconRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.checkInBeacon,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Saves a beacon for later, or takes it off (saved = false). Private to the caller: nobody else can list, count or
  /// learn of it, and the organiser is not told. Saving needs the caller to see the beacon (GetBeacon's rules, NOT_FOUND
  /// / FORBIDDEN "not_member") and works on their own plans too; taking off works for a beacon that is gone or no longer
  /// theirs to see. Saving a saved beacon, or taking off one that is not, succeeds and changes nothing. At most 100
  /// saved beacons => FAILED_PRECONDITION + LIMIT_REACHED metadata["limit"] = "saved_beacons"; those that ended more than
  /// 30 days ago make room by themselves. Shares the RATE_LIMIT_BEACONS_ACTION_PER_MIN bucket.
  Future<dzerothbeaconsv1beacons.SetBeaconSavedResponse> setBeaconSaved(
    dzerothbeaconsv1beacons.SetBeaconSavedRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.setBeaconSaved,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The caller's saved beacons that have not ended (OPEN or FULL), soonest first, at most 100. One the caller may no
  /// longer see (hidden, a block, a community they left) and one that was cancelled or deleted is left out.
  Future<dzerothbeaconsv1beacons.ListSavedBeaconsResponse> listSavedBeacons(
    dzerothbeaconsv1beacons.ListSavedBeaconsRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.BeaconService.listSavedBeacons,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
}
