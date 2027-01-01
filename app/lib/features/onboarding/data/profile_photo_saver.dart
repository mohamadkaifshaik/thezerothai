import 'package:uuid/uuid.dart';

import '../../../core/network/app_exception.dart';
import '../../../gen/dzeroth/identity/v1/identity.pb.dart' as identity;
import '../../../gen/dzeroth/media/v1/media.pb.dart' show MediaPurpose;
import '../../media/data/upload/media_repository.dart';
import '../../media/data/upload/media_uploader.dart';
import '../../media/domain/processed_image.dart';
import 'identity_repository.dart';

/// Uploads the photo chosen on the first sign-up step and puts it on the
/// profile: the same two calls as Edit profile's. Throws when it did not get
/// there; the caller goes on without it.
Future<identity.Profile> Function(ProcessedImage photo) profilePhotoSaver({
  required IdentityRepository identityRepository,
  required MediaRepository mediaRepository,
  void Function(Object error, StackTrace stack)? onUnexpectedError,
}) => (photo) async {
  final outcome =
      (await MediaUploader(
            repository: mediaRepository,
            onUnexpectedError: onUnexpectedError,
          ).upload(
            purpose: MediaPurpose.MEDIA_PURPOSE_AVATAR,
            jobs: [UploadJob(id: 'avatar', image: photo)],
          ))
          .single;
  if (outcome.status != UploadOutcomeStatus.ready) {
    throw outcome.error ?? UnknownApiException(outcome.reason);
  }
  return identityRepository.updateProfile(
    idempotencyKey: const Uuid().v4(),
    avatarMediaId: outcome.mediaId,
  );
};
