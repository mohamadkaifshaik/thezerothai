import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/network/app_exception.dart';
import '../../../../gen/dzeroth/communities/v1/communities.pb.dart' as pb;
import '../../../../gen/dzeroth/media/v1/media.pbenum.dart' as media;
import '../../../media/data/image/image_picker_service.dart';
import '../../../media/data/image/image_upload_slot.dart';
import '../../../media/data/upload/media_uploader.dart';
import '../../../media/domain/image_processor.dart';
import '../../data/communities_repository.dart';
import '../communities_error_messages.dart';

/// The same rules in the same order.
bool sameCommunityRules(List<pb.CommunityRule> a, List<pb.CommunityRule> b) =>
    a.length == b.length &&
    a.indexed.every(
      (r) => r.$2.title == b[r.$1].title && r.$2.text == b[r.$1].text,
    );

@immutable
class CreateCommunityState {
  const CreateCommunityState({
    this.busy = false,
    this.error,
    this.created,
    this.avatarPreview,
    this.avatarRemoved = false,
    this.preparingAvatar = false,
  });

  /// A create is in flight (inputs and buttons are disabled).
  final bool busy;

  /// Friendly text of the last failure; the form stays open for a retry.
  final String? error;

  /// Set once when the call succeeded (the created or the updated
  /// community): the screen opens its page, or closes the editor.
  final pb.Community? created;

  /// The newly picked avatar's on-device thumbnail (not saved yet), or null.
  final Uint8List? avatarPreview;

  /// Remove was tapped: Save sends `avatar_media_id: ""`.
  final bool avatarRemoved;

  /// The picked photo is being resized on the device.
  final bool preparingAvatar;

  /// An avatar change is waiting for Save.
  bool get avatarChanged => avatarPreview != null || avatarRemoved;

  CreateCommunityState copyWith({
    bool? busy,
    String? error,
    bool clearError = false,
    pb.Community? created,
    Uint8List? avatarPreview,
    bool clearAvatarPreview = false,
    bool? avatarRemoved,
    bool? preparingAvatar,
  }) => CreateCommunityState(
    busy: busy ?? this.busy,
    error: clearError ? null : (error ?? this.error),
    created: created ?? this.created,
    avatarPreview: clearAvatarPreview
        ? null
        : (avatarPreview ?? this.avatarPreview),
    avatarRemoved: avatarRemoved ?? this.avatarRemoved,
    preparingAvatar: preparingAvatar ?? this.preparingAvatar,
  );
}

/// Create or edit a community: one CreateCommunity (or, with [existing],
/// UpdateCommunity) per submit. Editing sends only the fields that changed
/// (field presence is the signal); rules are replaced as a whole set, and sent
/// only when they changed; the category is sent only when it changed to a
/// real pick (it cannot be cleared). Nothing changed => no call, the editor
/// just closes.
///
/// One idempotency key per user action, reused when the same action is retried
/// after a failure (rule 4). The key is tied to the exact payload it was first
/// sent with: after an edit the next submit is a new action with a new key.
///
/// The server takes a photo and the post approval in UpdateCommunity only, so a
/// new community with either is created, then updated once. When only that
/// second call fails the community is there: the state has it and the words.
///
/// The avatar (owner only, like every edit): a picked
/// photo is resized on the device ([pickAvatar]), uploaded on Save as a
/// COMMUNITY_AVATAR through an [ImageUploadSlot] (once: a retry reuses the
/// media id), then sent as `avatar_media_id`; [removeAvatar] sends "". A
/// MEDIA_NOT_READY from UpdateCommunity drops the uploaded photo so another
/// pick starts over. Without the media pieces (media off) there is no avatar
/// control.
class CreateCommunityCubit extends Cubit<CreateCommunityState> {
  CreateCommunityCubit({
    required CommunitiesRepository repository,
    this.existing,
    this.existingRules = const [],
    ImagePickerService? picker,
    ImageProcessor? processor,
    MediaUploader? uploader,
  }) : _repository = repository,
       _picker = picker,
       super(const CreateCommunityState()) {
    if (picker != null && processor != null && uploader != null) {
      _avatar = ImageUploadSlot(
        uploader: uploader,
        processor: processor,
        uploadPurpose: media.MediaPurpose.MEDIA_PURPOSE_COMMUNITY_AVATAR,
        imagePurpose: ImagePurpose.avatar,
        jobId: 'community-avatar',
      );
    }
  }

  final ImagePickerService? _picker;
  ImageUploadSlot? _avatar;

  /// The photo can be changed here (media is wired).
  bool get canChangeAvatar => _avatar != null;

  /// Opens the picker and prepares the photo (nothing is sent until Save).
  Future<void> pickAvatar({Uint8List? initialBytes}) async {
    final slot = _avatar;
    final picker = _picker;
    if (slot == null || picker == null || state.busy || state.preparingAvatar) {
      return;
    }
    final Uint8List? bytes;
    try {
      bytes = initialBytes ?? await picker.pickAvatar();
    } catch (_) {
      if (!isClosed) {
        emit(state.copyWith(error: "Couldn't open your photos. Try again."));
      }
      return;
    }
    if (bytes == null || isClosed) return;
    emit(state.copyWith(preparingAvatar: true, clearError: true));
    try {
      final image = await slot.choose(bytes);
      if (isClosed) return;
      emit(
        state.copyWith(
          preparingAvatar: false,
          avatarPreview: image.thumbBytes,
          avatarRemoved: false,
        ),
      );
    } catch (_) {
      if (isClosed) return;
      emit(
        state.copyWith(
          preparingAvatar: false,
          error:
              "That file can't be used as a photo. Choose a different image.",
        ),
      );
    }
  }

  /// Marks the avatar for removal on Save (drops a picked, unsaved photo).
  void removeAvatar() {
    if (_avatar == null || state.busy || state.preparingAvatar) return;
    _avatar!.discard();
    emit(
      state.copyWith(
        clearAvatarPreview: true,
        avatarRemoved: (existing?.avatarUrl ?? '').isNotEmpty,
        clearError: true,
      ),
    );
  }

  /// The community being edited; null = create.
  final pb.Community? existing;
  final List<pb.CommunityRule> existingRules;

  static const _uuid = Uuid();

  final CommunitiesRepository _repository;
  String? _key;
  String? _payload;
  String? _avatarIntent;

  Future<void> create({
    required String name,
    required String description,
    required List<pb.CommunityRule> rules,
    pb.CommunityCategory category =
        pb.CommunityCategory.COMMUNITY_CATEGORY_UNSPECIFIED,
    bool private = false,
    pb.CommunityPostApproval postApproval =
        pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_UNSPECIFIED,
  }) async {
    if (state.busy) return;
    final picked =
        category != pb.CommunityCategory.COMMUNITY_CATEGORY_UNSPECIFIED;
    final payload = [
      name,
      description,
      category.value,
      private ? 'private' : 'public',
      postApproval.value,
      for (final r in rules) '${r.title}\u0001${r.text}',
    ].join('\u0000');
    if (_payload != payload) {
      _key = _uuid.v4();
      _payload = payload;
    }
    final before = existing;
    if (before != null) {
      final rulesChanged = !sameCommunityRules(rules, existingRules);
      final categoryChanged = picked && category != before.category;
      final approvalChanged =
          postApproval !=
              pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_UNSPECIFIED &&
          postApproval != effectivePostApproval(before);
      final avatarChanged = state.avatarChanged;
      if (name == before.name &&
          description == before.description &&
          !rulesChanged &&
          !categoryChanged &&
          !approvalChanged &&
          !avatarChanged) {
        emit(state.copyWith(created: before));
        return;
      }
      emit(state.copyWith(busy: true, clearError: true));
      String? avatarId;
      var uploading = false;
      try {
        if (state.avatarRemoved) {
          avatarId = '';
        } else if (state.avatarPreview != null) {
          uploading = true;
          avatarId = await _avatar?.ensureUploaded();
          uploading = false;
        }
        if (isClosed) return;
        // The key covers the avatar too: a different photo is a different
        // request body.
        final intent = '$payload\u0000${avatarId ?? '-'}';
        if (_avatarIntent != intent) {
          _avatarIntent = intent;
          _key = _uuid.v4();
        }
        final r = await _repository.updateCommunity(
          idempotencyKey: _key!,
          communityId: before.communityId,
          name: name == before.name ? null : name,
          description: description == before.description ? null : description,
          rules: rulesChanged ? rules : null,
          category: categoryChanged ? category : null,
          avatarMediaId: avatarId,
          postApproval: approvalChanged ? postApproval : null,
        );
        if (isClosed) return;
        emit(state.copyWith(busy: false, created: r.community));
      } on AppException catch (error) {
        if (isClosed) return;
        // Only UpdateCommunity's refusal means the uploaded photo is gone.
        final dropped =
            error is MediaNotReadyException &&
            !uploading &&
            avatarId != null &&
            avatarId.isNotEmpty;
        if (dropped) _avatar?.discard();
        final photoRefused = uploading && error is ValidationException;
        emit(
          state.copyWith(
            busy: false,
            error: photoRefused
                ? error.message
                : communitiesErrorMessage(error),
            clearAvatarPreview:
                dropped || (photoRefused && !(_avatar?.hasImage ?? false)),
          ),
        );
      }
      return;
    }
    emit(state.copyWith(busy: true, clearError: true));
    var uploading = false;
    try {
      String? photo;
      if (state.avatarPreview != null) {
        // Before the community: without its photo nothing is created.
        uploading = true;
        photo = await _avatar?.ensureUploaded();
        uploading = false;
        if (isClosed) return;
      }
      final r = await _repository.createCommunity(
        idempotencyKey: _key!,
        name: name,
        description: description,
        rules: rules,
        category: picked ? category : null,
        private: private,
      );
      final (made, left) = await _complete(r.community, photo, postApproval);
      if (isClosed) return;
      emit(state.copyWith(busy: false, created: made, error: left));
    } on AppException catch (error) {
      if (isClosed) return;
      final privateOff =
          private &&
          error is FeatureDisabledException &&
          error.feature == 'private_communities';
      emit(
        state.copyWith(
          busy: false,
          error: privateOff
              ? "Private communities aren't available yet. Turn off "
                    'Private to create a public one.'
              : uploading && error is ValidationException
              ? error.message
              : communitiesErrorMessage(error),
        ),
      );
    }
  }

  /// Gives the community just [made] its photo and its post approval, and says
  /// what was left out when that fails.
  Future<(pb.Community, String?)> _complete(
    pb.Community made,
    String? photo,
    pb.CommunityPostApproval approval,
  ) async {
    final approve = switch (approval) {
      pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_NEW_MEMBERS ||
      pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_ALL => approval,
      _ => null,
    };
    if (photo == null && approve == null) return (made, null);
    try {
      final r = await _repository.updateCommunity(
        idempotencyKey: _uuid.v4(),
        communityId: made.communityId,
        avatarMediaId: photo,
        postApproval: approve,
      );
      return (r.community, null);
    } on AppException {
      final missing = [
        if (photo != null) 'its photo',
        if (approve != null) 'post approval',
      ].join(' and ');
      return (
        made,
        "Your community is ready, but $missing didn't save. Add it under Edit "
            'community.',
      );
    }
  }
}

/// The community's post approval as stored, with never set (UNSPECIFIED)
/// read as OFF.
pb.CommunityPostApproval effectivePostApproval(pb.Community c) =>
    c.postApproval ==
        pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_UNSPECIFIED
    ? pb.CommunityPostApproval.COMMUNITY_POST_APPROVAL_OFF
    : c.postApproval;
