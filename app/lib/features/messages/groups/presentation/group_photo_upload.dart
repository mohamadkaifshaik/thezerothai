import 'dart:typed_data';

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/session_wiring.dart' show UnexpectedErrorReporter;
import '../../../../gen/dzeroth/media/v1/media.pbenum.dart';
import '../../../media/data/image/image_picker_service.dart';
import '../../../media/data/image/image_upload_slot.dart';
import '../../../media/data/upload/media_repository.dart';
import '../../../media/data/upload/media_uploader.dart';
import '../../../media/domain/image_processor.dart';
import '../../../media/domain/media_feature_flag.dart';
import '../../../onboarding/presentation/bloc/onboarding_bloc.dart';

/// A photo someone picks for a group: prepared on this device, then uploaded
/// once. Setting it on the group is its owner's.
class GroupPhotoUpload {
  GroupPhotoUpload({
    required ImagePickerService picker,
    required ImageProcessor processor,
    required MediaUploader uploader,
  }) : _picker = picker,
       _slot = ImageUploadSlot(
         uploader: uploader,
         processor: processor,
         uploadPurpose: MediaPurpose.MEDIA_PURPOSE_GROUP_AVATAR,
         imagePurpose: ImagePurpose.avatar,
         jobId: 'group-photo',
       );

  /// With the pieces around [context]; null while uploads are off.
  static GroupPhotoUpload? maybeOf(BuildContext context) {
    final on =
        context.read<OnboardingBloc?>()?.state.enabledFeatures.contains(
          kFeatureMedia,
        ) ??
        false;
    final picker = context.read<ImagePickerService?>();
    final processor = context.read<ImageProcessor?>();
    final uploads = context.read<MediaRepository?>();
    if (!on || picker == null || processor == null || uploads == null) {
      return null;
    }
    return GroupPhotoUpload(
      picker: picker,
      processor: processor,
      uploader: MediaUploader(
        repository: uploads,
        onUnexpectedError: context.read<UnexpectedErrorReporter?>(),
      ),
    );
  }

  final ImagePickerService _picker;
  final ImageUploadSlot _slot;

  /// The picked photo, small; null while there is none.
  Uint8List? get preview => _slot.preview;

  /// Asks for a photo. False when nothing was chosen; throws for a file that
  /// is not a usable photo.
  Future<bool> pick() async {
    final bytes = await _picker.pickAvatar();
    if (bytes == null) return false;
    await _slot.choose(bytes);
    return true;
  }

  void discard() => _slot.discard();

  /// Uploads the picked photo; its media id, or null when there is none.
  Future<String?> upload() => _slot.ensureUploaded();
}
