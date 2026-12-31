import 'package:drift/drift.dart' show Value;
import 'package:fixnum/fixnum.dart';

import '../../../core/network/api_client.dart';
import '../../../core/feature_flags/service_feature_gate.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/storage/after_server.dart';
import '../../../core/storage/app_database.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../profile/domain/profile_edit_feature_flag.dart';
import '../domain/handle_rules.dart' show kMaxHandleSuggestions;

/// How long the Settings "Protect your posts" switch stays hidden after the
/// server refused to turn protection on (FEATURE_DISABLED), as for the other
/// degrade patterns.
const kPrivateAccountsRefusalBackoff = Duration(minutes: 10);

/// Builds an `UpdateProfile` request where **field presence is the signal**: a null argument leaves the field out (unchanged), a
/// non-null one sets it, and `""` is a real value that clears
/// `location`, `website` or `pinned_post_id`. Every
/// `UpdateProfile` caller goes through this one place, so the pin menu
/// shapes its request exactly like Edit profile.
identity.UpdateProfileRequest buildUpdateProfileRequest({
  required String idempotencyKey,
  String? displayName,
  String? bio,
  String? profileStatus,
  String? avatarMediaId,
  String? location,
  String? locationCityId,
  String? website,
  List<identity.SocialLink>? socialLinks,
  bool updateSocialLinks = false,
  String? pinnedPostId,
  bool? isPrivate,
  bool? readReceipts,
  identity.DmPolicy? dmPolicy,
  bool? groupAdds,
}) {
  final request = identity.UpdateProfileRequest(idempotencyKey: idempotencyKey);
  if (avatarMediaId != null) request.avatarMediaId = avatarMediaId;
  if (displayName != null) request.displayName = displayName;
  if (bio != null) request.bio = bio;
  if (profileStatus != null) request.profileStatus = profileStatus;
  if (location != null) request.location = location;
  if (locationCityId != null) request.locationCityId = locationCityId;
  if (website != null) request.website = website;
  if (updateSocialLinks) {
    request.updateSocialLinks = true;
    if (socialLinks != null) request.socialLinks.addAll(socialLinks);
  }
  if (pinnedPostId != null) request.pinnedPostId = pinnedPostId;
  if (isPrivate != null) request.isPrivate = isPrivate;
  if (readReceipts != null) request.readReceipts = readReceipts;
  if (dmPolicy != null) request.dmPolicy = dmPolicy;
  if (groupAdds != null) request.groupAddsOff = !groupAdds;
  return request;
}

/// Talks to `IdentityService` and keeps the local profile cache (drift) in
/// sync, so `GetMe`/`GetProfile` are only ever a Firestore read the client
/// couldn't avoid, never a redundant one (the cost-first directive).
class IdentityRepository {
  IdentityRepository({
    required ApiClient apiClient,
    required AppDatabase database,
    DateTime Function()? clock,
  }) : _apiClient = apiClient,
       _database = database,
       _clock = clock ?? DateTime.now;

  final ApiClient _apiClient;
  final AppDatabase _database;
  final DateTime Function() _clock;

  DateTime? _privateAccountsRefusedAt;

  /// The server answered FEATURE_DISABLED (or UNIMPLEMENTED) to turning
  /// protection ON less than [kPrivateAccountsRefusalBackoff] ago: the Settings
  /// switch stays hidden for a protect-off account until then. Turning
  /// it OFF is never refused (the undo rule), so it never sets this.
  bool get privateAccountsRefused {
    final at = _privateAccountsRefusedAt;
    return at != null &&
        _clock().difference(at) < kPrivateAccountsRefusalBackoff;
  }

  /// Remembers a FEATURE_DISABLED answer of SuggestHandles until the next
  /// fresh [getMe] (the sign-up form has no flag set, so the server's answer
  /// is the only signal there): no further call while it stands.
  final ServiceFeatureGate _suggestGate = ServiceFeatureGate(
    isEnabled: () => true,
  );

  bool _profileExtrasRefused = false;

  /// The server answered FEATURE_DISABLED `profile_extras` to a pin change
  /// (the flag turned off since `GetMe` listed it): the pin menu rows stay
  /// hidden for the rest of the session, until a fresh [getMe] says what the
  /// flag set is now (the server stays authoritative).
  bool get profileExtrasRefused => _profileExtrasRefused;

  /// Forgets what the server refused for the previous account (audit P3-13).
  /// Registered with `AccountSessionReset`, so a "Protect your posts" refusal
  /// never keeps the switch hidden for the next account for up to
  /// [kPrivateAccountsRefusalBackoff].
  void clearSession() {
    _privateAccountsRefusedAt = null;
    _profileExtrasRefused = false;
    _suggestGate.reset();
  }

  /// The cached copy of the caller's own profile, if any. Renders instantly
  /// while [getMe] refreshes in the background (cache-first).
  ///
  /// [accountUid] is the signed-in Firebase uid. The profile row is keyed by
  /// the user id the server sent (the Firebase uid while `public_ids` is off,
  /// the public id once it is on), so the id of the last `GetMe` is remembered
  /// beside the cache ([kOwnUserIdKey]) and looked up through it; before any
  /// `GetMe` the row can only be keyed by the uid.
  Future<CachedProfile?> cachedOwnProfile(String accountUid) async {
    final remembered = await _database.readSetting(kOwnUserIdKey);
    return _database.profileByUserId(remembered ?? accountUid);
  }

  final List<void Function(identity.GetMeResponse response, int epoch)>
  _getMeListeners = [];

  /// Awaited with each fresh flag set and the session epoch the request
  /// started in, before the answer is cached or handed to the listeners
  /// (`PublicIdTransition.onFlagSet`). Returns the cache generation
  /// (`SessionEpoch.cacheValue`) the answer must be cached under when the hook
  /// invalidated the earlier one, else null. Must not throw.
  Future<int?> Function(Set<String> enabledFeatures, int epoch)? flagSetHook;

  /// Calls [listener] with every fresh `GetMe` answer and the session epoch
  /// the request started in (for repositories that mirror a part of it, e.g.
  /// the pinned Home tabs). 0 extra RPCs; a listener must not throw.
  void addGetMeListener(
    void Function(identity.GetMeResponse response, int epoch) listener,
  ) => _getMeListeners.add(listener);

  /// Throws [ProfileRequiredException] (via [guardApiCall]) if the caller has
  /// a Firebase account but hasn't called [createProfile] yet.
  Future<identity.GetMeResponse> getMe() {
    return guardApiCall(() async {
      final epoch = _database.sessionEpoch.value;
      var cacheEpoch = _database.sessionEpoch.cacheValue;
      final response = await _apiClient.identity.getMe(identity.GetMeRequest());
      // The flag set is known before anything of this answer is cached or
      // shown: `public_ids` flipping wipes the id-bearing caches first, and
      // this answer (of the new kind) is then cached under the new cache
      // generation.
      final hook = flagSetHook;
      if (hook != null) {
        cacheEpoch =
            await hook(response.enabledFeatures.toSet(), epoch) ?? cacheEpoch;
      }
      // A fresh flag set decides again, not an earlier refusal.
      _profileExtrasRefused = false;
      _suggestGate.reset();
      for (final listener in List.of(_getMeListeners)) {
        listener(response, epoch);
      }
      await _cacheProfile(response.profile, cacheEpoch);
      await storeAfterServer(
        () => _database.writeAccountSetting(
          kOwnUserIdKey,
          response.profile.userId,
          epoch: epoch,
        ),
      );
      return response;
    });
  }

  /// Public profile by id or handle (case-insensitive on the server).
  /// Throws [NotFoundException] (via [guardApiCall]) if the target is
  /// missing, not active, or blocked the caller — byte-identical either way
  ///Never let the UI hint at which one it was.
  Future<identity.Profile> getProfile({String? userId, String? handle}) {
    assert(
      (userId == null) != (handle == null),
      'getProfile takes exactly one of userId or handle',
    );
    return guardApiCall(() async {
      final epoch = _database.sessionEpoch.cacheValue;
      final request = userId != null
          ? identity.GetProfileRequest(userId: userId)
          : identity.GetProfileRequest(handle: handle);
      final response = await _apiClient.identity.getProfile(request);
      await _cacheProfile(response.profile, epoch);
      return response.profile;
    });
  }

  /// The copy of a profile this account last loaded (by [userId] or, case
  /// insensitively, [handle]), or null. Read only when the network fails, so
  /// a profile seen before can still be shown, marked as saved.
  Future<identity.Profile?> cachedProfile({
    String? userId,
    String? handle,
  }) async {
    assert(
      (userId == null) != (handle == null),
      'cachedProfile takes exactly one of userId or handle',
    );
    final row = userId != null
        ? await _database.profileByUserId(userId)
        : await _database.profileByHandle(handle!);
    return row == null ? null : profileFromCache(row);
  }

  Future<identity.CheckHandleAvailabilityResponse> checkHandleAvailability(
    String handle,
  ) {
    return guardApiCall(
      () => _apiClient.identity.checkHandleAvailability(
        identity.CheckHandleAvailabilityRequest(handle: handle),
      ),
    );
  }

  /// Up to [kMaxHandleSuggestions] free handles close to a taken [handle]
  /// (`SuggestHandles`). Never throws: suggestions are decoration, so any
  /// failure, and FEATURE_DISABLED (remembered, 0 further calls until the
  /// next [getMe]), answers an empty list.
  Future<List<String>> suggestHandles(String handle) async {
    try {
      final response = await _suggestGate.run(
        () => _apiClient.identity.suggestHandles(
          identity.SuggestHandlesRequest(handle: handle),
        ),
      );
      return [
        for (final h in response.handles)
          if (h.isNotEmpty && h != handle) h,
      ].take(kMaxHandleSuggestions).toList();
    } on AppException {
      return const [];
    }
  }

  Future<identity.Profile> createProfile({
    required String handle,
    required String displayName,
    required String idempotencyKey,
  }) {
    return guardApiCall(() async {
      final epoch = _database.sessionEpoch.cacheValue;
      final response = await _apiClient.identity.createProfile(
        identity.CreateProfileRequest(
          idempotencyKey: idempotencyKey,
          handle: handle,
          displayName: displayName,
        ),
      );
      await _cacheProfile(response.profile, epoch);
      return response.profile;
    });
  }

  /// Partial update of the caller's own profile: only the non-null
  /// fields are sent and changed (see [buildUpdateProfileRequest]).
  /// [avatarMediaId] is a READY avatar media id from MediaService (with
  /// `FEATURE_MEDIA` off the server answers MEDIA_NOT_READY).
  /// [isPrivate] is the privacy switch; callers send it alone, through
  /// [setProtected].
  ///
  /// [location], [website] and [pinnedPostId] are the
  /// `profile_extras` fields: the server refuses a **set** of any
  /// of them (a non-empty value, whitespace-only included), and a clear next
  /// to a set, with FEATURE_DISABLED unless `profile_extras` is on for the
  /// caller, so callers gate sets on that flag (the Edit profile cubit, the
  /// pin menu) and pass null otherwise. An exact `""` clears one and is
  /// accepted from any caller whatever the flag (Amendment 1 A2), so without
  /// the flag a caller sends clears alone.
  /// [readReceipts] (F3), [dmPolicy] (F9) and [groupAdds] are the
  /// message-privacy settings; the Settings switches send each alone. Turning receipts on and
  /// FOLLOWING_ONLY need their flags for the caller; the undo values never do.
  /// [idempotencyKey] must be reused when retrying the same edit. Updates
  /// the local profile cache with the server's copy.
  Future<identity.Profile> updateProfile({
    required String idempotencyKey,
    String? displayName,
    String? bio,
    String? profileStatus,
    String? avatarMediaId,
    String? location,
    String? locationCityId,
    String? website,
    List<identity.SocialLink>? socialLinks,
    bool updateSocialLinks = false,
    String? pinnedPostId,
    bool? isPrivate,
    bool? readReceipts,
    identity.DmPolicy? dmPolicy,
    bool? groupAdds,
  }) {
    return guardApiCall(() async {
      final epoch = _database.sessionEpoch.cacheValue;
      final request = buildUpdateProfileRequest(
        idempotencyKey: idempotencyKey,
        displayName: displayName,
        bio: bio,
        profileStatus: profileStatus,
        avatarMediaId: avatarMediaId,
        location: location,
        locationCityId: locationCityId,
        website: website,
        socialLinks: socialLinks,
        updateSocialLinks: updateSocialLinks,
        pinnedPostId: pinnedPostId,
        isPrivate: isPrivate,
        readReceipts: readReceipts,
        dmPolicy: dmPolicy,
        groupAdds: groupAdds,
      );
      final response = await _apiClient.identity.updateProfile(request);
      await _cacheProfile(response.profile, epoch);
      return response.profile;
    });
  }

  /// Protects ([protect] true) or unprotects the caller's posts: an
  /// [updateProfile] that sends only `is_private`, 1 call per change. Turning
  /// it on needs `private_accounts`; a FEATURE_DISABLED / UNIMPLEMENTED answer
  /// is remembered ([privateAccountsRefused], 10 minutes) and rethrown. Turning
  /// it off is accepted whatever the flag. [idempotencyKey] must be reused when
  /// retrying the same intent.
  Future<identity.Profile> setProtected({
    required String idempotencyKey,
    required bool protect,
  }) async {
    try {
      return await updateProfile(
        idempotencyKey: idempotencyKey,
        isPrivate: protect,
      );
    } on FeatureDisabledException {
      if (protect) _privateAccountsRefusedAt = _clock();
      rethrow;
    }
  }

  /// Renames the caller (7-day cooldown on the server). Throws
  /// [HandleTakenException] / [LimitReachedException] (`retryAfter` = time
  /// left of the cooldown) via [guardApiCall]. Updates the profile cache.
  Future<identity.Profile> changeHandle({
    required String idempotencyKey,
    required String newHandle,
  }) {
    return guardApiCall(() async {
      final epoch = _database.sessionEpoch.cacheValue;
      final response = await _apiClient.identity.changeHandle(
        identity.ChangeHandleRequest(
          idempotencyKey: idempotencyKey,
          newHandle: newHandle,
        ),
      );
      await _cacheProfile(response.profile, epoch);
      return response.profile;
    });
  }

  /// Pins [postId] to the caller's profile, or unpins with `""`: an
  /// [updateProfile] that sends only `pinned_post_id` (`""` stays a present
  /// field, so it clears). Only the caller's own visible POST, QUOTE or REPLY
  /// can be pinned. Pinning needs `profile_extras` for the caller; unpinning
  /// (`""`) never does (Amendment 1 A2). A FEATURE_DISABLED answer for it
  /// (a pin, or an unpin on a revision that predates A2) is remembered
  /// ([profileExtrasRefused]) and rethrown.
  /// [idempotencyKey] must be reused when retrying the same intent.
  Future<identity.Profile> updatePinnedPost({
    required String idempotencyKey,
    required String postId,
  }) async {
    try {
      return await updateProfile(
        idempotencyKey: idempotencyKey,
        pinnedPostId: postId,
      );
    } on FeatureDisabledException catch (error) {
      if (error.feature == kFeatureProfileExtras) _profileExtrasRefused = true;
      rethrow;
    }
  }

  /// Lists the sign-in methods linked to the caller's account that can sign in
  /// to Dzeroth (`google.com`, `apple.com`, `password`). Behind
  /// `FEATURE_SIGN_IN_METHODS`.
  Future<List<identity.SignInMethod>> listSignInMethods() {
    return guardApiCall(() async {
      final response = await _apiClient.identity.listSignInMethods(
        identity.ListSignInMethodsRequest(),
      );
      return response.methods;
    });
  }

  /// Marks the given [methodRefs] as confirmed. Requires a recent sign-in
  /// (`REAUTH_REQUIRED` otherwise) with an already-confirmed method
  /// (`SIGN_IN_METHOD_UNCONFIRMED` otherwise).
  Future<List<identity.SignInMethod>> confirmSignInMethods({
    required String idempotencyKey,
    required List<String> methodRefs,
  }) {
    return guardApiCall(() async {
      final response = await _apiClient.identity.confirmSignInMethods(
        identity.ConfirmSignInMethodsRequest(
          idempotencyKey: idempotencyKey,
          methodRefs: methodRefs,
        ),
      );
      return response.methods;
    });
  }

  /// Unlinks [methodRef] from the account and ends every other session.
  /// Requires a recent sign-in with a confirmed method; refuses the current
  /// session's method and the account's last sign-in method.
  Future<identity.RemoveSignInMethodResponse> removeSignInMethod({
    required String idempotencyKey,
    required String methodRef,
  }) {
    return guardApiCall(
      () => _apiClient.identity.removeSignInMethod(
        identity.RemoveSignInMethodRequest(
          idempotencyKey: idempotencyKey,
          methodRef: methodRef,
        ),
      ),
    );
  }

  /// Converts a cached row back into the generated [identity.Profile] type,
  /// so callers can render cache and network results the same way.
  identity.Profile profileFromCache(CachedProfile cached) {
    return identity.Profile(
      userId: cached.userId,
      handle: cached.handle,
      displayName: cached.displayName,
      bio: cached.bio,
      avatarUrl: cached.avatarUrl,
      avatarThumbUrl: cached.avatarThumbUrl,
      isPrivate: cached.isPrivate,
      verified: cached.verified,
      subscriptionVerified: cached.subscriptionVerified,
      followersCount: Int64(cached.followersCount),
      followingCount: Int64(cached.followingCount),
      postsCount: Int64(cached.postsCount),
    );
  }

  Future<void> _cacheProfile(identity.Profile profile, int epoch) {
    return storeAfterServer(
      () => _database.upsertProfile(
        ProfileCacheEntriesCompanion.insert(
          userId: profile.userId,
          handle: profile.handle,
          displayName: profile.displayName,
          bio: Value(profile.bio),
          avatarUrl: Value(profile.avatarUrl),
          avatarThumbUrl: Value(profile.avatarThumbUrl),
          isPrivate: Value(profile.isPrivate),
          verified: Value(profile.verified),
          subscriptionVerified: Value(profile.subscriptionVerified),
          followersCount: Value(profile.followersCount.toInt()),
          followingCount: Value(profile.followingCount.toInt()),
          postsCount: Value(profile.postsCount.toInt()),
          cachedAt: DateTime.now(),
        ),
        epoch: epoch,
      ),
    );
  }
}
