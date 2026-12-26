import 'package:dzeroth/features/onboarding/data/identity_repository.dart';
import 'package:dzeroth/gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import 'package:mocktail/mocktail.dart';

/// One `IdentityRepository.updateProfile` call, every argument as given
/// (null = the field was left out of the request).
class UpdateProfileCall {
  const UpdateProfileCall({
    required this.idempotencyKey,
    this.displayName,
    this.bio,
    this.profileStatus,
    this.avatarMediaId,
    this.location,
    this.locationCityId,
    this.website,
    this.socialLinks,
    this.updateSocialLinks = false,
    this.pinnedPostId,
  });

  final String idempotencyKey;
  final String? displayName;
  final String? bio;
  final String? profileStatus;
  final String? avatarMediaId;
  final String? location;
  final String? locationCityId;
  final String? website;
  final List<identity.SocialLink>? socialLinks;
  final bool updateSocialLinks;
  final String? pinnedPostId;

  /// Any of the `profile_extras` fields was sent (even an empty one).
  bool get hasExtras =>
      location != null ||
      locationCityId != null ||
      website != null ||
      updateSocialLinks ||
      pinnedPostId != null;
}

/// An `IdentityRepository` that records every `updateProfile` call exactly and
/// answers with the profile the server would return: [profile] with the sent
/// fields applied (`""` clears). Queue failures in [failures]; each call
/// consumes one (null = succeed).
class FakeIdentityRepository extends Fake implements IdentityRepository {
  FakeIdentityRepository(this.profile);

  identity.Profile profile;
  final List<UpdateProfileCall> calls = [];
  final List<Object?> failures = [];

  @override
  Future<identity.CheckHandleAvailabilityResponse> checkHandleAvailability(
    String handle,
  ) async => identity.CheckHandleAvailabilityResponse(available: true);

  @override
  Future<identity.Profile> changeHandle({
    required String idempotencyKey,
    required String newHandle,
  }) async => profile = profile.deepCopy()..handle = newHandle;

  @override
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
  }) async {
    calls.add(
      UpdateProfileCall(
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
      ),
    );
    if (failures.isNotEmpty) {
      final failure = failures.removeAt(0);
      if (failure != null) throw failure;
    }
    final next = profile.deepCopy();
    if (displayName != null) next.displayName = displayName;
    if (bio != null) next.bio = bio;
    if (profileStatus != null) next.profileStatus = profileStatus;
    if (avatarMediaId != null) next.avatarThumbUrl = 'https://cdn.example/a';
    if (location != null) {
      next.location = location;
      next.locationCityId = locationCityId ?? '';
    }
    if (website != null) next.website = website;
    if (updateSocialLinks) {
      next.socialLinks
        ..clear()
        ..addAll(socialLinks ?? const []);
    }
    if (isPrivate != null) next.isPrivate = isPrivate;
    return profile = next;
  }
}

/// The signed-in user's profile for Edit profile tests.
identity.Profile editableProfile({String location = '', String website = ''}) =>
    identity.Profile(
      userId: 'me',
      handle: 'kaif',
      displayName: 'Kaif',
      bio: 'hello',
      location: location,
      website: website,
    );
