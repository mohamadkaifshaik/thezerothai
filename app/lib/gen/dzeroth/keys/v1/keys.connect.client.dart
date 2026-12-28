//
//  Generated code. Do not modify.
//  source: dzeroth/keys/v1/keys.proto
//

import "package:connectrpc/connect.dart" as connect;
import "keys.pb.dart" as dzerothkeysv1keys;
import "keys.connect.spec.dart" as specs;

extension type KeyServiceClient (connect.Transport _transport) {
  /// Publish the caller's encryption device. Needs the flag on for the caller. Naturally idempotent by device_id:
  /// same id and same key => refreshes last_seen_at (at most once per 24 h; call it periodically, see the header) and
  /// returns the device; same id with a different key => INVALID_ARGUMENT + VALIDATION "signature_public_key" (the
  /// stored key is kept); a sixth device => FAILED_PRECONDITION + LIMIT_REACHED "key_devices" (never evicts); an id
  /// removed with reason REMOTE (marked) => FAILED_PRECONDITION + DEVICE_REMOVED, decided before the device count, so a
  /// marked id never learns about the cap; an existing device document under a mark (one an older server re-created) is
  /// refused the same way and marked as being removed in the same transaction. Validation: device_id and
  /// signature_public_key as in the header, idempotency_key format. One transaction: 2 reads (the device document and
  /// the mark); for a new id also a query of at most 6 device documents; at most 1 write. At the cap, when some of the
  /// counted device documents are REMOTE removals that stopped before deleting them (no list shows them), the server
  /// finishes those removals (each as RemoveKeyDevice's sweep and delete; no sign-in needed, the ids stay marked) and
  /// runs the transaction once more; if the cap is still full the answer is LIMIT_REACHED.
  Future<dzerothkeysv1keys.RegisterKeyDeviceResponse> registerKeyDevice(
    dzerothkeysv1keys.RegisterKeyDeviceRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.KeyService.registerKeyDevice,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The caller's devices, at most 5, oldest first; inactive ones (not seen for 30 days) are included, flagged by
  /// last_seen_at and KeyDevice.inactive. Needs the flag only not globally off. Query of at most 5 device documents
  /// (Limit 5). No cursor: the device limit caps the list at 5.
  Future<dzerothkeysv1keys.ListMyKeyDevicesResponse> listMyKeyDevices(
    dzerothkeysv1keys.ListMyKeyDevicesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.KeyService.listMyKeyDevices,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Remove one of the caller's devices together with its key package pool and its last-resort package. A missing
  /// device is success (idempotent); pool documents left under a missing device are deleted too. Needs the flag only
  /// not globally off. Validation: device_id format, idempotency_key format. Not one atomic write: the pool is deleted
  /// first, in pages of at most 100 documents, then one transaction deletes the device document only when its pool is
  /// empty. The pool never holds more than 100 (UploadKeyPackages enforces that), so one page normally suffices; if
  /// uploads keep refilling the pool, the sweep repeats for at most 5 rounds and then answers UNAVAILABLE (retry). A
  /// failed or timed-out call may already have deleted some pool documents; retrying finishes the removal.
  /// reason (see RemoveReason): SIGN_OUT and UNSPECIFIED remove only, as above, and remember nothing. REMOTE first runs
  /// one transaction that reads the device document and the mark (2 reads) and decides on them: unless this is a retry
  /// (the mark exists and the device document is gone or already being removed) it needs a recent sign-in
  /// (REAUTH_REQUIRED, nothing written); then it writes the mark (create, when absent) and the device's removedAt (when
  /// the document exists and lacks it), at most 2 writes, before the pool sweep and the delete above. From that
  /// transaction on the device is skipped by every read and claim (a claim already past its device read can still take
  /// one package, see ClaimKeyPackages), and RegisterKeyDevice and UploadKeyPackages refuse the id with DEVICE_REMOVED.
  /// With FEATURE_DEVICE_SIGN_OUT on for the caller the mark also records the session cut (see REMOVE_REASON_REMOTE),
  /// and before the sweep the server writes the cut on the account (1 read, at most 1 write) and then notes it done on
  /// the mark (1 write). RemoveKeyDeviceResponse.other_sessions_ended says whether the cut was made.
  Future<dzerothkeysv1keys.RemoveKeyDeviceResponse> removeKeyDevice(
    dzerothkeysv1keys.RemoveKeyDeviceRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.KeyService.removeKeyDevice,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Add key packages to a registered device's pool and optionally replace its last-resort package. Needs the flag on
  /// for the caller. Naturally idempotent: a key package's document id is derived from its bytes, so a replay stores
  /// nothing twice while the packages are still in the pool, and duplicates within one request are stored once. A
  /// replay after a claim can re-add a package that was already handed out (the server does not remember consumed
  /// packages), so clients must tolerate a Welcome built on a consumed package and should follow a retried upload with
  /// fresh packages. The pool holds at most 100: packages beyond the free space are dropped: when the pool is full the
  /// oldest stay and the new packages are not stored (the response carries the resulting count, which can be
  /// momentarily higher than the pool if a claim runs concurrently). An empty
  /// last_resort_key_package means none sent: the stored one is kept. A device id removed with reason REMOTE =>
  /// FAILED_PRECONDITION + DEVICE_REMOVED; any other unknown device => NOT_FOUND (one more read, the mark, decides
  /// between the two). Neither key packages nor a last-resort package => VALIDATION "key_packages". Marks the device
  /// seen (at most once per 24 h). One transaction: 1 device read + at most 100 reads (1 mark read instead when the
  /// device is missing), at most 101 writes.
  Future<dzerothkeysv1keys.UploadKeyPackagesResponse> uploadKeyPackages(
    dzerothkeysv1keys.UploadKeyPackagesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.KeyService.uploadKeyPackages,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Devices of up to 10 users. Needs the flag only not globally off. Validation (1-10 user_ids, each a well-formed
  /// user id, no duplicates, the caller's own id twice included, else VALIDATION "user_ids") and the send-rules check
  /// for every id come first: for each target other than the caller, the caller must be allowed to
  /// message the target by the messaging send rules; an unknown or non-ACTIVE user, a block in either direction and any
  /// other refusal answer ONE byte-identical FAILED_PRECONDITION + CANNOT_MESSAGE, and one refused target fails the
  /// whole call with that single CANNOT_MESSAGE (no partial result). Then, per target other than the caller: devices
  /// are returned when the caller and the target both have the flag on, or the two share an accepted encrypted
  /// conversation (computed by the server from the two raw uids; the conversation read may be up to 60 s stale);
  /// otherwise the answer is an empty success, also for a caller whose flag is off (never FEATURE_DISABLED unless the
  /// flag is globally off). For a pair that shares an accepted encrypted conversation every registered device is
  /// returned, each carrying its inactive flag; otherwise active devices only, oldest first. A conversation that is
  /// still a message request (not accepted) does not count: both sides get the ordinary rule. The caller's own id returns the caller's
  /// active devices only when the caller's flag is on, else none (use ListMyKeyDevices). For other users only device_id,
  /// signature_public_key and inactive are returned: created_at and last_seen_at are absent, key_package_count is 0
  /// and has_last_resort is false. The caller's own devices carry every field. Reads: for each target other than the
  /// caller, the send-rules check reads at most 4 documents, all cache-first (the caller's graph, the target's profile
  /// and, only when the target accepts messages from accounts they follow, one follow edge and the conversation), plus
  /// the target's graph when the caller has been blocked by so many accounts that their own list is truncated (then
  /// at most 5), plus one conversation read per other target (served from a copy at most 60 s old when the conversation
  /// exists; a Firestore read whenever no conversation exists); then at most 10 queries of at most 5 devices (the
  /// caller and each target whose devices are returned: nothing is read for a refused or empty-success target). A
  /// failed read is an error, never an empty list. No writes.
  Future<dzerothkeysv1keys.GetKeyDevicesResponse> getKeyDevices(
    dzerothkeysv1keys.GetKeyDevicesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.KeyService.getKeyDevices,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Claim one key package per active device of user_id, devices oldest first. Needs the flag on for the caller. Same
  /// send-rules check and the same single CANNOT_MESSAGE refusal as GetKeyDevices; a target with the flag off is an
  /// empty success, and a flag-off caller cannot claim (FEATURE_DISABLED), so a flag-off target or caller can neither
  /// be claimed for nor claim; a malformed user_id is VALIDATION "user_id". The response carries conversation_id (see
  /// ClaimKeyPackagesResponse). For each active device the server consumes one
  /// one-time package (which one is unspecified), else returns the device's last-resort package (last_resort = true,
  /// not consumed), else has_key_package = false. Under heavy contention on one device the last-resort package (or
  /// has_key_package = false) may be returned although one-time packages remain; contention is never an error. A
  /// returned last-resort package may be one the device replaced a moment earlier (a stale read in a millisecond
  /// window); the receiving device may then be unable to use it, and the sender should claim again.
  /// There is no transaction: per device, one atomic write deletes one one-time package and decrements the count. Not
  /// atomic across devices. Reads without contention: at most 15 (1 query of at most 5 devices + 1 or 2 pool queries of
  /// at most 1 document per device); with contention at most 110 (at most 10 picks per device, 2 pool queries each, plus
  /// 1 device read); plus the send-rules check's at most 4 (5, see GetKeyDevices) for another user. At most 10
  /// committed writes.
  /// The removal window (accepted, security audit L1): the device list is read once, before the packages are taken,
  /// and the package write does not check for a removal. A RemoveKeyDevice with reason REMOTE that commits its mark
  /// between the two does not stop it, so one package of a device being removed can still be handed out, in a window of
  /// milliseconds. A later commit that names that device as a welcome target is refused (the welcome-target check skips
  /// removed devices), so the package normally goes unused; only a commit whose target check also ran before the mark can
  /// still address it. Closing the window would cost a read per device on every claim.
  /// Replayable for 24 hours: the same call (caller, idempotency_key, user_id) sent again gets, per device, the one-time
  /// package it already took, so a retry after a lost answer or a failure on a later device consumes nothing twice; a
  /// new key takes fresh packages. Records what it took: per device at most 1 more read and 1 more write. Claiming for the caller's own user id requires exclude_device_id to be
  /// one of the caller's devices, an inactive one included (VALIDATION "exclude_device_id"); that device is left out.
  /// For another user exclude_device_id must be empty or a well-formed device id (VALIDATION "exclude_device_id") and
  /// is ignored. Limited by RATE_LIMIT_KEYS_CLAIM_PER_MIN and the daily caps KEYS_CLAIMS_PER_DAY,
  /// KEYS_CLAIMS_PER_TARGET_PER_DAY and KEYS_OWN_CLAIMS_PER_DAY (see Errors).
  Future<dzerothkeysv1keys.ClaimKeyPackagesResponse> claimKeyPackages(
    dzerothkeysv1keys.ClaimKeyPackagesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.KeyService.claimKeyPackages,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// Release one of the caller's held devices (the new-device hold, audit P1-14; KeyDevice.held_until): another of the
  /// caller's devices signs, with its own signature key, the fixed approval bytes (keys.DeviceApprovalMessage /
  /// dzmls::device_approval_message: "dzeroth/device-approval/v1", a zero byte, the approver id and the approved id each
  /// prefixed by its one-byte length, then the approved device's 32-byte key as the directory lists it). The server
  /// verifies the Ed25519 signature under the approver's registered key, so a sign-in alone cannot release a device.
  /// Needs FEATURE_DEVICE_HOLD (wire name "device_hold") on for the caller, else FAILED_PRECONDITION + FEATURE_DISABLED,
  /// metadata["feature"] = "device_hold". Validation: device_id and approver_device_id formats (and different),
  /// signature exactly 64 bytes, idempotency_key format. A device that is not held is success (idempotent); a device the
  /// caller does not have is NOT_FOUND; an approver that is not a live, active, unheld device of the caller is VALIDATION
  /// "approver_device_id"; a signature that does not verify is VALIDATION "signature". One transaction: 2 reads, at most
  /// 1 write. Limited by RATE_LIMIT_KEYS_WRITE_PER_MIN.
  Future<dzerothkeysv1keys.ApproveKeyDeviceResponse> approveKeyDevice(
    dzerothkeysv1keys.ApproveKeyDeviceRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.KeyService.approveKeyDevice,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }

  /// The key packages the directory holds for one of the caller's devices, by name only, so that the device can delete
  /// the private parts of packages nobody can be given any more. Needs FEATURE_KEY_PRUNE (wire name "key_prune") on for
  /// the caller, else FAILED_PRECONDITION + FEATURE_DISABLED, metadata["feature"] = "key_prune". Validation: device_id
  /// format. A device the caller does not have (removed included) is NOT_FOUND. One device read, then at most 100 pool
  /// document reads (names only, no key bytes leave the store). Clients call it rarely (at most once a day, and only
  /// while their device state is large). Limited by RATE_LIMIT_KEYS_READ_PER_MIN.
  /// A package that is not listed may have been claimed a moment ago, with its Welcome still on the way: a client MUST
  /// wait well past the 30 days a Welcome is kept, counted from when it first saw the package missing (by server_time,
  /// not by its own clock), before it deletes the private part.
  Future<dzerothkeysv1keys.ListMyKeyPackagesResponse> listMyKeyPackages(
    dzerothkeysv1keys.ListMyKeyPackagesRequest input, {
    connect.Headers? headers,
    connect.AbortSignal? signal,
    Function(connect.Headers)? onHeader,
    Function(connect.Headers)? onTrailer,
  }) {
    return connect.Client(_transport).unary(
      specs.KeyService.listMyKeyPackages,
      input,
      signal: signal,
      headers: headers,
      onHeader: onHeader,
      onTrailer: onTrailer,
    );
  }
}
